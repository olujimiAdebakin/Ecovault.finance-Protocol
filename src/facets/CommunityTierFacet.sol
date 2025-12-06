// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {LibAppStorage} from "../libraries/LibAppStorage.sol";
import {LibDiamondModifiers} from "../libraries/LibDiamondModifiers.sol";
import {OwnershipFacet} from "./OwnershipFacet.sol";

/**
 * @title CommunityTierFacet
 * @notice Manages community tier system for donors
 * @dev Implements donation-based tiered access system with public/private communities
 */
contract CommunityTierFacet is OwnershipFacet {
    using LibAppStorage for LibAppStorage.AppStorage;
    using LibDiamondModifiers for *;
    
    // ============ ERRORS ============
    error CommunityTier_InvalidTierId();
    error CommunityTier_TierAlreadyExists();
    error CommunityTier_InvalidMinDonation();
    error CommunityTier_TierNotActive();
    error CommunityTier_UnauthorizedAccess();
    error CommunityTier_DonorNotInTier();
    error CommunityTier_InvalidTierName();
    error CommunityTier_CannotRemoveDonors();
    error CommunityTier_TierInUse();
    
    // ============ EVENTS ============
    event TierCreated(
        uint32 indexed tierId,
        string name,
        uint256 minDonation,
        bool isPrivate,
        string[] accessBenefits
    );
    
    event TierUpdated(
        uint32 indexed tierId,
        string name,
        uint256 minDonation,
        bool isPrivate,
        string[] accessBenefits,
        bool isActive
    );
    
    event DonorTierUpdated(
        address indexed donor,
        uint32 indexed oldTierId,
        uint32 indexed newTierId,
        uint256 totalDonations,
        uint64 updatedAt
    );
    
    event PrivateAccessGranted(
        uint32 indexed tierId,
        address indexed donor,
        address indexed grantedBy,
        uint64 grantedAt
    );
    
    event PrivateAccessRevoked(
        uint32 indexed tierId,
        address indexed donor,
        address indexed revokedBy,
        uint64 revokedAt
    );
    
    // ============ ADMIN FUNCTIONS (FR1.3) ============
    
    /**
     * @notice Creates a new community tier (only admin)
     * @dev Implements FR1.1, FR1.1.1, FR1.1.2
     * @param name Tier name (e.g., "Gold", "Platinum")
     * @param minDonation Minimum donation required to qualify (FR1.1.1)
     * @param isPrivate Whether tier is private community (FR1.1.2)
     * @param accessBenefits Array of benefits/access descriptions
     * @return tierId The newly created tier ID
     */
    function createCommunityTier(
        string calldata name,
        uint256 minDonation,
        bool isPrivate,
        string[] calldata accessBenefits
    ) external onlyOwner returns (uint32 tierId) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        // Validate inputs
        bytes memory nameBytes = bytes(name);
        if (nameBytes.length == 0) revert CommunityTier_InvalidTierName();
        if (minDonation == 0) revert CommunityTier_InvalidMinDonation();
        
        // Generate new tier ID
        tierId = s.nextTierId++;
        
        // Check if tier name already exists (optional)
        for (uint32 i = 1; i < tierId; i++) {
            if (keccak256(bytes(s.communityTiers[i].name)) == keccak256(bytes(name))) {
                revert CommunityTier_TierAlreadyExists();
            }
        }
        
        // Create tier
        s.communityTiers[tierId] = LibAppStorage.CommunityTier({
            id: tierId,
            name: name,
            minDonation: minDonation,
            isPrivate: isPrivate,
            accessBenefits: accessBenefits,
            isActive: true,
            createdAt: uint64(block.timestamp)
        });
        
        // Add to active tiers list
        s.activeTierIds.push(tierId);
        
        emit TierCreated(tierId, name, minDonation, isPrivate, accessBenefits);
        
        return tierId;
    }
    
    /**
     * @notice Updates an existing tier configuration (only admin)
     * @param tierId The tier ID to update
     * @param minDonation New minimum donation (0 to keep current)
     * @param isPrivate New privacy setting
     * @param accessBenefits New access benefits array
     * @param isActive Whether tier is active
     */
    function updateCommunityTier(
        uint32 tierId,
        uint256 minDonation,
        bool isPrivate,
        string[] calldata accessBenefits,
        bool isActive
    ) external onlyOwner {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        LibAppStorage.CommunityTier storage tier = s.communityTiers[tierId];
        if (tier.id != tierId) revert CommunityTier_InvalidTierId();
        
        // Store old values for event
        string memory oldName = tier.name;
        uint256 oldMinDonation = tier.minDonation;
        bool oldIsPrivate = tier.isPrivate;
        bool oldIsActive = tier.isActive;
        
        // Update tier
        if (minDonation > 0) {
            tier.minDonation = minDonation;
        }
        tier.isPrivate = isPrivate;
        tier.accessBenefits = accessBenefits;
        tier.isActive = isActive;
        
        // Update active tiers list
        if (isActive && !oldIsActive) {
            // Add to active list if not already present
            bool alreadyActive = false;
            for (uint i = 0; i < s.activeTierIds.length; i++) {
                if (s.activeTierIds[i] == tierId) {
                    alreadyActive = true;
                    break;
                }
            }
            if (!alreadyActive) {
                s.activeTierIds.push(tierId);
            }
        } else if (!isActive && oldIsActive) {
            // Remove from active list
            for (uint i = 0; i < s.activeTierIds.length; i++) {
                if (s.activeTierIds[i] == tierId) {
                    s.activeTierIds[i] = s.activeTierIds[s.activeTierIds.length - 1];
                    s.activeTierIds.pop();
                    break;
                }
            }
        }
        
        emit TierUpdated(tierId, oldName, minDonation > 0 ? minDonation : oldMinDonation, 
                        isPrivate, accessBenefits, isActive);
    }
    
    // ============ DONOR TIER MANAGEMENT ============
    
    /**
     * @notice Updates donor's tier based on total donations (called by Coordinator)
     * @dev Implements FR1.1.3, FR1.1.4
     * @param donor Donor address
     * @param totalDonations Donor's total donations across all campaigns
     */
    function updateDonorTier(address donor, uint256 totalDonations) external {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        // Only CampaignCoordinatorFacet can call this
        if (msg.sender != s.facetRegistry[keccak256("CampaignCoordinatorFacet")]) {
            revert CommunityTier_UnauthorizedAccess();
        }
        
        // Get current tier info
        LibAppStorage.DonorTierInfo storage donorInfo = s.donorTierInfo[donor];
        uint32 oldTierId = donorInfo.tierId;
        
        // Calculate new tier based on total donations
        uint32 newTierId = _calculateTier(totalDonations, s);
        
        // If tier changed, update donor
        if (oldTierId != newTierId) {
            // Update donor info
            donorInfo.tierId = newTierId;
            donorInfo.joinedAt = uint64(block.timestamp);
            donorInfo.joinedWithDonation = totalDonations;
            donorInfo.hasAccess = true;
            
            // Update tier member counts
            if (oldTierId > 0) {
                s.tierMemberCount[oldTierId]--;
            }
            s.tierMemberCount[newTierId]++;
            
            // Handle private community access
            _updatePrivateCommunityAccess(donor, oldTierId, newTierId, s);
            
            // Emit event (FR1.1.4)
            emit DonorTierUpdated(donor, oldTierId, newTierId, totalDonations, uint64(block.timestamp));
        }
    }
    
    /**
     * @notice Manually grants private community access (admin only)
     * @param donor Donor address
     * @param tierId Private tier ID
     */
    function grantPrivateAccess(address donor, uint32 tierId) 
        external 
        onlyOwner 
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        LibAppStorage.CommunityTier storage tier = s.communityTiers[tierId];
        if (tier.id != tierId) revert CommunityTier_InvalidTierId();
        if (!tier.isPrivate) revert CommunityTier_UnauthorizedAccess();
        
        // Grant access
        s.isPrivateMember[tierId][donor] = true;
        s.privateCommunityMembers[tierId].push(donor);
        
        // Update donor's tier if needed
        if (s.donorTierInfo[donor].tierId != tierId) {
            s.donorTierInfo[donor].tierId = tierId;
            s.donorTierInfo[donor].hasAccess = true;
        }
        
        emit PrivateAccessGranted(tierId, donor, msg.sender, uint64(block.timestamp));
    }
    
    /**
     * @notice Revokes private community access (admin only)
     * @param donor Donor address
     * @param tierId Private tier ID
     */
    function revokePrivateAccess(address donor, uint32 tierId) 
        external 
        onlyOwner 
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        if (!s.isPrivateMember[tierId][donor]) revert CommunityTier_DonorNotInTier();
        
        // Revoke access
        s.isPrivateMember[tierId][donor] = false;
        
        // Remove from members list
        address[] storage members = s.privateCommunityMembers[tierId];
        for (uint i = 0; i < members.length; i++) {
            if (members[i] == donor) {
                members[i] = members[members.length - 1];
                members.pop();
                break;
            }
        }
        
        emit PrivateAccessRevoked(tierId, donor, msg.sender, uint64(block.timestamp));
    }
    
    // ============ VIEW FUNCTIONS (FR1.2) ============
    
    /**
     * @notice Gets tier level for a given donor (FR1.2.1)
     * @param donor The donor address
     * @return tierId Current tier ID (0 if no tier)
     * @return tierName Tier name
     * @return hasAccess Whether donor has access to tier
     */
    function getDonorTier(address donor) 
        external 
        view 
        returns (uint32 tierId, string memory tierName, bool hasAccess) 
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        LibAppStorage.DonorTierInfo storage donorInfo = s.donorTierInfo[donor];
        tierId = donorInfo.tierId;
        
        if (tierId > 0) {
            LibAppStorage.CommunityTier storage tier = s.communityTiers[tierId];
            tierName = tier.name;
            hasAccess = donorInfo.hasAccess;
        }
        
        return (tierId, tierName, hasAccess);
    }
    
    /**
     * @notice Gets all donors in a specific tier (FR1.2.2)
     * @param tierId The tier ID
     * @return publicMembers All donors in this tier (if public)
     * @return privateMembers Private community members (if private tier)
     */
    function getTierMembers(uint32 tierId) 
        external 
        view 
        returns (address[] memory publicMembers, address[] memory privateMembers) 
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        LibAppStorage.CommunityTier storage tier = s.communityTiers[tierId];
        if (tier.id != tierId) revert CommunityTier_InvalidTierId();
        
        if (tier.isPrivate) {
            // For private tiers, return both lists
            privateMembers = s.privateCommunityMembers[tierId];
            
            // Public members would be empty for private tiers
            publicMembers = new address[](0);
        } else {
            // For public tiers, need to filter donors by tier
            // This would require iteration - consider off-chain indexing
            // For now, return empty and implement with off-chain indexer
            publicMembers = new address[](0);
            privateMembers = new address[](0);
        }
        
        return (publicMembers, privateMembers);
    }
    
    /**
     * @notice Gets tier configuration (FR1.2.3)
     * @param tierId The tier ID
     * @return tier The complete tier configuration
     */
    function getTierConfiguration(uint32 tierId) 
        external 
        view 
        returns (LibAppStorage.CommunityTier memory tier) 
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        tier = s.communityTiers[tierId];
        if (tier.id != tierId) revert CommunityTier_InvalidTierId();
        
        return tier;
    }
    
    /**
     * @notice Gets all active tiers
     * @return tiers Array of active tier configurations
     */
    function getAllActiveTiers() 
        external 
        view 
        returns (LibAppStorage.CommunityTier[] memory tiers) 
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        tiers = new LibAppStorage.CommunityTier[](s.activeTierIds.length);
        for (uint i = 0; i < s.activeTierIds.length; i++) {
            tiers[i] = s.communityTiers[s.activeTierIds[i]];
        }
        
        return tiers;
    }
    
    /**
     * @notice Checks if donor has access to a specific tier
     * @param donor Donor address
     * @param tierId Tier ID to check
     * @return hasAccess Whether donor has access to this tier
     */
    function hasTierAccess(address donor, uint32 tierId) 
        external 
        view 
        returns (bool hasAccess) 
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        LibAppStorage.CommunityTier storage tier = s.communityTiers[tierId];
        if (tier.id != tierId) return false;
        
        LibAppStorage.DonorTierInfo storage donorInfo = s.donorTierInfo[donor];
        
        if (tier.isPrivate) {
            // Private tier: check explicit membership
            hasAccess = s.isPrivateMember[tierId][donor];
        } else {
            // Public tier: check if donor meets requirements
            hasAccess = (donorInfo.tierId >= tierId) && donorInfo.hasAccess;
        }
        
        return hasAccess;
    }
    
    // ============ INTERNAL FUNCTIONS ============
    
    /**
     * @dev Calculates appropriate tier based on total donations
     */
    function _calculateTier(uint256 totalDonations, LibAppStorage.AppStorage storage s) 
        internal 
        view 
        returns (uint32) 
    {
        uint32 highestTier = 0;
        
        // Find highest tier where donor meets minimum donation
        for (uint i = 0; i < s.activeTierIds.length; i++) {
            uint32 tierId = s.activeTierIds[i];
            LibAppStorage.CommunityTier storage tier = s.communityTiers[tierId];
            
            if (tier.isActive && totalDonations >= tier.minDonation && tierId > highestTier) {
                highestTier = tierId;
            }
        }
        
        return highestTier;
    }
    
    /**
     * @dev Updates private community access when tier changes
     */
    function _updatePrivateCommunityAccess(
        address donor,
        uint32 oldTierId,
        uint32 newTierId,
        LibAppStorage.AppStorage storage s
    ) internal {
        // Remove from old private tier if applicable
        if (oldTierId > 0) {
            LibAppStorage.CommunityTier storage oldTier = s.communityTiers[oldTierId];
            if (oldTier.isPrivate && s.isPrivateMember[oldTierId][donor]) {
                s.isPrivateMember[oldTierId][donor] = false;
                
                // Remove from old tier members list
                address[] storage oldMembers = s.privateCommunityMembers[oldTierId];
                for (uint i = 0; i < oldMembers.length; i++) {
                    if (oldMembers[i] == donor) {
                        oldMembers[i] = oldMembers[oldMembers.length - 1];
                        oldMembers.pop();
                        break;
                    }
                }
            }
        }
        
        // Add to new private tier if applicable
        if (newTierId > 0) {
            LibAppStorage.CommunityTier storage newTier = s.communityTiers[newTierId];
            if (newTier.isPrivate && !s.isPrivateMember[newTierId][donor]) {
                s.isPrivateMember[newTierId][donor] = true;
                s.privateCommunityMembers[newTierId].push(donor);
            }
        }
    }
}