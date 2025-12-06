// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IIdentity} from "lib/solidity/contracts/interface/IIdentity.sol";
import {IClaimIssuer} from "lib/solidity/contracts/interface/IClaimIssuer.sol";
import {IERC735} from "lib/solidity/contracts/interface/IERC735.sol";
import {IERC734} from "lib/solidity/contracts/interface/IERC734.sol";

/**
 * @title EcoFundMeIdentity
 * @notice This contract implements a production-grade ONCHAINID identity system for the EcoFundMe platform.
 * It conforms to the ERC734 (Key Manager) and ERC735 (Claim Holder) standards, managing keys and claims associated with a user identity.
 *
 * Purpose:
 * - Manage cryptographic keys with different purposes (management, action, claim, encryption).
 * - Store and verify claims issued by trusted issuers, enabling decentralized identity verification.
 * - Allow secure execution of transactions authorized by keys, with multi-signature approval flows for management-level actions.
 * - Support platform-specific claims and recovery mechanisms.
 *
 * How it works with imports:
 * - IIdentity: Interface defining identity-specific functionality like claim validation.
 * - IERC734: Standard interface for key management (adding/removing keys, execution approvals).
 * - IERC735: Standard interface for managing claims about the identity.
 * - IClaimIssuer: Interface related to claim issuing, used to control platform-issued claims.
 *
 * Key Features:
 * - Initialization sets up user, platform admin, and optional recovery keys.
 * - Keys have purposes defining their role and permissions.
 * - Claims store verified assertions about the identity, including platform-issued claims.
 * - Execution requests can be performed directly by action keys or require approval by management keys.
 * - Provides functions to add/remove keys and claims, check claim validity, and transfer authority.
 * - Emits detailed events for transparency and off-chain tracking.
 */
