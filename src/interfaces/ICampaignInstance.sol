// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { IOracleTypes } from "./IOracleTypes.sol";

/// @title ICampaignInstance
/// @notice Interface for CampaignInstance contracts in the hybrid architecture
interface ICampaignInstance {
    // ============ ENUMS ============
    enum CampaignState {
        Draft,
        Active,
        Paused,
        Successful,
        Failed,
        Cancelled
    }
    
    enum MilestoneStatus {
        Pending,
        InProgress,
        Submitted,
        Approved,
        Paused,
        Rejected,
        Paid,
        Cancelled,
        Unknown
    }
    
    enum MilestoneType {
        FUNDING_PROPOSAL,
        WORK_DELIVERY
    }
    
    // _enum OracleType {
    //     LOCATION,
    //     AI,
    //     COMPLIANCE
    // }
    
    // ============ STRUCTS ============
    struct Milestone {
        uint32 id;
        string title;
        string description;
        uint32 percentage;
        uint256 calculatedAmount;
        uint64 deadline;
        uint256 amountWithdrawn;
        MilestoneStatus status;
        MilestoneType mType;
        string evidenceURI;
        bytes32 locationProofHash;
        bytes32 aiProofHash;
        bytes32 attestationVerifiedHash;
        bytes32 zk_proofVerified;
        bool locationVerified;
        bool aiVerified;
        bool zk_Verified;
        bool attestationVerified;
        uint64 submittedAt;
        uint64 verifiedAt;
    }
    
    struct VotingResult {
        uint256 approvalVotes;
        uint256 rejectionVotes;
        uint256 totalVotes;
        uint16 approvalPercentage;
        bytes32 verificationHash;
        bytes32 batchId;
        bytes32 offchainVoteId;
        address submittedBy;
        uint64 submittedAt;
    }
    
    struct DAOMember {
        address memberAddress;
        uint256 donationAmount;
        uint256 votingPower;
        bool isActive;
        uint64 joinedAt;
    }
    
    // ============ INITIALIZATION ============
    
    /// @notice Initializes the campaign with its data
    /// @dev Called by Factory after deployment
  function initializeCampaign(
    address _creator,
    uint256 _campaignId,
    address _diamondAddress,
    string calldata _title,
    string calldata _description,
    uint256 _goalAmount,
    address _token,
    uint64 _duration
) external;

    
    // ============ CORE CAMPAIGN FUNCTIONS ============
    
    /// @notice Accepts donations to the campaign
    function donate(uint256 amount) external payable;
    
    /// @notice Creates a new milestone
    function createMilestone(
        string calldata title,
        string calldata description,
        uint32 percentage,
        uint64 deadline,
        MilestoneType mType
    ) external returns (uint32 milestoneId);
    
    /// @notice Submits evidence for a milestone
    function submitEvidence(
        uint32 milestoneId,
        string calldata evidenceURI
    ) external;
    
    /// @notice Withdraws funds for an approved milestone
    function withdrawMilestoneFunds(uint32 milestoneId) external;
    
    // ============ COORDINATION FUNCTIONS ============
    
    /// @notice Processes oracle verification results from Diamond
    function processOracleResult(
        uint32 milestoneId,
         IOracleTypes.OracleType oracleType,
        bool verified,
        bytes32 proofHash
    ) external;
    
    /// @notice Processes voting results from Diamond
    function processVotingResult(
        uint32 milestoneId,
        bool approved,
        VotingResult calldata result
    ) external;
    
    /// @notice Registers a donation with Diamond for cross-campaign features
    // function registerDonationWithDiamond(address donor, uint256 amount) external;
    
    // ============ VIEW FUNCTIONS ============
    
    function getCampaignId() external view returns (uint256);
    function getCreator() external view returns (address);
    function getGoalAmount() external view returns (uint256);
    function getTotalRaised() external view returns (uint256);
    function getDeadline() external view returns (uint64);
    function getCampaignState() external view returns (CampaignState);
    function getTokenAddress() external view returns (address);
    function getMilestone(uint32 milestoneId) external view returns (Milestone memory);
    function getDonorBalance(address donor) external view returns (uint256);
    function isActive() external view returns (bool);

    
    // ============ EVENTS ============
    event DonationReceived(address indexed donor, uint256 amount, uint256 newTotal);
    event MilestoneCreated(uint32 indexed milestoneId, string title, uint32 percentage, uint64 deadline);
    event EvidenceSubmitted(uint32 indexed milestoneId, string evidenceURI);
    event MilestoneStatusUpdated(uint32 indexed milestoneId, MilestoneStatus oldStatus, MilestoneStatus newStatus);
    event FundsWithdrawn(uint32 indexed milestoneId, uint256 amount, address recipient);
    event OracleResultProcessed(uint32 indexed milestoneId, IOracleTypes.OracleType oracleType, bool verified);
    event DonationRegistrationFailed(address indexed donor, uint256 amount);
    event VotingResultProcessed(uint32 indexed milestoneId, bool approved, uint256 totalVotes);
    // event MilestoneStatusUpdated(uint32 milestoneId, uint8 oldStatus, uint8 newStatus);

    event CampaignStateUpdated(CampaignState oldState, CampaignState newState);
   event CampaignInitialized(address indexed creator, string title, uint256 goalAmount, uint64 deadline);
   /// @notice Emitted when a donation registration is queued for Diamond
event DonationQueued(uint32 pendingId, address donor, uint256 amount);

/// @notice Emitted when a queued donation is successfully processed by Diamond
event DonationProcessed(uint32 pendingId, address donor, uint256 amount);
// Add these to your contract events
event CampaignSuccessful(uint256 totalRaised, uint256 goalAmount);
event CampaignFailed(uint256 totalRaised, uint256 goalAmount);
event RefundClaimed(address indexed donor, uint256 amount);

}