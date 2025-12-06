// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {LibAppStorage} from "../libraries/LibAppStorage.sol";
import {IClaimIssuer} from "lib/solidity/contracts/interface/IClaimIssuer.sol";
import {IIdentity} from "lib/solidity/contracts/interface/IIdentity.sol";
import {IdentityConstants} from "../constants/IdentityConstants.sol";

interface IIdentityWithERC165 is IIdentity {
    function supportsInterface(bytes4 interfaceId) external view returns (bool);
}

interface IIdentityFactory {
    function createIdentityForUser(address user) external returns (address);
}

/**
 * @title IdentityFacet
 * @author EcoFundMe Team
 * @notice This Diamond Facet manages decentralized identities (ONCHAINID standard) for the EcoFundMe platform.
 * It is the core service for user verification, handling the registration of user identities and the validation of regulatory claims
 * such as Know Your Customer (KYC), Know Your Business (KYB), and Accredited Investor status from trusted third-party issuers.
 *
 * @dev
 * This facet is crucial for enforcing regulatory and platform access requirements.
 *
 * The facet operates by:
 * 1.  **Registration (`registerUser`)**: Interacting with the `IIdentityFactory` to deploy a new ONCHAINID Identity contract
 * for a user (e.g., wallet address) and storing a bidirectional link in the `LibAppStorage`.
 * 2.  **Linking (`linkIdentity`)**: Allowing users who already have an Identity contract to link it to their platform wallet.
 * 3.  **Verification (`verifyIdentityClaims`)**: Querying the user's linked Identity contract for claims (using `getClaimIdsByTopic`)
 * and checking if those claims were issued by a platform-trusted issuer and are still valid (not expired).
 * 4.  **Admin**: Configuring the trusted list of claim issuers and the identity factory address.
 *
 * ## How It Works with Imports
 * - `LibAppStorage`: Essential for accessing the shared Diamond storage (`s.userToIdentity`, `s.trustedClaimIssuer`, etc.)
 * to maintain persistent state across all facets of the Diamond proxy.
 * - `IClaimIssuer`: Defines the external interface for trusted issuers, primarily used to call `isClaimValid()` to cryptographically
 * verify a claim's authenticity and validity before granting access or status (like `isKYBVerified`).
 * - `IIdentity` / `IIdentityWithERC165`: Defines the standard interface for the user's ONCHAINID Identity contract, allowing this facet
 * to query for claims (`getClaimIdsByTopic` and `getClaim`).
 * - `IIdentityFactory`: Defines the interface for the contract responsible for deploying new, standardized Identity contracts for users.
 *
 * ## Example Scenario
 * Imagine two users: Jimi, an individual, and Christie, representing a company.
 *
 * 1.  **Admin Setup**: The platform admin calls `configureTrustedIssuer(VerifierCorp, [CLAIM_TOPIC_KYC, CLAIM_TOPIC_KYB], true)`
 * to mark 'VerifierCorp' as a trusted entity for issuing both KYC and KYB claims.
 *
 * 2.  **Jimi (Individual)**:
 * - Jimi calls `registerUser()`. The facet calls the `IIdentityFactory` to deploy a new identity contract at `0xAA...` for his wallet `0x11...`.
 * - Jimi  completes KYC with 'VerifierCorp'. 'VerifierCorp' adds a KYC claim (Topic 1) to Jimi 's identity contract `0xAA...`.
 * - When Jimi  tries to donate, `canDonate(0x11..., 100)` calls `isKYCVerified(0x11...)`, which checks `_verifyClaim` on `0xAA...`.
 * Since a valid claim from a trusted issuer ('VerifierCorp') is found, the function returns `true`.
 *
 * 3.  **Innovate Inc. (Company)**:
 * - The wallet `0x22...` (controlled by Christie) also calls `registerUser()`, deploying identity contract `0xBB...`.
 * - Innovate Inc. (via Christie) completes KYB with 'VerifierCorp'. 'VerifierCorp' adds a KYB claim (Topic 2) to identity contract `0xBB...`.
 * - When Christie tries to create a campaign, `canCreateCampaign(0x22...)` calls `isKYBVerified(0x22...)`, which checks `_verifyClaim` on `0xBB...`.
 * Since a valid KYB claim from 'VerifierCorp' is found, the function returns `true`, allowing the campaign creation.
 */