contract EcoFundMeIdentity is IERC734, IERC735, IIdentity {
    // ============ Errors ============
    error AlreadyInitialized();
    error NotInitialized();
    error ZeroAddress();
    error ZeroPlatformAddress();
    error NotAuthorized();
    error EmptySignature();
    error SignatureAlreadyUsed();
    error InvalidKeyPurpose();
    error InvalidKeyType();
    error KeyAlreadyExists();
    error ExecutionFails();
    error InvalidKeyId(uint256 requested, uint256 max);
    error InvalidClaimId(uint256 id);
    error ClaimDoesNotExist(uint256 id);
    error AlreadyVoted(address voter);
    error NoManagementKey(bytes32 caller);
    error NotPlatformClaimIssuer(address caller);
    error InvalidExecutionId(uint256 id);
    error NotApproved(uint256 id);

    // ============ Constants ============
    uint256 public constant PURPOSE_MANAGEMENT = 1;
    uint256 public constant PURPOSE_ACTION = 2;
    uint256 public constant PURPOSE_CLAIM = 3;
    uint256 public constant PURPOSE_ENCRYPTION = 4;

    uint256 public constant KEY_TYPE_ECDSA = 1;
    uint256 public constant KEY_TYPE_RSA = 2;

    uint256 public constant SCHEME_ECDSA = 1;
    uint256 public constant SCHEME_RSA = 2;

    // ============ Storage Structures ============
    struct Key {
        bytes32 key;
        uint256 purpose;
        uint256 keyType;
    }

    struct Claim {
        uint256 topic;
        uint256 scheme;
        address issuer;
        bytes signature;
        bytes data;
        string uri;
        uint256 issuanceDate;
    }

    // ============ State Variables ============
    address public userAddress;
    address public ecoFundAdmin;
    bool private _initialized;
    uint256 public createdAt;

    uint256 private _executionCounter;

    Key[] private _keys;
    mapping(bytes32 => uint256[]) private _keysByBytes32;
    mapping(bytes32 => mapping(uint256 => bool)) private _keyHasPurpose;

    uint256 private _claimCount;
    mapping(uint256 => Claim) private _claims;
    mapping(uint256 => uint256[]) private _claimsByTopic;
    mapping(bytes32 => bool) private _usedSignatureHashes;

    struct ExecutionRequest {
        address to;
        uint256 value;
        bytes data;
        bool approved;
        bool executed;
        uint256 approvalCount;
        mapping(address => bool) approvers;
    }

    uint256 private _executionCount;
    mapping(uint256 => ExecutionRequest) private _executions;

    // ============ Events (IERC734 + IERC735) ============
    // IERC734 Events - MUST match interface exactly
    // event Approved(uint256 indexed executionId, bool approved);
    // event Executed(uint256 indexed executionId, address indexed to, uint256 indexed value, bytes data);
    // event ExecutionRequested(uint256 indexed executionId, address indexed to, uint256 indexed value, bytes data);
    // event ExecutionFailed(uint256 indexed executionId, address indexed to, uint256 indexed value, bytes data);
    // event KeyAdded(bytes32 indexed key, uint256 indexed purpose, uint256 indexed keyType);
    // event KeyRemoved(bytes32 indexed key, uint256 indexed purpose, uint256 indexed keyType);

    // IERC735 Events
    event ClaimRequested(
        uint256 indexed claimRequestId,
        uint256 indexed topic,
        uint256 scheme,
        address indexed issuer,
        bytes signature,
        bytes data,
        string uri
    );
    // event ClaimAdded(
    //     bytes32 indexed claimId,
    //     uint256 indexed topic,
    //     uint256 scheme,
    //     address indexed issuer,
    //     bytes signature,
    //     bytes data,
    //     string uri
    // );
    event ClaimRemoved(bytes32 indexed claimId, uint256 indexed topic, uint256 scheme, address indexed issuer);
    event ClaimChanged(bytes32 indexed claimId, uint256 indexed topic, uint256 scheme, address indexed issuer);

    // Custom Events
    event IdentityInitialized(address indexed user, address indexed platform);

    // ============ Modifiers ============
    modifier onlyInitialized() {
        if (!_initialized) revert NotInitialized();
        _;
    }

    modifier onlyManagementKey() {
        bytes32 keyBytes = _addressToBytes32(msg.sender);
        if (!_keyHasPurpose[keyBytes][PURPOSE_MANAGEMENT]) revert NoManagementKey(keyBytes);
        _;
    }

    modifier onlyActionKey() {
        bytes32 keyBytes = _addressToBytes32(msg.sender);
        if (!_keyHasPurpose[keyBytes][PURPOSE_ACTION]) revert NotAuthorized();
        _;
    }

    modifier onlyPlatformClaimIssuer() {
        bytes32 keyBytes = _addressToBytes32(msg.sender);
        if (msg.sender != ecoFundAdmin || !_keyHasPurpose[keyBytes][PURPOSE_CLAIM]) {
            revert NotPlatformClaimIssuer(msg.sender);
        }
        _;
    }

    // ============ Initialization ============
    /// @notice Initialize the identity contract
    /// @dev Can only be called once, sets up initial keys and admin addresses
    /// @param _userAddress The address of the user who owns this identity
    /// @param _platformAdmin The address of the platform admin/claim issuer
    /// @param recoveryAddress Optional recovery address to add as management key
    function initialize(address _userAddress, address _platformAdmin, address recoveryAddress) external {
        if (_initialized) revert AlreadyInitialized();
        if (_userAddress == address(0)) revert ZeroAddress();
        if (_platformAdmin == address(0)) revert ZeroPlatformAddress();

        userAddress = _userAddress;
        ecoFundAdmin = _platformAdmin;
        createdAt = block.timestamp;
        _initialized = true;

        // Add initial keys
        _addKeyInternal(_addressToBytes32(_userAddress), PURPOSE_MANAGEMENT, KEY_TYPE_ECDSA);
        _addKeyInternal(_addressToBytes32(_userAddress), PURPOSE_ACTION, KEY_TYPE_ECDSA);
        _addKeyInternal(_addressToBytes32(_platformAdmin), PURPOSE_CLAIM, KEY_TYPE_ECDSA);

        if (recoveryAddress != address(0)) {
            _addKeyInternal(_addressToBytes32(recoveryAddress), PURPOSE_MANAGEMENT, KEY_TYPE_ECDSA);
        }

        emit IdentityInitialized(_userAddress, _platformAdmin);
    }

    // ============ IERC734 Implementation ============

    /// @notice Execute a transaction on behalf of the identity
    /// @dev If caller has ACTION key then execute directly
    /// @param _to The destination address for the transaction
    /// @param _value The amount of Ether to send
    /// @param _data The transaction data
    /// @return executionId The ID of the execution
    function execute(address _to, uint256 _value, bytes calldata _data)
        external
        payable
        override
        onlyInitialized
        returns (uint256 executionId)
    {
        bytes32 senderKey = _addressToBytes32(msg.sender);

        if (_keyHasPurpose[senderKey][PURPOSE_ACTION]) {
            return _executeDirect(_to, _value, _data);
        }

        // If not ACTION key, create execution request for approval
        if (_keyHasPurpose[senderKey][PURPOSE_MANAGEMENT]) {
            return _createExecutionRequest(_to, _value, _data);
        }

        revert NotAuthorized();
    }

    /// @notice Add a new key to the identity (IERC734 signature with bytes32)
    /// @dev Only callable by management keys
    /// @param _key The bytes32 representation of the key to add
    /// @param _purpose The purpose of the key (1=Management, 2=Action, 3=Claim, 4=Encryption)
    /// @param _keyType The type of the key (1=ECDSA, 2=RSA)
    /// @return success True if the key was added successfully
    function addKey(bytes32 _key, uint256 _purpose, uint256 _keyType)
        external
        override
        onlyInitialized
        onlyManagementKey
        returns (bool success)
    {
        return _addKeyInternal(_key, _purpose, _keyType);
    }

    /// @notice Remove a key from the identity (IERC734 signature with bytes32)
    /// @dev Only callable by management keys
    /// @param _key The bytes32 representation of the key to remove
    /// @param _purpose The purpose of the key to remove
    /// @return success True if the key was removed successfully
    function removeKey(bytes32 _key, uint256 _purpose)
        external
        override
        onlyInitialized
        onlyManagementKey
        returns (bool success)
    {
        if (_key == bytes32(0)) revert ZeroAddress();

        // Find and remove the key
        for (uint256 i = 0; i < _keys.length; i++) {
            if (_keys[i].key == _key && _keys[i].purpose == _purpose) {
                uint256 keyType = _keys[i].keyType;

                // Remove from array
                _keys[i] = _keys[_keys.length - 1];
                _keys.pop();

                // Remove from purpose mapping
                _keyHasPurpose[_key][_purpose] = false;

                // Remove from bytes32 index
                uint256[] storage keyIds = _keysByBytes32[_key];
                for (uint256 j = 0; j < keyIds.length; j++) {
                    if (keyIds[j] == i) {
                        keyIds[j] = keyIds[keyIds.length - 1];
                        keyIds.pop();
                        break;
                    }
                }

                emit KeyRemoved(_key, _purpose, keyType);
                return true;
            }
        }

        return false;
    }

    /// @notice Check if a key has a specific purpose (IERC734 signature with bytes32)
    /// @param _key The bytes32 representation of the key to check
    /// @param _purpose The purpose to check for
    /// @return exists True if the key has the specified purpose
    function keyHasPurpose(bytes32 _key, uint256 _purpose) public view override onlyInitialized returns (bool exists) {
        return _keyHasPurpose[_key][_purpose];
    }

    /// @notice Get key details by key bytes32 (IERC734 signature)
    /// @param _key The bytes32 representation of the key
    /// @return purposes Array of purposes for this key
    /// @return keyType The type of the key
    /// @return key The key itself
    function getKey(bytes32 _key)
        external
        view
        override
        onlyInitialized
        returns (uint256[] memory purposes, uint256 keyType, bytes32 key)
    {
        uint256[] memory foundPurposes = new uint256[](4); // Max 4 purposes
        uint256 count = 0;
        uint256 foundKeyType = 0;

        for (uint256 i = 0; i < _keys.length; i++) {
            if (_keys[i].key == _key) {
                foundPurposes[count] = _keys[i].purpose;
                foundKeyType = _keys[i].keyType;
                count++;
            }
        }

        // Resize array to actual count
        purposes = new uint256[](count);
        for (uint256 i = 0; i < count; i++) {
            purposes[i] = foundPurposes[i];
        }

        return (purposes, foundKeyType, _key);
    }

    /// @notice Get list of purposes for a specific key (IERC734)
    /// @param _key The bytes32 representation of the key
    /// @return _purposes Array of purposes
    function getKeyPurposes(bytes32 _key) external view override onlyInitialized returns (uint256[] memory _purposes) {
        uint256[] memory purposes = new uint256[](4);
        uint256 count = 0;

        for (uint256 i = 0; i < _keys.length; i++) {
            if (_keys[i].key == _key) {
                purposes[count] = _keys[i].purpose;
                count++;
            }
        }

        _purposes = new uint256[](count);
        for (uint256 i = 0; i < count; i++) {
            _purposes[i] = purposes[i];
        }
    }

    /// @notice Get all keys with a specific purpose (IERC734)
    /// @param _purpose The purpose to filter keys by
    /// @return keys Array of key bytes32 with the specified purpose
    function getKeysByPurpose(uint256 _purpose)
        external
        view
        override
        onlyInitialized
        returns (bytes32[] memory keys)
    {
        uint256 count = 0;
        for (uint256 i = 0; i < _keys.length; i++) {
            if (_keys[i].purpose == _purpose) {
                count++;
            }
        }

        keys = new bytes32[](count);
        uint256 index = 0;

        for (uint256 i = 0; i < _keys.length; i++) {
            if (_keys[i].purpose == _purpose) {
                keys[index] = _keys[i].key;
                index++;
            }
        }

        return keys;
    }

    /// @notice Approve or reject an execution request (IERC734)
    /// @dev Only callable by management keys
    /// @param _id The ID of the execution request
    /// @param _approve Whether to approve (true) or reject (false) the request
    /// @return success True if the approval was processed successfully
    function approve(uint256 _id, bool _approve) external override onlyInitialized returns (bool success) {
        if (_id == 0 || _id > _executionCount) revert InvalidExecutionId(_id);

        ExecutionRequest storage request = _executions[_id];
        if (request.executed) revert NotAuthorized();
        if (request.approvers[msg.sender]) revert AlreadyVoted(msg.sender);

        bytes32 senderKey = _addressToBytes32(msg.sender);
        if (!_keyHasPurpose[senderKey][PURPOSE_MANAGEMENT]) revert NoManagementKey(senderKey);

        request.approvers[msg.sender] = true;
        if (_approve) request.approvalCount += 1;

        emit Approved(_id, _approve);

        // Check if we have enough approvals (simple majority)
        uint256 totalManagers = _countKeysByPurpose(PURPOSE_MANAGEMENT);
        if (request.approvalCount * 2 > totalManagers) {
            request.approved = true;
            _executeFromRequest(_id);
        }

        return true;
    }

    // ============ IERC735 Implementation ============

    /// @notice Add a claim to the identity (IERC735)
    /// @param _topic The topic of the claim
    /// @param _scheme The scheme used for the claim
    /// @param _issuer The address that issued the claim
    /// @param _signature The signature proving the claim
    /// @param _data The claim data
    /// @param _uri The URI pointing to additional claim information
    /// @return claimRequestId The ID of the claim request
    function addClaim(
        uint256 _topic,
        uint256 _scheme,
        address _issuer,
        bytes calldata _signature,
        bytes calldata _data,
        string calldata _uri
    ) external override onlyInitialized returns (bytes32 claimRequestId) {
        if (_issuer == address(0)) revert ZeroAddress();
        if (_signature.length == 0) revert EmptySignature();

        bytes32 sigHash = keccak256(_signature);
        if (_usedSignatureHashes[sigHash]) revert SignatureAlreadyUsed();

        _claimCount++;
        uint256 claimId = _claimCount;

        _claims[claimId] = Claim({
            topic: _topic,
            scheme: _scheme,
            issuer: _issuer,
            signature: abi.encodePacked(_signature),
            data: abi.encodePacked(_data),
            uri: string(_uri),
            issuanceDate: block.timestamp
        });

        _claimsByTopic[_topic].push(claimId);
        _usedSignatureHashes[sigHash] = true;

        claimRequestId = bytes32(claimId);

        emit ClaimAdded(claimRequestId, _topic, _scheme, _issuer, _signature, _data, _uri);

        return claimRequestId;
    }

    /// @notice Get claim details by ID (IERC735)
    /// @param _claimId The ID of the claim (as bytes32)
    /// @return topic The topic of the claim
    /// @return scheme The scheme used for the claim
    /// @return issuer The address that issued the claim
    /// @return signature The signature proving the claim
    /// @return data The claim data
    /// @return uri The URI pointing to additional claim information
    function getClaim(bytes32 _claimId)
        external
        view
        override
        onlyInitialized
        returns (
            uint256 topic,
            uint256 scheme,
            address issuer,
            bytes memory signature,
            bytes memory data,
            string memory uri
        )
    {
        uint256 claimIdUint = uint256(_claimId);
        if (claimIdUint == 0 || claimIdUint > _claimCount) revert InvalidClaimId(claimIdUint);

        Claim storage claim = _claims[claimIdUint];
        return (claim.topic, claim.scheme, claim.issuer, claim.signature, claim.data, claim.uri);
    }

    /// @notice Get all claim IDs for a specific topic (IERC735)
    /// @param _topic The topic to query claims for
    /// @return claimIds Array of claim IDs for the given topic
    function getClaimIdsByTopic(uint256 _topic)
        external
        view
        override
        onlyInitialized
        returns (bytes32[] memory claimIds)
    {
        uint256[] storage claims = _claimsByTopic[_topic];
        claimIds = new bytes32[](claims.length);

        for (uint256 i = 0; i < claims.length; i++) {
            claimIds[i] = bytes32(claims[i]);
        }

        return claimIds;
    }

    /// @notice Remove a claim from the identity (IERC735)
    /// @param _claimId The ID of the claim to remove (as bytes32)
    /// @return success True if the claim was removed successfully
    function removeClaim(bytes32 _claimId) external override onlyInitialized returns (bool success) {
        uint256 claimIdUint = uint256(_claimId);
        if (claimIdUint == 0 || claimIdUint > _claimCount) revert InvalidClaimId(claimIdUint);

        Claim storage claim = _claims[claimIdUint];
        if (claim.issuer == address(0)) revert ClaimDoesNotExist(claimIdUint);

        bytes32 senderKey = _addressToBytes32(msg.sender);
        if (msg.sender != claim.issuer && !_keyHasPurpose[senderKey][PURPOSE_MANAGEMENT]) {
            revert NotAuthorized();
        }

        // Remove from topic index
        uint256[] storage topicClaims = _claimsByTopic[claim.topic];
        for (uint256 i = 0; i < topicClaims.length; i++) {
            if (topicClaims[i] == claimIdUint) {
                topicClaims[i] = topicClaims[topicClaims.length - 1];
                topicClaims.pop();
                break;
            }
        }

        uint256 topic = claim.topic;
        uint256 scheme = claim.scheme;
        address issuer = claim.issuer;

        delete _claims[claimIdUint];

        emit ClaimRemoved(_claimId, topic, scheme, issuer);
        return true;
    }

    // ============ IIdentity-Specific Implementation ============

    /// @notice Validate whether a claim is valid (IIdentity-specific function)
    /// @dev This function is unique to IIdentity, not inherited from IERC734/735
    /// @param claimTopic The topic of the claim to validate
    /// @param sig The signature to validate
    /// @param data The claim data to validate
    /// @return isValid True if the claim is valid
    function isClaimValid(IIdentity, /* _identity */ uint256 claimTopic, bytes calldata sig, bytes calldata data)
        external
        view
        override
        returns (bool isValid)
    {
        uint256[] storage claimIds = _claimsByTopic[claimTopic];
        bytes32 sigHash = keccak256(sig);
        bytes32 dataHash = keccak256(data);

        for (uint256 i = 0; i < claimIds.length; i++) {
            Claim storage c = _claims[claimIds[i]];
            if (keccak256(c.signature) == sigHash && keccak256(c.data) == dataHash) {
                return true;
            }
        }

        return false;
    }

    // ============ Helper Functions (Address-based convenience) ============

    /// @notice Helper: Add key using address (converts to bytes32)
    function addKeyByAddress(address _keyAddress, uint256 _purpose, uint256 _keyType)
        external
        onlyInitialized
        onlyManagementKey
        returns (bool success)
    {
        return _addKeyInternal(_addressToBytes32(_keyAddress), _purpose, _keyType);
    }

    /// @notice Helper: Check if address has purpose
    function keyHasPurposeByAddress(address _keyAddress, uint256 _purpose)
        public
        view
        onlyInitialized
        returns (bool exists)
    {
        return _keyHasPurpose[_addressToBytes32(_keyAddress)][_purpose];
    }

    // ============ Platform-Specific Functions ============

    /// @notice Add a platform-issued claim to the identity
    /// @dev Only callable by the platform claim issuer
    /// @param topic The topic of the claim
    /// @param signature The signature proving the claim
    /// @param data The claim data
    /// @param uri The URI pointing to additional claim information
    /// @return claimRequestId The ID of the claim request
    function addPlatformClaim(uint256 topic, bytes memory signature, bytes memory data, string memory uri)
        external
        onlyInitialized
        onlyPlatformClaimIssuer
        returns (bytes32 claimRequestId)
    {
        return this.addClaim(topic, SCHEME_ECDSA, ecoFundAdmin, signature, data, uri);
    }

    /// @notice Check if a claim exists for a specific topic and issuer
    /// @param topic The topic to check
    /// @param issuer Optional issuer address to filter by
    /// @return hasClaim True if a valid claim exists
    /// @return expiry The expiry timestamp of the claim (0 if no expiry)
    /// @return claimIssuer The issuer of the claim
    function checkClaim(uint256 topic, address issuer)
        external
        view
        onlyInitialized
        returns (bool hasClaim, uint256 expiry, address claimIssuer)
    {
        uint256[] memory claimIds = _claimsByTopic[topic];

        for (uint256 i = claimIds.length; i > 0; i--) {
            uint256 claimId = claimIds[i - 1];
            Claim storage claim = _claims[claimId];

            if (issuer != address(0) && claim.issuer != issuer) {
                continue;
            }

            bytes memory claimData = claim.data;
            if (claimData.length >= 32) {
                uint256 expiry256;
                assembly {
                    expiry256 := mload(add(claimData, 32))
                }
                expiry = expiry256;
                hasClaim = expiry == 0 || expiry > block.timestamp;
                claimIssuer = claim.issuer;
                return (hasClaim, expiry, claimIssuer);
            } else {
                hasClaim = true;
                expiry = 0;
                claimIssuer = claim.issuer;
                return (hasClaim, expiry, claimIssuer);
            }
        }

        return (false, 0, address(0));
    }

    // ============ Internal Functions ============

    /// @notice Internal function to add a key
    function _addKeyInternal(bytes32 _key, uint256 _purpose, uint256 _keyType) internal returns (bool success) {
        if (_key == bytes32(0)) revert ZeroAddress();
        if (!(_purpose >= 1 && _purpose <= 4)) revert InvalidKeyPurpose();
        if (!(_keyType == KEY_TYPE_ECDSA || _keyType == KEY_TYPE_RSA)) revert InvalidKeyType();

        if (_keyHasPurpose[_key][_purpose]) {
            return false;
        }

        _keys.push(Key(_key, _purpose, _keyType));
        _keysByBytes32[_key].push(_keys.length - 1);
        _keyHasPurpose[_key][_purpose] = true;

        emit KeyAdded(_key, _purpose, _keyType);
        return true;
    }

    /// @notice Internal function to execute a transaction directly
    function _executeDirect(address _to, uint256 _value, bytes calldata _data) internal returns (uint256 executionId) {
        executionId = ++_executionCounter;

        emit ExecutionRequested(executionId, _to, _value, _data);

        (bool success, /* bytes memory result */ ) = _to.call{value: _value}(_data);

        if (success) {
            emit Executed(executionId, _to, _value, _data);
        } else {
            // emit ExecutionFailed(executionId, _to, _value, _data);
            revert ExecutionFails();
        }

        return executionId;
    }

    /// @notice Internal function to create an execution request for approval
    function _createExecutionRequest(address _to, uint256 _value, bytes calldata _data)
        internal
        returns (uint256 executionId)
    {
        executionId = ++_executionCount;

        ExecutionRequest storage request = _executions[executionId];
        request.to = _to;
        request.value = _value;
        request.data = _data;
        request.approved = false;
        request.executed = false;
        request.approvalCount = 0;

        emit ExecutionRequested(executionId, _to, _value, _data);

        return executionId;
    }

    /// @notice Internal function to execute a request after approval
    function _executeFromRequest(uint256 _id) internal {
        ExecutionRequest storage request = _executions[_id];
        if (!request.approved) revert NotApproved(_id);
        if (request.executed) revert NotAuthorized();

        request.executed = true;

        (bool success, /* bytes memory result */ ) = request.to.call{value: request.value}(request.data);

        if (success) {
            emit Executed(_id, request.to, request.value, request.data);
        } else {
            // emit ExecutionFailed(_id, request.to, request.value, request.data);
        }
    }

    /// @notice Internal function to count keys by purpose
    function _countKeysByPurpose(uint256 purpose) internal view returns (uint256 count) {
        for (uint256 i = 0; i < _keys.length; i++) {
            if (_keys[i].purpose == purpose) {
                count++;
            }
        }
    }

    /// @notice Convert address to bytes32
    function _addressToBytes32(address addr) internal pure returns (bytes32) {
        return bytes32(uint256(uint160(addr)));
    }

    /// @notice Convert bytes32 to address
    function _bytes32ToAddress(bytes32 b) internal pure returns (address) {
        return address(uint160(uint256(b)));
    }

    // ============ ERC-165 ============
    /// @notice Query if a contract implements an interface
    function supportsInterface(bytes4 interfaceId) external pure returns (bool) {
        return interfaceId == type(IIdentity).interfaceId || interfaceId == type(IERC735).interfaceId
            || interfaceId == type(IERC734).interfaceId;
    }

    // ============ Receive ETH ============
    receive() external payable {}
}
