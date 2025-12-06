// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {EcoFundMeIdentity} from "./EcoFundMeIdentity.sol";
import {IIdentity} from "lib/solidity/contracts/interface/IIdentity.sol";

interface IIdentityWithERC165 is IIdentity {
    function supportsInterface(bytes4 interfaceId) external view returns (bool);
}

/**
 * @title EcoFundMeIdentityFactory
 * @notice Production-grade factory contract to deploy ONCHAINID identity contracts for users.
 *
 * @dev
 * This contract uses the minimal proxy (ERC-1167) pattern combined with CREATE2 to deploy lightweight,
 * gas-efficient identity contracts with deterministic addresses. It leverages an upgradable
 * implementation contract (`identityImplementation`) which contains the core logic of the identity.
 *
 * The factory:
 * - Ensures each user can only have one identity contract.
 * - Supports specifying a platform admin (the EcoFundMe Diamond proxy) and a recovery address.
 * - Emits events on identity creation, implementation upgrades, and admin transfers.
 * - Verifies that deployed proxies support the `IIdentity` interface for compatibility.
 * - Provides deterministic address computation for identities based on user and parameters.
 *
 * Imports:
 * - `EcoFundMeIdentity.sol`: the base identity implementation contract to be cloned.
 * - `IIdentity.sol`: interface defining the identity contract standard, used for interface checks.
 *
 * This factory is a core building block for the EcoFundMe platform’s decentralized identity management,
 * enabling seamless user onboarding with secure, upgradeable, and recoverable identity contracts.
 */
