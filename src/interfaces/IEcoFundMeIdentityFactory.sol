// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IIdentity} from "lib/solidity/contracts/interface/IIdentity.sol";

/// @title EcoFundMeIdentityFactory Interface
/// @notice Interface for the EcoFundMe identity factory contract
interface IEcoFundMeIdentityFactory {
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

    // ============ State Variable Getters ============

    /// @notice Get the current factory version
    /// @return The current factory version number
    function factoryVersion() external view returns (uint256);

    /// @notice Get the current identity implementation address
    /// @return The address of the identity implementation contract
    function identityImplementation() external view returns (address);

    /// @notice Get the current admin address
    /// @return The address of the factory admin
    function admin() external view returns (address);

    /// @notice Get the default recovery address
    /// @return The address used as default recovery when none is provided
    function defaultRecoveryAddress() external view returns (address);

    /// @notice Get the identity contract for a user
    /// @param user The user's address
    /// @return The address of the user's identity contract
    function userIdentities(address user) external view returns (address);

    /// @notice Get the owner/user of an identity contract
    /// @param identityContract The identity contract address
    /// @return The address of the user who owns this identity
    function identityOwners(address identityContract) external view returns (address);

    // ============ Core Functions ============

    /// @notice Create a new ONCHAINID identity for a user
    /// @dev Uses ERC-1167 minimal proxy pattern with create2
    /// @param user The user's wallet address
    /// @param platformAdmin The EcoFundMe Diamond proxy address
    /// @param recoveryAddress Optional recovery address (uses default if zero)
    /// @return identityContract Address of the deployed identity
    function createIdentityForUser(address user, address platformAdmin, address recoveryAddress)
        external
        returns (address identityContract);

    /// @notice Check if a user has an identity contract
    /// @param user The user address to check
    /// @return True if user has a deployed identity
    function hasIdentity(address user) external view returns (bool);

    /// @notice Get the identity contract for a user
    /// @param user The user address
    /// @return The identity contract address
    function getIdentity(address user) external view returns (address);

    /// @notice Get the user for an identity contract
    /// @param identityContract The identity contract address
    /// @return The user address
    function getUser(address identityContract) external view returns (address);

    /// @notice Update the identity implementation contract
    /// @dev Only admin can update. New identities will use new implementation.
    /// @param newImplementation Address of the new identity implementation
    function updateImplementation(address newImplementation) external;

    /// @notice Update the default recovery address
    /// @param newDefaultRecovery New default recovery address
    function updateDefaultRecovery(address newDefaultRecovery) external;

    /// @notice Transfer admin rights to a new address
    /// @param newAdmin Address of the new admin
    function transferAdmin(address newAdmin) external;

    /// @notice Compute the deterministic address for a user's identity contract
    /// @dev Useful for pre-computing identity addresses
    /// @param user The user address
    /// @param platformAdmin The platform admin address
    /// @param recoveryAddress The recovery address
    /// @return The deterministic identity contract address
    function computeIdentityAddress(address user, address platformAdmin, address recoveryAddress)
        external
        view
        returns (address);
}

/// @title Extended interface for identity contracts with ERC-165 support
interface IIdentityWithERC165 is IIdentity {
    /// @notice Query if a contract implements an interface
    /// @dev Implements ERC-165
    /// @param interfaceId The interface identifier, as specified in ERC-165
    /// @return True if the contract implements the specified interface
    function supportsInterface(bytes4 interfaceId) external view returns (bool);
}
