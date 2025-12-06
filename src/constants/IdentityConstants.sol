// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title IdentityConstants
/// @notice Library for identity-related claim topic constants
library IdentityConstants {
    /// @notice Claim topic for KYC (Know Your Customer)
    uint256 internal constant CLAIM_TOPIC_KYC = 1;

    /// @notice Claim topic for KYB (Know Your Business)
    uint256 internal constant CLAIM_TOPIC_KYB = 2;

    /// @notice Claim topic for Accredited Investor status
    uint256 internal constant CLAIM_TOPIC_ACCREDITED = 3;
}