contract EcoFundMeIdentityFactory {
    // ============ Errors ============
    error ZeroAddress();
    error UserAlreadyHasIdentity();
    error ProxyCreationFailed();
    error InitializationFailed();
    error InvalidIdentityContract();
    error NotAdmin();
    error SameImplementation();
    error SameAdmin();

    // ============ Events ============

    event IdentityCreated(
        address indexed user,
        address indexed identityContract,
        address indexed platformAdmin,
        address recoveryAddress,
        uint256 factoryVersion
    );

    event ImplementationUpdated(
        address indexed oldImplementation, address indexed newImplementation, uint256 newVersion
    );

    event AdminTransferred(address indexed oldAdmin, address indexed newAdmin);

    // ============ State Variables ============

    uint256 public factoryVersion;
    address public identityImplementation;
    address public admin;
    address public defaultRecoveryAddress;

    mapping(address => address) public userIdentities;
    mapping(address => address) public identityOwners;

    // ============ Constructor ============

    constructor(address _identityImplementation, address _admin, address _defaultRecoveryAddress) {
        if (_identityImplementation == address(0)) revert ZeroAddress();
        if (_admin == address(0)) revert ZeroAddress();

        identityImplementation = _identityImplementation;
        admin = _admin;
        defaultRecoveryAddress = _defaultRecoveryAddress;
        factoryVersion = 1;
    }

    // ============ Modifiers ============

    modifier onlyAdmin() {
        if (msg.sender != admin) revert NotAdmin();
        _;
    }

    // ============ Core Functions ============

    /// @notice Create a new ONCHAINID identity for a user
    /// @dev Uses ERC-1167 minimal proxy pattern with create2
    /// @param user The user's wallet address
    /// @param platformAdmin The EcoFundMe Diamond proxy address
    /// @param recoveryAddress Optional recovery address (uses default if zero)
    /// @return identityContract Address of the deployed identity
    function createIdentityForUser(address user, address platformAdmin, address recoveryAddress)
        external
        returns (address identityContract)
    {
        if (user == address(0)) revert ZeroAddress();
        if (platformAdmin == address(0)) revert ZeroAddress();
        if (userIdentities[user] != address(0)) revert UserAlreadyHasIdentity();

        // Use default recovery if none provided
        address recovery = recoveryAddress == address(0) ? defaultRecoveryAddress : recoveryAddress;

        // Deploy minimal proxy using create2 for deterministic address
        bytes memory initializationData =
            abi.encodeWithSignature("initialize(address,address,address)", user, platformAdmin, recovery);

        bytes32 salt = keccak256(abi.encodePacked(user, platformAdmin, recovery, factoryVersion, block.chainid));

        identityContract = deployProxy(identityImplementation, initializationData, salt);

        // Verify the deployed contract
        if (!IIdentityWithERC165(identityContract).supportsInterface(type(IIdentity).interfaceId)) {
            revert InvalidIdentityContract();
        }

        // Store mappings
        userIdentities[user] = identityContract;
        identityOwners[identityContract] = user;

        emit IdentityCreated(user, identityContract, platformAdmin, recovery, factoryVersion);

        return identityContract;
    }

    /// @notice Check if a user has an identity contract
    /// @param user The user address to check
    /// @return True if user has a deployed identity
    function hasIdentity(address user) external view returns (bool) {
        return userIdentities[user] != address(0);
    }

    /// @notice Get the identity contract for a user
    /// @param user The user address
    /// @return The identity contract address
    function getIdentity(address user) external view returns (address) {
        return userIdentities[user];
    }

    /// @notice Get the user for an identity contract
    /// @param identityContract The identity contract address
    /// @return The user address
    function getUser(address identityContract) external view returns (address) {
        return identityOwners[identityContract];
    }

    /// @notice Update the identity implementation contract
    /// @dev Only admin can update. New identities will use new implementation.
    /// @param newImplementation Address of the new identity implementation
    function updateImplementation(address newImplementation) external onlyAdmin {
        if (newImplementation == address(0)) revert ZeroAddress();
        if (newImplementation == identityImplementation) revert SameImplementation();

        address oldImplementation = identityImplementation;
        identityImplementation = newImplementation;
        factoryVersion++;

        emit ImplementationUpdated(oldImplementation, newImplementation, factoryVersion);
    }

    /// @notice Update the default recovery address
    /// @param newDefaultRecovery New default recovery address
    function updateDefaultRecovery(address newDefaultRecovery) external onlyAdmin {
        defaultRecoveryAddress = newDefaultRecovery;
    }

    /// @notice Transfer admin rights to a new address
    /// @param newAdmin Address of the new admin
    function transferAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) revert ZeroAddress();
        if (newAdmin == admin) revert SameAdmin();

        address oldAdmin = admin;
        admin = newAdmin;

        emit AdminTransferred(oldAdmin, newAdmin);
    }

    // ============ Internal Functions ============

    /// @dev Deploy a minimal proxy using create2
    /// @param implementation The implementation contract address
    /// @param initializationData Data to initialize the proxy
    /// @param salt The salt for create2
    /// @return proxyAddress The deployed proxy address
    function deployProxy(address implementation, bytes memory initializationData, bytes32 salt)
        internal
        returns (address proxyAddress)
    {
        // ERC-1167 minimal proxy bytecode
        bytes20 targetBytes = bytes20(implementation);
        bytes memory creationCode = abi.encodePacked(
            hex"3d602d80600a3d3981f3363d3d373d3d3d363d73", targetBytes, hex"5af43d82803e903d91602b57fd5bf3"
        );

        assembly {
            proxyAddress := create2(0, add(creationCode, 0x20), mload(creationCode), salt)
        }
        if (proxyAddress == address(0)) revert ProxyCreationFailed();

        // Initialize the proxy
        if (initializationData.length > 0) {
            (bool success,) = proxyAddress.call(initializationData);
            if (!success) revert InitializationFailed();
        }
    }

    /// @notice Compute the deterministic address for a user's identity contract
    /// @dev Useful for pre-computing identity addresses
    /// @param user The user address
    /// @param platformAdmin The platform admin address
    /// @param recoveryAddress The recovery address
    /// @return The deterministic identity contract address
    function computeIdentityAddress(address user, address platformAdmin, address recoveryAddress)
        external
        view
        returns (address)
    {
        bytes32 salt = keccak256(
            abi.encodePacked(
                user,
                platformAdmin,
                recoveryAddress == address(0) ? defaultRecoveryAddress : recoveryAddress,
                factoryVersion,
                block.chainid
            )
        );

        // Compute create2 address
        bytes32 hash = keccak256(
            abi.encodePacked(
                bytes1(0xff),
                address(this),
                salt,
                keccak256(
                    abi.encodePacked(
                        hex"3d602d80600a3d3981f3363d3d373d3d3d363d73",
                        bytes20(identityImplementation),
                        hex"5af43d82803e903d91602b57fd5bf3"
                    )
                )
            )
        );

        return address(uint160(uint256(hash)));
    }
}