contract IdentityFacet {
    using LibAppStorage for LibAppStorage.AppStorage;

    // ============ Custom Errors ============

    // Registration / Linking
    error IdentityFactoryNotSet();
    error UserAlreadyRegistered();
    error IdentityCreationFailed();
    error InvalidIdentityContract();
    error UserAlreadyLinked();
    error IdentityAlreadyInUse();
    error CallerNotIdentityContract();
    error ZeroAddressNotAllowed();

    // Claims
    error NoIdentityLinked();
    error ClaimTopicMismatch();
    error UntrustedClaimIssuer();
    error ClaimValidationFailed();

    // payment checks
    error AmountBasedChecksNotImplemented();

    // Admin
    error NotAdmin();

    // ============ Constants ============

    /// @notice ONCHAINID claim topic for individual KYC verification
    uint256 public constant TOPIC_KYC = IdentityConstants.CLAIM_TOPIC_KYC;

    /// @notice ONCHAINID claim topic for business KYB verification
    uint256 public constant TOPIC_KYB = IdentityConstants.CLAIM_TOPIC_KYB;

    /// @notice ONCHAINID claim topic for accredited investor status
    uint256 public constant TOPIC_ACCREDITED = IdentityConstants.CLAIM_TOPIC_ACCREDITED;

    struct ClaimDetails {
        uint256 topic;
        address claimIssuer;
        bytes signature;
        bytes data;
    }

    // ============ Events ============

    /// @notice Emitted when a user registers their identity contract
    /// @param user The wallet address of the user
    /// @param identityContract The ONCHAINID identity contract address
    event IdentityRegistered(address indexed user, address indexed identityContract);

    /// @notice Emitted when an identity claim is verified
    /// @param user The user whose claim was verified
    /// @param identityContract The identity contract containing the claim
    /// @param claimTopic The verified claim topic (KYC/KYB/etc)
    /// @param claimIssuer The issuer who provided the claim
    /// @param claimExpiry When the claim expires (0 for non-expiring)
    event ClaimVerified(
        address indexed user,
        address indexed identityContract,
        uint256 claimTopic,
        address claimIssuer,
        uint256 claimExpiry
    );

    /// @notice Emitted when a trusted issuer is added or removed
    /// @param issuer The claim issuer address
    /// @param topics Array of claim topics the issuer is authorized for
    /// @param isTrusted True if added as trusted, false if removed
    event TrustedIssuerUpdated(address indexed issuer, uint256[] topics, bool isTrusted);

    /// @notice Emitted when the identity factory address is updated
    /// @param factoryAddress The new identity factory contract address
    event IdentityFactoryUpdated(address indexed factoryAddress);

    // ============ Modifiers ============

    /// @notice Restrict access to platform admin only
    modifier onlyAdmin() {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        s.requireAdmin();
        _;
    }

    // ============ User Registration Functions ============

    /// @notice Register a user with a new ONCHAINID identity contract
    /// @dev Calls the identity factory to deploy a new identity contract for the user
    ///      Stores bidirectional mappings between user wallet and identity contract
    /// @return identityContract The address of the newly deployed identity contract
    function registerUser() external returns (address identityContract) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();

        if (s.identityFactory == address(0)) revert IdentityFactoryNotSet();

        if (s.userToIdentity[msg.sender] != address(0)) revert UserAlreadyRegistered();

        // Call factory to deploy identity contract (implementation specific)
        // In practice, you'd call a method on the factory
        // For now, this is a placeholder - factory implementation will be separate

        IIdentityFactory factory = IIdentityFactory(s.identityFactory);
        identityContract = factory.createIdentityForUser(msg.sender);
        if (identityContract == address(0)) revert InvalidIdentityContract();

        // Alternative low-level call (if factory interface is not known)
        bytes memory callData = abi.encodeWithSignature("createIdentityForUser(address)", msg.sender);
        (bool success, bytes memory result) = s.identityFactory.call(callData);
        if (!success) revert IdentityCreationFailed();

        identityContract = abi.decode(result, (address));
        if (identityContract == address(0)) revert InvalidIdentityContract();

        // Store bidirectional mappings
        s.userToIdentity[msg.sender] = identityContract;
        s.identityToUser[identityContract] = msg.sender;

        // Initialize identity info
        s.identities[msg.sender] = LibAppStorage.IdentityInfo({
            identityContract: identityContract,
            kybClaimIssuer: address(0),
            kybClaimExpiresAt: 0,
            linkedAt: uint64(block.timestamp),
            isVerified: false
        });

        emit IdentityRegistered(msg.sender, identityContract);
    }

    /// @notice Link an existing ONCHAINID identity contract to a user
    /// @dev Used when a user already has an ONCHAINID identity contract deployed elsewhere
    ///      Must be called by the user's identity contract via execute() method
    /// @param user The wallet address of the user owning the identity contract
    /// @param identityContract The ONCHAINID identity contract address to link
    function linkIdentity(address user, address identityContract) external {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();

        // require(user != address(0), "Zero user address");
        // require(identityContract != address(0), "Zero identity address");
        if (user == address(0) || identityContract == address(0)) revert ZeroAddressNotAllowed();
        if (s.userToIdentity[user] != address(0)) revert UserAlreadyLinked();

        if (s.identityToUser[identityContract] != address(0)) revert IdentityAlreadyInUse();

        // Verify caller is the identity contract itself
        if (msg.sender != identityContract) revert CallerNotIdentityContract();

        // Verify it's a valid ONCHAINID identity contract
        if (!_isValidIdentityContract(identityContract)) revert InvalidIdentityContract();

        // Store bidirectional mappings
        s.userToIdentity[user] = identityContract;
        s.identityToUser[identityContract] = user;

        // Initialize identity info
        s.identities[user] = LibAppStorage.IdentityInfo({
            identityContract: identityContract,
            kybClaimIssuer: address(0),
            kybClaimExpiresAt: 0,
            linkedAt: uint64(block.timestamp),
            isVerified: false
        });

        emit IdentityRegistered(user, identityContract);
    }

    // ============ Claim Verification Functions ============

    /// @notice Verify multiple identity claims for a user
    /// @dev Checks for required KYC/KYB/Accredited claims from trusted issuers
    /// @param user The user address to verify claims for
    /// @param requiredTopics Array of claim topics to verify (KYC=1, KYB=2, etc)
    /// @return verified Array of booleans indicating claim validity
    /// @return expiries Array of claim expiry timestamps (0 for non-expiring)
    /// @return issuers Array of claim issuer addresses for each verified claim
    function verifyIdentityClaims(address user, uint256[] calldata requiredTopics)
        external
        view
        returns (bool[] memory verified, uint64[] memory expiries, address[] memory issuers)
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        address identityContract = s.userToIdentity[user];

        if (identityContract == address(0)) revert NoIdentityLinked();

        verified = new bool[](requiredTopics.length);
        expiries = new uint64[](requiredTopics.length);
        issuers = new address[](requiredTopics.length);

        for (uint256 i = 0; i < requiredTopics.length; i++) {
            (verified[i], expiries[i], issuers[i]) = _verifyClaim(identityContract, requiredTopics[i]);
        }

        return (verified, expiries, issuers);
    }

    /// @notice Check if a user has valid KYB (Know Your Business) verification
    /// @dev Specifically checks for CLAIM_TOPIC_KYB from trusted issuers
    /// @param user The user address to check
    /// @return hasKYB True if user has valid KYB claim
    /// @return expiry When the KYB claim expires (0 for non-expiring)
    /// @return issuer The address of the KYB claim issuer
    function isKYBVerified(address user) public view returns (bool hasKYB, uint64 expiry, address issuer) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        address identityContract = s.userToIdentity[user];

        if (identityContract == address(0)) {
            return (false, 0, address(0));
        }

        return _verifyClaim(identityContract, IdentityConstants.CLAIM_TOPIC_KYB);
    }

    /// @notice Check if a user has valid KYC (Know Your Customer) verification
    /// @param user The user address to check
    /// @return hasKYC True if user has valid KYC claim
    /// @return expiry When the KYC claim expires (0 for non-expiring)
    /// @return issuer The address of the KYC claim issuer
    function isKYCVerified(address user) public view returns (bool hasKYC, uint64 expiry, address issuer) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        address identityContract = s.userToIdentity[user];

        if (identityContract == address(0)) {
            return (false, 0, address(0));
        }

        return _verifyClaim(identityContract, IdentityConstants.CLAIM_TOPIC_KYC);
    }

    /// @notice Get comprehensive identity status for a user
    /// @param user The user address to query
    /// @return identityContract The user's ONCHAINID identity contract address
    /// @return hasKYB True if user has valid KYB claim
    /// @return kybExpiry KYB claim expiry timestamp (0 for non-expiring)
    /// @return kybIssuer KYB claim issuer address
    /// @return hasKYC True if user has valid KYC claim
    /// @return kycExpiry KYC claim expiry timestamp (0 for non-expiring)
    /// @return kycIssuer KYC claim issuer address
    /// @return isVerified Manual verification flag (admin override)
    /// @return linkedAt When the identity was linked to the platform
    function getIdentityStatus(address user)
        public
        view
        returns (
            address identityContract,
            bool hasKYB,
            uint64 kybExpiry,
            address kybIssuer,
            bool hasKYC,
            uint64 kycExpiry,
            address kycIssuer,
            bool isVerified,
            uint64 linkedAt
        )
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        LibAppStorage.IdentityInfo storage identity = s.identities[user];

        identityContract = identity.identityContract;
        linkedAt = identity.linkedAt;
        isVerified = identity.isVerified;

        if (identityContract != address(0)) {
            (hasKYB, kybExpiry, kybIssuer) = _verifyClaim(identityContract, IdentityConstants.CLAIM_TOPIC_KYB);
            (hasKYC, kycExpiry, kycIssuer) = _verifyClaim(identityContract, IdentityConstants.CLAIM_TOPIC_KYC);
        }
    }

    /// @notice Check if a user can create campaigns (requires KYB verification)
    /// @dev Convenience function for CampaignFacet to check creator eligibility
    /// @param user The user address to check
    /// @return True if user has valid KYB verification, false otherwise
    function canCreateCampaign(address user) external view returns (bool) {
        (bool hasKYB,,) = isKYBVerified(user);
        return hasKYB;
    }

    /// @notice Check if a user can donate (with amount-based KYC requirements)
    /// @dev For institutional donations above threshold, KYC verification is required
    /// @param user The user address to check
    /// @param amount The donation amount (for threshold checking)
    /// @return True if user can donate the specified amount, false otherwise
    function canDonate(address user, uint256 amount) external view returns (bool) {
        (bool hasKYC,,) = isKYCVerified(user);

        if (amount <= 0) revert AmountBasedChecksNotImplemented();
        // For now, we are checking just KYC. Could add amount thresholds later
        // Example: if (amount > INSTITUTIONAL_THRESHOLD) return hasKYC;
        // For simplicity, require KYC for all donations in this example
        // For example INSTITUTIONAL_THRESHOLD = 10,000 tokens
        return hasKYC;
    }

    // ============ Internal Helper Functions ============

    /// @notice Verify a specific claim from an identity contract
    /// @dev Internal function that checks claim validity, issuer trust, and expiration
    /// @param identityContract The ONCHAINID identity contract address
    /// @param claimTopic The claim topic to verify (KYC=1, KYB=2, etc)
    /// @return isValid True if claim is valid and not expired
    /// @return expiry Claim expiry timestamp (0 for non-expiring)
    /// @return issuer The claim issuer address
    function _verifyClaim(address identityContract, uint256 claimTopic)
        internal
        view
        returns (bool isValid, uint64 expiry, address issuer)
    {
        // Retrieve the diamond's application storage struct.
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();

        // Start a try-catch block to handle potential failures when calling the external Identity contract.
        // Call the external identity contract to get all claim IDs associated with the given topic.
        try IIdentity(identityContract).getClaimIdsByTopic(claimTopic) returns (bytes32[] memory claimIds) {
            // If no claim IDs are returned for the topic, the claim is not found, so return invalid.
            if (claimIds.length == 0) {
                return (false, 0, address(0));
            }

            // Define a maximum number of claims to check to prevent hitting gas limits on contracts with many claims.
            uint256 maxChecks = 10;
            // Determine the actual number of iterations: either the full length or maxChecks, whichever is smaller.
            uint256 iterations = claimIds.length > maxChecks ? maxChecks : claimIds.length;

            // Loop through the *most recent* claims (by iterating backwards from the end of the array, `claimIds.length - 1`).
            for (uint256 i = 0; i < iterations; i++) {
                // Calculate the index for the latest claim in the array (iterating backwards from end).
                uint256 index = claimIds.length - 1 - i;
                bytes32 claimId = claimIds[index];

                // Extract claim details (topic, issuer, signature, data) from the Identity contract using an internal helper function.
                (uint256 topic, address claimIssuer, bytes memory signature, bytes memory data) =
                    _getClaimDetails(identityContract, claimId);

                // Skip this claim if its topic doesn't match the requested topic (shouldn't happen, but defensive check).
                if (topic != claimTopic) {
                    continue;
                }

                // Check if the claim's issuer is registered as a trusted issuer in the local diamond storage.
                // If the issuer is not trusted, skip this claim and check the previous one.
                if (!s.trustedClaimIssuer[claimIssuer]) {
                    continue;
                }

                // Assume the claim is invalid until proven otherwise by the issuer.
                bool claimValid;
                // Call the external ClaimIssuer contract to verify the claim's validity (e.g., check the signature).
                try IClaimIssuer(claimIssuer).isClaimValid(IIdentity(identityContract), claimTopic, signature, data)
                returns (bool ok) {
                    // If the call succeeds, set claimValid to the result from the issuer.
                    claimValid = ok;
                } catch {
                    // If the external call to the issuer fails (reverts), the claim is considered invalid.
                    claimValid = false;
                }

                // If the claim is determined to be invalid by the issuer, skip to the next claim.
                if (!claimValid) {
                    continue;
                }

                // --- Claim is valid and issued by a trusted party; now check expiration ---

                // Check if the claim data is long enough to potentially contain an expiry timestamp (at least 32 bytes).
                if (data.length >= 32) {
                    uint256 expiry256;
                    // Use inline assembly to read the 32 bytes at offset 32 from the start of the `data` bytes array.
                    // This is a common pattern to extract a Solidity `uint256` value appended to the data.
                    assembly {
                        expiry256 := mload(add(data, 32)) // Reads the first 32 bytes (which should be the expiry)
                    }
                    // Cast the 256-bit expiry value to the expected 64-bit return type.
                    expiry = uint64(expiry256);
                    // The claim is valid if:
                    // 1. Expiry is 0 (meaning non-expiring).
                    // 2. OR the expiry is greater than the current block timestamp (meaning not yet expired).
                    isValid = expiry == 0 || expiry > block.timestamp;
                } else {
                    // If the data is too short, assume it's a non-expiring claim.
                    isValid = true;
                    expiry = 0;
                }

                // If the claim is found to be valid (not expired), return its details immediately and stop searching.
                if (isValid) {
                    return (true, expiry, claimIssuer);
                }
            }
        } catch {
            // If the initial call to `getClaimIdsByTopic` on the Identity contract failed (e.g., contract doesn't exist/reverted).
            // The function will fall through to the final return statement.
        }

        // If the loop finishes without finding a valid, non-expired claim, or if the initial call failed, return invalid.
        return (false, 0, address(0));
    }
    // function _verifyClaim(address identityContract, uint256 claimTopic)
    //     internal
    //     view
    //     returns (bool isValid, uint64 expiry, address issuer)
    // {
    //     LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();

    //     try IIdentity(identityContract).getClaimIdsByTopic(claimTopic) returns (bytes32[] memory claimIds) {
    //         if (claimIds.length == 0) {
    //             return (false, 0, address(0));
    //         }

    //          uint256 maxChecks = 10;
    //         uint256 iterations = claimIds.length > maxChecks ? maxChecks : claimIds.length;

    //         // Check most recent claims first (assuming last is most recent)
    //         //
    //        for (uint256 i = 0; i < iterations; i++) {
    //             uint256 index = claimIds.length - 1 - i;
    //             bytes32 claimId = claimIds[index];

    //             // Get claim details from identity contract
    //             (
    //                 uint256 topic,
    //                 , // uint256 scheme
    //                 address claimIssuer,
    //                 bytes memory signature,
    //                 bytes memory data,
    //                 /* string memory uri */
    //             ) = IIdentity(identityContract).getClaim(claimId);

    //             // If there is a Topic mismatch → ignore
    //             if (topic != claimTopic) {
    //                 continue;
    //             }

    //             // If the Issuer can not be trusted → ignore
    //             if (!s.trustedClaimIssuer[claimIssuer]) {
    //                 continue;
    //             }

    //             // Verify claim signature using IClaimIssuer interface
    //             bool claimValid;
    //             try IClaimIssuer(claimIssuer).isClaimValid(
    //                 IIdentity(identityContract),
    //                 claimTopic,
    //                 signature,
    //                 data
    //             ) returns (bool ok) {
    //                 claimValid = ok;
    //             } catch {
    //                 claimValid = false;
    //             }

    //             if (!claimValid) {
    //                 continue;
    //             }

    //             // Claim is valid - parse expiry from claim data if present
    //             if (data.length >= 32) {
    //                 uint256 expiry256;
    //                 assembly {
    //                     expiry256 := mload(add(data, 32))
    //                 }
    //                 expiry = uint64(expiry256);
    //                 isValid = expiry == 0 || expiry > block.timestamp;
    //             } else {
    //                 // No expiry specified - assume valid forever
    //                 isValid = true;
    //                 expiry = 0;
    //             }

    //             if (isValid) {
    //                 return (true, expiry, claimIssuer);
    //             }
    //         }
    //     } catch {
    //         // Identity contract call failed or no claims found
    //     }

    //     return (false, 0, address(0));
    // }

    function _getClaimDetails(address identityContract, bytes32 claimId)
        internal
        view
        returns (uint256 topic, address claimIssuer, bytes memory signature, bytes memory data)
    {
        (
            uint256 _topic,
            , // scheme
            address _claimIssuer,
            bytes memory _signature,
            bytes memory _data,
            /* string memory uri */
        ) = IIdentity(identityContract).getClaim(claimId);

        return (_topic, _claimIssuer, _signature, _data);
    }

    /// @notice Check if an address is a valid ONCHAINID identity contract
    /// @dev Verifies contract supports IIdentity interface and is functional
    /// @param contractAddress The address to check
    /// @return True if address is a valid ONCHAINID identity contract
    function _isValidIdentityContract(address contractAddress) internal view returns (bool) {
        try IIdentityWithERC165(contractAddress).supportsInterface(type(IIdentity).interfaceId) returns (bool supported)
        {
            if (!supported) return false;

            // Try to call a simple view function to verify it's functional
            try IIdentity(contractAddress).getClaimIdsByTopic(IdentityConstants.CLAIM_TOPIC_KYC) {
                return true;
            } catch {
                return false;
            }
        } catch {
            return false;
        }
    }

    // ============ Admin Configuration Functions ============

    /// @notice Add or remove a trusted claim issuer
    /// @dev Only platform admin can configure trusted issuers
    /// @param issuer The claim issuer address to configure
    /// @param topics Array of claim topics the issuer is authorized for
    /// @param isTrusted True to add as trusted, false to remove
    function configureTrustedIssuer(address issuer, uint256[] calldata topics, bool isTrusted) external onlyAdmin {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();

        if (issuer != address(0)) revert ZeroAddressNotAllowed();
        if (s.trustedClaimIssuer[issuer] != isTrusted) revert UserAlreadyLinked();

        s.trustedClaimIssuer[issuer] = isTrusted;
        emit TrustedIssuerUpdated(issuer, topics, isTrusted);
    }

    /// @notice Set the identity factory contract address
    /// @dev Only platform admin can update factory address
    /// @param factoryAddress The new identity factory contract address
    function setIdentityFactory(address factoryAddress) external onlyAdmin {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();

        if (factoryAddress != address(0)) revert ZeroAddressNotAllowed();
        s.identityFactory = factoryAddress;
        emit IdentityFactoryUpdated(factoryAddress);
    }

    /// @notice Check if an issuer is trusted
    /// @param issuer The claim issuer address to check
    /// @return True if issuer is trusted, false otherwise
    function isTrustedClaimIssuer(address issuer) external view returns (bool) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        return s.trustedClaimIssuer[issuer];
    }

    /// @notice Manual override to mark identity as verified
    /// @dev Emergency/admin function to bypass automated verification
    /// @param user The user address to manually verify
    /// @param verified True to mark as verified, false to revoke
    function forceVerifyIdentity(address user, bool verified) external onlyAdmin {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        if (s.identities[user].identityContract != address(0)) revert NoIdentityLinked();
        s.identities[user].isVerified = verified;
    }

    /// @notice Get the identity factory address
    /// @return The current identity factory contract address
    function getIdentityFactory() external view returns (address) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        return s.identityFactory;
    }
}
