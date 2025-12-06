// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IIdentity} from "lib/solidity/contracts/interface/IIdentity.sol";

/**
 * @title IIdentityFacet
 * @notice Interface for the IdentityFacet Diamond Facet.
 * This defines the external view and state-changing functions for managing user identities and claim verification.
 */
interface IIdentityFacet {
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

    //     /// @notice ONCHAINID claim topic for individual KYC verification
    //     uint256 constant CLAIM_TOPIC_KYC = 1;

    //     /// @notice ONCHAINID claim topic for business KYB verification
    //     uint256 constant CLAIM_TOPIC_KYB = 2;

    //     /// @notice ONCHAINID claim topic for accredited investor status
    //     uint256 constant CLAIM_TOPIC_ACCREDITED = 3;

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

    // 
        function registerDonation (
        address donor,
        uint256 amount,
        uint256 campaignId
    ) external;

    // ============ User Registration Functions ============

    /// @notice Register a user with a new ONCHAINID identity contract
    /// @return identityContract The address of the newly deployed identity contract
    function registerUser() external returns (address identityContract);

    /// @notice Link an existing ONCHAINID identity contract to a user
    /// @param user The wallet address of the user owning the identity contract
    /// @param identityContract The ONCHAINID identity contract address to link
    function linkIdentity(address user, address identityContract) external;

    // ============ Claim Verification Functions ============

    /// @notice Verify multiple identity claims for a user
    /// @param user The user address to verify claims for
    /// @param requiredTopics Array of claim topics to verify (KYC=1, KYB=2, etc)
    /// @return verified Array of booleans indicating claim validity
    /// @return expiries Array of claim expiry timestamps (0 for non-expiring)
    /// @return issuers Array of claim issuer addresses for each verified claim
    function verifyIdentityClaims(address user, uint256[] calldata requiredTopics)
        external
        view
        returns (bool[] memory verified, uint64[] memory expiries, address[] memory issuers);

    /// @notice Check if a user has valid KYB (Know Your Business) verification
    /// @param user The user address to check
    /// @return hasKYB True if user has valid KYB claim
    /// @return expiry When the KYB claim expires (0 for non-expiring)
    /// @return issuer The address of the KYB claim issuer
    function isKYBVerified(address user) external view returns (bool hasKYB, uint64 expiry, address issuer);

    /// @notice Check if a user has valid KYC (Know Your Customer) verification
    /// @param user The user address to check
    /// @return hasKYC True if user has valid KYC claim
    /// @return expiry When the KYC claim expires (0 for non-expiring)
    /// @return issuer The address of the KYC claim issuer
    function isKYCVerified(address user) external view returns (bool hasKYC, uint64 expiry, address issuer);

    /// @notice Get comprehensive identity status for a user
    function getIdentityStatus(address user)
        external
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
        );

    /// @notice Check if a user can create campaigns (requires KYB verification)
    /// @param user The user address to check
    /// @return True if user has valid KYB verification, false otherwise
    function canCreateCampaign(address user) external view returns (bool);

    /// @notice Check if a user can donate (with amount-based KYC requirements)
    /// @param user The user address to check
    /// @param amount The donation amount (for threshold checking)
    /// @return True if user can donate the specified amount, false otherwise
    function canDonate(address user, uint256 amount) external view returns (bool);

    // ============ Admin Configuration Functions ============

    /// @notice Add or remove a trusted claim issuer
    /// @param issuer The claim issuer address to configure
    /// @param topics Array of claim topics the issuer is authorized for
    /// @param isTrusted True to add as trusted, false to remove
    function configureTrustedIssuer(address issuer, uint256[] calldata topics, bool isTrusted) external;

    /// @notice Set the identity factory contract address
    /// @param factoryAddress The new identity factory contract address
    function setIdentityFactory(address factoryAddress) external;

    /// @notice Check if an issuer is trusted
    /// @param issuer The claim issuer address to check
    /// @return True if issuer is trusted, false otherwise
    function isTrustedClaimIssuer(address issuer) external view returns (bool);

    /// @notice Manual override to mark identity as verified
    /// @param user The user address to manually verify
    /// @param verified True to mark as verified, false to revoke
    function forceVerifyIdentity(address user, bool verified) external;

    /// @notice Get the identity factory address
    /// @return The current identity factory contract address
    function getIdentityFactory() external view returns (address);
}
