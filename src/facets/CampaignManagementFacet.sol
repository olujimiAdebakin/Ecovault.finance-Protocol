// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {LibAppStorage} from "../libraries/LibAppStorage.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IIdentityFacet} from "../interfaces/IIdentityFacet.sol";
import {ICampaignInstance} from "../interfaces/ICampaignInstance.sol";
import { IOracleTypes } from "../interfaces/IOracleTypes.sol";

/// @title CampaignManagementFacet
/// @notice Coordinates cross-campaign operations, DAO voting, and platform-wide services
/// @dev In hybrid architecture, CampaignInstances own their data, Diamond coordinates
contract CampaignManagementFacet {
    using LibAppStorage for LibAppStorage.AppStorage;
    using SafeERC20 for IERC20;

    // ============ ERRORS ============
    error Coordinator_NotKYBVerified();
    error Coordinator_NoIdentityContract();
    error Coordinator_KYBExpired();
    error Coordinator_NotCampaignCreator();
    error Coordinator_NotGovernance();
    error Coordinator_CampaignNotFound();
    error Coordinator_CampaignNotActive();
    error Coordinator_InvalidCampaignAddress();
    error Coordinator_UnauthorizedCaller();
    error Coordinator_ZeroAddress();
    error Coordinator_InvalidParameters();
    error Coordinator_OracleNotRegistered();
    error Coordinator_VotingNotComplete();
    error Coordinator_AlreadyVoted();
    error Coordinator_InvalidProof();

    // ============ EVENTS ============
    event CampaignRegistered(uint256 indexed campaignId, address indexed campaignAddress, address indexed creator);
    event CampaignDeregistered(uint256 indexed campaignId, address indexed campaignAddress);
    event DAOVoteRegistered(
        uint256 indexed campaignId,
        uint32 indexed milestoneId,
        address indexed voter,
        uint256 votingPower,
        bool approved
    );
    event DAOVoteAggregated(
        uint256 indexed campaignId,
        uint32 indexed milestoneId,
        uint256 totalApproval,
        uint256 totalVotes,
        bool approved
    );
    event OracleVerificationRequested(
        uint256 indexed campaignId,
        uint32 indexed milestoneId,
        address indexed oracle,
        bytes32 requestId
    );
    event OracleVerificationResult(
        uint256 indexed campaignId,
        uint32 indexed milestoneId,
        address indexed oracle,
        bool verified,
        bytes32 proofHash
    );
    event DonorRegistered(address indexed donor, address indexed identity, uint256 totalDonations);
    event VotingPowerUpdated(address indexed donor, uint256 oldPower, uint256 newPower);
    event CommunityTierUpdated(address indexed donor, uint32 oldTier, uint32 newTier);

    // ============ MODIFIERS ============

    /// @notice Ensures caller has a valid ONCHAINID identity with active KYB
    modifier onlyVerifiedIdentity() {
        IIdentityFacet identityFacet = IIdentityFacet(address(this));
        
        // Check if user has an identity contract
        (
            address identityContract,
            bool hasKYB,
            uint64 kybExpiry,
            address kybIssuer,
            bool hasKYC,
            uint64 kycExpiry,
            address kycIssuer,
            bool isVerified,
            uint64 linkedAt
        ) = identityFacet.getIdentityStatus(msg.sender);
        if (identityContract == address(0)) {
            revert Coordinator_NoIdentityContract();
        }
        
        // Check KYB verification status with expiry
        (bool isKYBVerified, uint256 verifiedAt, ) = identityFacet.isKYBVerified(msg.sender);
        
        if (!isKYBVerified) {
            revert Coordinator_NotKYBVerified();
        }
        
        // Check verification expiry (1 year validity)
        if (block.timestamp > verifiedAt + 365 days) {
            revert Coordinator_KYBExpired();
        }
        
        _;
    }

    /// @notice Ensures caller is the Diamond governance address
    modifier onlyGovernance() {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        if (msg.sender != s.governanceAddress) {
            revert Coordinator_NotGovernance();
        }
        _;
    }

    /// @notice Ensures campaign exists and is active
    modifier validCampaign(uint256 campaignId) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        if (!LibAppStorage.campaignExists(s, campaignId)) {
            revert Coordinator_CampaignNotFound();
        }
        
        if (s.campaigns[campaignId].status != LibAppStorage.CampaignState.Active) {
            revert Coordinator_CampaignNotActive();
        }
        
        _;
    }

    // ============ COORDINATION FUNCTIONS ============

    /// @notice Registers a new campaign with the coordination layer
    /// @dev Called by Factory after deploying CampaignInstance
    /// @param campaignId The ID of the campaign
    /// @param campaignAddress The address of the CampaignInstance
    /// @param creator The creator's address
    /// @param title Campaign title
    /// @param goalAmount Funding goal
    /// @param token ERC20 token address (address(0) for native)
    /// @param duration Campaign duration in seconds
    function registerCampaign(
        uint256 campaignId,
        address campaignAddress,
        address creator,
        string calldata title,
        uint256 goalAmount,
        address token,
        uint64 duration
    ) external {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        // Only Factory can register campaigns
        if (msg.sender != s.facetRegistry[keccak256("CampaignFactoryFacet")]) {
            revert Coordinator_UnauthorizedCaller();
        }
        
        // Validate inputs
        if (campaignAddress == address(0) || creator == address(0)) {
            revert Coordinator_ZeroAddress();
        }
        
        if (goalAmount == 0 || duration == 0) {
            revert Coordinator_InvalidParameters();
        }
        
        // Store minimal registry data in Diamond
        s.campaignIdToAddress[campaignId] = campaignAddress;
        s.campaignAddressToId[campaignAddress] = campaignId;
        
        LibAppStorage.CampaignData storage campaign = s.campaigns[campaignId];
        campaign.creator = creator;
        campaign.campaignAddress = campaignAddress;
        campaign.title = title;
        campaign.goalAmount = goalAmount;
        campaign.erc20Token = token;
        campaign.duration = duration;
        campaign.deadline = uint64(block.timestamp + duration);
        campaign.status = LibAppStorage.CampaignState.Active;
        campaign.createdAt = uint64(block.timestamp);
        
        // Add to deployed campaigns list
        s.deployedCampaigns.push(campaignAddress);
        
        emit CampaignRegistered(campaignId, campaignAddress, creator);
    }

    /// @notice Registers a donation for cross-campaign voting power calculation
    /// @dev Called by CampaignInstance when donation occurs
    /// @param donor The donor's address
    /// @param amount The donation amount
    /// @param campaignId The campaign ID
    function registerDonation(
        address donor,
        uint256 amount,
        uint256 campaignId
    ) external validCampaign(campaignId) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        // Only the actual CampaignInstance can call this
        if (msg.sender != s.campaignIdToAddress[campaignId]) {
            revert Coordinator_InvalidCampaignAddress();
        }
        
        // Update donor's total donations across all campaigns
        s.totalDonations[donor] += amount;
        
        // Update voting power  proportional to donation
        uint256 oldVotingPower = s.votingPower[donor];
        s.votingPower[donor] += amount;
        
        // Check if donor qualifies for DAO membership 
        if (amount > 0 && !s.daoMembers[donor].isActive) {
            s.daoMembers[donor] = LibAppStorage.DAOMember({
                memberAddress: donor,
                donationAmount: amount,
                votingPower: amount,
                isActive: true,
                joinedAt: uint64(block.timestamp)
            });
            s.daoMemberCount++;
        } else if (s.daoMembers[donor].isActive) {
            s.daoMembers[donor].donationAmount += amount;
            s.daoMembers[donor].votingPower += amount;
        }
        
        // Update community tier 
        _updateDonorTier(donor, s.totalDonations[donor]);
        
        emit DonorRegistered(donor, s.userToIdentity[donor], s.totalDonations[donor]);
        emit VotingPowerUpdated(donor, oldVotingPower, s.votingPower[donor]);
    }

    /// @notice Submits a vote for a milestone (on-chain voting for MVP)
    /// @dev Will be replaced with ZK rollup aggregation 
    /// @param campaignId The campaign ID
    /// @param milestoneId The milestone ID
    /// @param approve Whether to approve (true) or reject (false) the milestone
    function submitVote(
        uint256 campaignId,
        uint32 milestoneId,
        bool approve
    ) external onlyVerifiedIdentity validCampaign(campaignId) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        // Check if voter is DAO member
        if (!s.daoMembers[msg.sender].isActive) {
            revert Coordinator_NotKYBVerified();
        }
        
        // Check if already voted
        bytes32 voteId = keccak256(abi.encodePacked(campaignId, milestoneId, msg.sender));
        if (s.votes[voteId].voted) {
            revert Coordinator_AlreadyVoted();
        }
        
        // Get voting power  proportional to donation
        uint256 power = s.votingPower[msg.sender];
        
        // Record vote
        s.votes[voteId] = LibAppStorage.Vote({
            voter: msg.sender,
            campaignId: campaignId,
            milestoneId: milestoneId,
            approve: approve,
            power: power,
            timestamp: uint64(block.timestamp),
            voted: true
        });
        
        // Update vote totals
        if (approve) {
            s.votingResults[campaignId][milestoneId].approvalVotes += power;
        } else {
            s.votingResults[campaignId][milestoneId].rejectionVotes += power;
        }
        
        emit DAOVoteRegistered(campaignId, milestoneId, msg.sender, power, approve);
    }

    /// @notice Aggregates votes and submits result to CampaignInstance
    /// @dev Called by governance after voting period ends 
    /// @param campaignId The campaign ID
    /// @param milestoneId The milestone ID
    function aggregateVotes(uint256 campaignId, uint32 milestoneId) external onlyGovernance {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        LibAppStorage.VotingResult storage src = s.votingResults[campaignId][milestoneId];
        
        // Calculate totals
        src.totalVotes = src.approvalVotes + src.rejectionVotes;
        
        if (src.totalVotes == 0) {
            revert Coordinator_VotingNotComplete();
        }
        
        // Calculate percentage  simple majority
       src.approvalPercentage = uint16((src.approvalVotes * 10000) / src.totalVotes);
        
        // Determine if approved simple majority > 50%
        bool approved = src.approvalPercentage > 5000;
        
        
        // LibAppStorage.VotingResult storage src = result;
        ICampaignInstance.VotingResult memory vr = ICampaignInstance.VotingResult({
    approvalVotes: src.approvalVotes,
    rejectionVotes: src.rejectionVotes,
    totalVotes: src.totalVotes,
    approvalPercentage: src.approvalPercentage,
    verificationHash: src.verificationHash,
    batchId: src.batchId,
    offchainVoteId: src.offchainVoteId,
    submittedBy: src.submittedBy,
    submittedAt: src.submittedAt
});

// Submit result to CampaignInstance
        address campaignAddress = s.campaignIdToAddress[campaignId];

ICampaignInstance(campaignAddress).processVotingResult(
    milestoneId,
    approved,
    vr
);
        // ICampaignInstance(campaignAddress).processVotingResult(milestoneId, approved, result);
        
        emit DAOVoteAggregated(campaignId, milestoneId, src.approvalVotes, src.totalVotes, approved);
    }

    /// @notice Requests oracle verification for evidence
    /// @dev Called by CampaignInstance when evidence is submitted (US17, US18)
    /// @param campaignId The campaign ID
    /// @param milestoneId The milestone ID
    /// @param oracleType Type of oracle (location, AI, etc.)
    /// @param evidenceHash Hash of the evidence to verify
    function requestOracleVerification(
        uint256 campaignId,
        uint32 milestoneId,
        IOracleTypes.OracleType oracleType,
        bytes32 evidenceHash
    ) external validCampaign(campaignId) returns (bytes32 requestId) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        // Only CampaignInstance can request verification
        if (msg.sender != s.campaignIdToAddress[campaignId]) {
            revert Coordinator_InvalidCampaignAddress();
        }
        
        // Get oracle address
        bytes32 oracleKey = keccak256(abi.encodePacked(oracleType));
        address oracle = s.oracleProviders[oracleKey];
        
        if (oracle == address(0)) {
            revert Coordinator_OracleNotRegistered();
        }
        
        // Generate request ID
        requestId = keccak256(abi.encodePacked(
            campaignId,
            milestoneId,
            oracleType,
            evidenceHash,
            block.timestamp
        ));
        
        // Store request
        s.oracleRequests[requestId] = LibAppStorage.OracleRequest({
            campaignId: campaignId,
            milestoneId: milestoneId,
            oracleType: oracleType,
            evidenceHash: evidenceHash,
            requestedAt: uint64(block.timestamp),
            status: LibAppStorage.OracleRequestStatus.PENDING,
            verified: false
        });
        
        emit OracleVerificationRequested(campaignId, milestoneId, oracle, requestId);
        
        // i am simulating oracle call for now
        _simulateOracleResponse(requestId, oracleType);
    }

    /// @notice Receives oracle verification results
    /// @dev Called by oracle contracts (US17, US18)
    /// @param requestId The oracle request ID
    /// @param verified Whether verification succeeded
    /// @param proofHash Hash of the verification proof
    function receiveOracleResult(
        bytes32 requestId,
        bool verified,
        bytes32 proofHash
    ) external {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        
        LibAppStorage.OracleRequest storage request = s.oracleRequests[requestId];

        
        IOracleTypes.OracleType ot = request.oracleType;
        
        // Verify caller is registered oracle
        bytes32 oracleKey = keccak256(abi.encodePacked(request.oracleType));
        if (msg.sender != s.oracleProviders[oracleKey]) {
            revert Coordinator_UnauthorizedCaller();
        }
        
        // Update request status
        request.status = LibAppStorage.OracleRequestStatus.COMPLETED;
        request.verified = verified;
        
        // Forward to CampaignInstance
        address campaignAddress = s.campaignIdToAddress[request.campaignId];

        ICampaignInstance(campaignAddress).processOracleResult(
            request.milestoneId,
             ot,
            verified,
            proofHash
        );
        
        emit OracleVerificationResult(
            request.campaignId,
            request.milestoneId,
            msg.sender,
            verified,
            proofHash
        );
    }

    // ============ VIEW FUNCTIONS ============

    /// @notice Gets donor's total voting power across all campaigns
    /// @param donor The donor's address
    /// @return The total voting power
    function getVotingPower(address donor) external view returns (uint256) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        return s.votingPower[donor];
    }
    
    /// @notice Gets donor's total donations across all campaigns
    /// @param donor The donor's address
    /// @return The total donation amount
    function getTotalDonations(address donor) external view returns (uint256) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        return s.totalDonations[donor];
    }
    
    /// @notice Gets donor's community tier
    /// @param donor The donor's address
    /// @return The tier ID
    function getDonorTier(address donor) external view returns (uint32) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        return s.donorTiers[donor];
    }
    
    /// @notice Gets campaign address by ID
    /// @param campaignId The campaign ID
    /// @return The campaign address
    function getCampaignAddress(uint256 campaignId) external view returns (address) {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        return s.campaignIdToAddress[campaignId];
    }

    // ============ INTERNAL FUNCTIONS ============



    function _updateDonorTier(address donor, uint256 totalDonations) internal {
    LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
    
    // 1. Read old tier from Diamond storage
    uint32 oldTier = s.donorTiers[donor]; // From Diamond
    
    // 2. Calculate new tier based on TOTAL across all campaigns
    uint32 newTier = _calculateTier(totalDonations);
    
    // 3. Update in Diamond storage
    if (oldTier != newTier) {
        s.donorTiers[donor] = newTier; // Store in Diamond
        emit CommunityTierUpdated(donor, oldTier, newTier);
    }
}
    
    /// @dev Calculates community tier based on donation amount
    function _calculateTier(uint256 totalDonations) internal pure returns (uint32) {
        if (totalDonations >= 10000 ether) return 4; // Platinum
        if (totalDonations >= 1000 ether) return 3;  // Gold
        if (totalDonations >= 100 ether) return 2;   // Silver
        if (totalDonations >= 10 ether) return 1;    // Bronze
        return 0; // No tier
    }
    
    /// @dev Simulates oracle response for MVP
    function _simulateOracleResponse(bytes32 requestId, IOracleTypes.OracleType oracleType) internal {
        
        bool verified = true;
        bytes32 proofHash = keccak256(abi.encodePacked(requestId, block.timestamp));
        
        // Self call to process result
        this.receiveOracleResult(requestId, verified, proofHash);
    }
}