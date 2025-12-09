// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ICampaignInstance} from "./interfaces/ICampaignInstance.sol";
import {IIdentityFacet} from "./interfaces/IIdentityFacet.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IOracleTypes} from "./interfaces/IOracleTypes.sol";

/**
 * @title CampaignInstance
 * @notice Standalone contract for individual campaigns in the hybrid architecture
 * @dev Stores ALL campaign-specific data (funds, milestones, evidence, donors)
 *      Coordinates with Diamond for cross-campaign features (voting, oracles, tiers)
 * @author EcoFund Team
 */
contract CampaignInstance is ICampaignInstance, IOracleTypes {

    
  using SafeERC20 for IERC20;
    
//     // ============================================
//     // STATE VARIABLES - SPENDING TRACKING
//     // ============================================
    
    /// @dev Spending record structure for transparency
    struct SpendingRecord {
        uint256 amount;
        string description;
        uint64 timestamp;
        bytes32 receiptHash;
        uint32 milestoneId;
    }

        
    struct DonationData {
        address donor;
        uint256 amount;
        bool isNative;
    }

    /// @dev Structure for pending Diamond registrations
struct PendingRegistration {
    address donor;
    uint256 amount;
    uint64 timestamp;
    bool processed;
}
    
    // ============================================
    // IMMUTABLES (Not counted)
    // ============================================
    uint256 public immutable override getCampaignId;
    address public immutable diamondAddress;

    // ============================================
    // STRUCTS
    // ============================================
    
    struct CampaignCore {
        address creator;
        address tokenAddress;
        uint256 goalAmount;
        uint256 totalRaised;
        uint64 duration;
        uint64 deadline;
        CampaignState state;
        bool initialized;
    }
    
    struct DonationConstraints {
        uint256 minDonation;
        uint256 maxDonation;
        uint256 required;
        uint256 unit;
    }
    
    struct Counters {
        uint32 nextMilestoneId;
        uint32 nextSpendingId;
        uint32 nextPendingId;
        // Remove milestoneCount, it's just nextMilestoneId - 1
    }

    // ============================================
    // STATE VARIABLES (11 total)
    // ============================================
    
    CampaignCore public core;                                    
    DonationConstraints public constraints;                      
    Counters public counters;                                   
    
    string public title;                                         
    string public description;                                   
    
    mapping(uint32 => Milestone) public milestones;           
    mapping(address => uint256) public override getDonorBalance; 
    mapping(address => DAOMember) public daoMembers;             
    mapping(uint32 => PendingRegistration) public pendingRegistrations; 
    mapping(uint32 => SpendingRecord) public spendingRecords;    
    
    address[] public donors;      
    
    // ============================================
    // ERRORS
    // ============================================
    
    error CampaignInstance_NotInitialized();
    error CampaignInstance_AlreadyInitialized();
    error CampaignInstance_NotCreator();
    error CampaignInstance_CampaignNotActive();
    error CampaignInstance_CampaignEnded();
    error CampaignInstance_InvalidAmount();
    error CampaignInstance_InvalidPercentage();
    error CampaignInstance_MilestoneNotFound();
    error CampaignInstance_MilestoneNotApproved();
    error CampaignInstance_InsufficientFunds();
    error CampaignInstance_OnlyDiamond();
    error CampaignInstance_InvalidMilestoneStatus();
    error CampaignInstance_MilestoneAlreadyPaid();
    error CampaignInstance_NativeTokenMismatch();
    error CampaignInstance_NoNativeTokensExpected();
    error CampaignInstance_NotKYCVerified();
    error CampaignInstance_DonationExceedsMaximum(uint256 max, uint256 provided);
    error CampaignInstance_DonationBelowMinimum(uint256 min, uint256 provided);
    error CampaignInstance_DonationUnitMismatch(uint256 unit, uint256 provided);
    error CampaignInstance_TransferFailed();
    error CampaignInstance_DeadlineNotReached();
error CampaignInstance_AlreadyFinalized();
error CampaignInstance_RefundNotAvailable();
error CampaignInstance_NoContribution();
    
    // ============================================
    // MODIFIERS
    // ============================================
    
    /**
     * @dev Ensures contract is initialized
     */
    modifier onlyInitialized() {
        if (!core.initialized) revert CampaignInstance_NotInitialized();
        _;
    }
    
    /**
     * @dev Restricts access to campaign creator only
     */
    modifier onlyCreator() {
        if (msg.sender != core.creator) revert CampaignInstance_NotCreator();
        _;
    }
    
    /**
     * @dev Ensures campaign is in active state
     */
    modifier onlyActive() {
        if (core.state != CampaignState.Active) revert CampaignInstance_CampaignNotActive();
        _;
    }
    
    /**
     * @dev Ensures current time is before deadline
     */
    modifier onlyBeforeDeadline() {
        if (block.timestamp > core.deadline) revert CampaignInstance_CampaignEnded();
        _;
    }
    
    /**
     * @dev Restricts access to Diamond contract only
     */
    modifier onlyDiamond() {
        if (msg.sender != diamondAddress) revert CampaignInstance_OnlyDiamond();
        _;
    }
    
    /**
     * @dev Validates milestone exists
     * @param milestoneId The milestone ID to validate
     */
    modifier validMilestone(uint32 milestoneId) {
        if (milestones[milestoneId].id != milestoneId) revert CampaignInstance_MilestoneNotFound();
        _;
    }
    
    // ============================================
    // CONSTRUCTOR
    // ============================================
    
    /**
     * @notice Deploys a new CampaignInstance
     * @dev Sets immutable campaign ID and Diamond address
     * @param _campaignId Unique identifier for this campaign
     * @param _diamondAddress Address of the Diamond coordination contract
     */
    constructor(uint256 _campaignId, address _diamondAddress) {
        getCampaignId = _campaignId;
        diamondAddress = _diamondAddress;
       
    }
    
    // ============================================
    // INITIALIZATION
    // ============================================
    
/**
 * @notice Initializes the campaign with its configuration
 * @dev Called once by Factory after deployment. Uses structs to avoid stack issues.
 * @param _creator Address of the campaign creator
 * @param _title Campaign title
 * @param _description Campaign description
 * @param _goalAmount Funding goal in token units
 * @param _token Token address (address(0) for native token)
 * @param _duration Campaign duration in seconds
 */
function initializeCampaign(
    address _creator,
    uint256 /* _campaignId */,
    address /* _diamondAddress */,
    string calldata _title,
    string calldata _description,
    uint256 _goalAmount,
    address _token,
    uint64 _duration
) external {
    if (core.initialized) revert CampaignInstance_AlreadyInitialized();

    // Initialize core campaign data
    core.creator = _creator;
    core.goalAmount = _goalAmount;
    core.tokenAddress = _token;
    core.duration = _duration;
    core.deadline = uint64(block.timestamp + _duration);
    core.totalRaised = 0;
    core.state = CampaignState.Active;
    core.initialized = true;
    
    // Set campaign metadata
    title = _title;
    description = _description;

    // Initialize counters
    counters.nextMilestoneId = 0;
    counters.nextSpendingId = 0;
    counters.nextPendingId = 0;

    emit CampaignInitialized(_creator, _title, _goalAmount, core.deadline);
}
    
    // ============================================
    // DONATION FUNCTIONS
    // ============================================
    
    /**
     * @notice Accepts donations to the campaign with KYC verification
     * @dev Implements US6 (KYC/DAO membership) and  (proportional voting power)
     *    
     * @param amount Amount to donate in token units
     */
    function donate(uint256 amount) 
        external 
        payable 
        override 
        onlyInitialized 
        onlyActive 
        onlyBeforeDeadline 
    {

         DonationData memory data = DonationData({
        donor: msg.sender,
        amount: amount,
        isNative: core.tokenAddress == address(0)
    });
        // Validate donation amount
        _validateDonationAmount(data.amount);
        
        // Verify KYC status
        _verifyKYC(data.donor);
        
        
    // Process token transfer
     _processTokenTransfer(data.amount);
    
    // Update donation state
    _updateDonationState(data.donor, data.amount);

    _registerDonationWithDiamond(data);
        
        // Step 6: Emit event
        // emit DonationReceived(msg.sender, amount, getTotalRaised);
         emit DonationReceived(data.donor, data.amount, core.totalRaised);
        
        // Step 7: Check goal completion
        _updateCampaignState();
    }

    /**
     * @dev Validates donation amount against constraints
     * @param amount Amount to validate
     */
    function _validateDonationAmount(uint256 amount) internal view {
        if (amount == 0) revert CampaignInstance_InvalidAmount();
        
        if (constraints.maxDonation > 0 && amount > constraints.maxDonation) {
            revert CampaignInstance_DonationExceedsMaximum(constraints.maxDonation, amount);
        }
        
        if (constraints.minDonation > 0 && amount < constraints.minDonation) {
            revert CampaignInstance_DonationBelowMinimum(constraints.minDonation, amount);
        }
    }

    /**
     * @dev Verifies donor has completed KYC
     * @param donor Address to verify
     */
    function _verifyKYC(address donor) internal view {
        IIdentityFacet identityFacet = IIdentityFacet(diamondAddress);
        (bool kycVerified, , ) = identityFacet.isKYCVerified(donor);
        if (!kycVerified) {
            revert CampaignInstance_NotKYCVerified();
        }
    }

    /**
     * @dev Processes token transfer (native or ERC20)
     * @param amount Amount to transfer
     */
    function _processTokenTransfer(uint256 amount) internal {
        if (core.tokenAddress == address(0)) {
            // Native token donation
            if (msg.value != amount) revert CampaignInstance_NativeTokenMismatch();
        } else {
            // ERC20 token donation
            if (msg.value != 0) revert CampaignInstance_NoNativeTokensExpected();
            IERC20(core.tokenAddress).safeTransferFrom(msg.sender, address(this), amount);
        }
    }

    /**
     * @dev Updates campaign state after donation
     * @param donor Donor address
     * @param amount Donation amount
     */
    function _updateDonationState(address donor, uint256 amount) internal {
        // Update total raised
        core.totalRaised += amount;
        
        // Add to donors array if first donation
        if (getDonorBalance[donor] == 0) {
            donors.push(donor);
        }
        getDonorBalance[donor] += amount;

        // Update DAO membership
        if (daoMembers[donor].memberAddress == address(0)) {
            // First donation - create new member
            daoMembers[donor] = DAOMember({
                memberAddress: donor,
                donationAmount: amount,
                votingPower: amount,
                isActive: true,
                joinedAt: uint64(block.timestamp)
            });
        } else {
            // Existing donor - update amounts
            daoMembers[donor].donationAmount += amount;
            daoMembers[donor].votingPower += amount;
        }
    }

    /**
     * @dev Checks if campaign goal is reached and updates state
     */
    function _updateCampaignState() internal {
        if (core.totalRaised >= core.goalAmount) {
            core.state = CampaignState.Successful;
        }
    }

    // /**
    //  * @dev Registers donation with Diamond coordination layer
    //  * @param donor Donor address
    //  * @param amount Donation amount
    //  */
    // function _registerDonationWithDiamond(address donor, uint256 amount) internal {
    //     try IIdentityFacet(diamondAddress).registerDonation(donor, amount, getCampaignId) {
    //         // Successfully registered
    //     } catch {
    //         // Log error but don't fail donation
    //         emit DonationRegistrationFailed(donor, amount);
    //     }
    // }

    function _registerDonationWithDiamond(DonationData memory data) internal {
    try IIdentityFacet(diamondAddress).registerDonation(data.donor, data.amount, getCampaignId) {
        // Successfully registered
    } catch {
        // Queue for retry
        uint32 pendingId = counters.nextSpendingId;
        pendingRegistrations[pendingId] = PendingRegistration({
            donor: data.donor,
            amount: data.amount,
            timestamp: uint64(block.timestamp),
            processed: false
        });
        emit DonationQueued(pendingId, data.donor, data.amount);
    }
}

/**
 * @notice Retries failed Diamond registrations
 * @dev Can be called by anyone to help process queued donations
 * @param pendingIds Array of pending registration IDs to retry
 */
function retryDiamondRegistrations(uint32[] calldata pendingIds) external {
    for (uint i = 0; i < pendingIds.length; i++) {
        uint32 pendingId = pendingIds[i];
        PendingRegistration storage pending = pendingRegistrations[pendingId];
        
        // Skip if already processed or doesn't exist
        if (pending.processed || pending.donor == address(0)) continue;
        
        try IIdentityFacet(diamondAddress).registerDonation(
            pending.donor,
            pending.amount,
            getCampaignId
        ) {
            // Mark as processed
            pending.processed = true;
            emit DonationProcessed(pendingId, pending.donor, pending.amount);
        } catch {
            
        }
    }
}


    
    // ============================================
    // MILESTONE MANAGEMENT
    // ============================================

    function createMilestone(
    string calldata milestoneTitle,
    string calldata milestoneDescription,
    uint32 percentage,
    uint64 deadline,
    MilestoneType mType
) external override onlyInitialized onlyCreator onlyActive returns (uint32) {
    if (percentage == 0 || percentage > 10000) revert CampaignInstance_InvalidPercentage();
    if (deadline <= block.timestamp) revert CampaignInstance_CampaignEnded();

    uint32 milestoneId = counters.nextMilestoneId++;
    
    uint256 calculatedAmount = (core.goalAmount * percentage) / 10000;

    milestones[milestoneId] = Milestone({
        id: milestoneId,
        title: milestoneTitle,
        description: milestoneDescription,
        percentage: percentage,
        calculatedAmount: calculatedAmount,
        deadline: deadline,
        amountWithdrawn: 0,
        status: MilestoneStatus.Pending,
        mType: mType,
        evidenceURI: "",
        locationProofHash: bytes32(0),
        aiProofHash: bytes32(0),
        attestationVerifiedHash: bytes32(0),
        zk_proofVerified: bytes32(0),
        locationVerified: false,
        aiVerified: false,
        attestationVerified: false,
        zk_Verified: false,
        submittedAt: 0,
        verifiedAt: 0
    });

    emit MilestoneCreated(milestoneId, milestoneTitle, percentage, deadline);
    return milestoneId;
}

    // /**
    //  * @notice Creates a new milestone for the campaign
    //  * @dev Only callable by campaign creator. Refactored to avoid stack issues.
    //  * @param milestoneTitle Title of the milestone
    //  * @param milestoneDescription Description of the milestone
    //  * @param percentage Percentage of goal (in basis points, 10000 = 100%)
    //  * @param deadline Milestone deadline timestamp
    //  * @param mType Type of milestone verification required
    //  * @return milestoneId The ID of the created milestone
    //  */
    // function createMilestone(
    //     string calldata milestoneTitle,
    //     string calldata milestoneDescription,
    //     uint32 percentage,
    //     uint64 deadline,
    //     MilestoneType mType
    // ) external override onlyInitialized onlyCreator onlyActive returns (uint32 milestoneId) {
    //     // Validate inputs
    //     _validateMilestoneInputs(percentage, deadline);

    //     // Generate milestone ID
    //     milestoneId = counters.nextMilestoneId;
        
    //     // Store milestone
    //     _storeMilestone(milestoneId, milestoneTitle, milestoneDescription, percentage, deadline, mType);

        
    //     emit MilestoneCreated(milestoneId, milestoneTitle, percentage, deadline);

    //     return milestoneId;
    // }

    // /**
    //  * @dev Validates milestone creation inputs
    //  * @param percentage Percentage in basis points
    //  * @param deadline Milestone deadline
    //  */
    // function _validateMilestoneInputs(uint32 percentage, uint64 deadline) internal view {
    //     if (percentage == 0 || percentage > 10000) {
    //         revert CampaignInstance_InvalidPercentage();
    //     }
    //     if (deadline <= block.timestamp) {
    //         revert CampaignInstance_CampaignEnded();
    //     }
    // }

    // /**
    //  * @dev Stores milestone data in contract storage
    //  * @param milestoneId ID for the milestone
    //  * @param milestoneTitle Title of milestone
    //  * @param milestoneDescription Description of milestone
    //  * @param percentage Percentage in basis points
    //  * @param deadline Milestone deadline
    //  * @param mType Milestone type
    //  */
    // function _storeMilestone(
    //     uint32 milestoneId,
    //     string calldata milestoneTitle,
    //     string calldata milestoneDescription,
    //     uint32 percentage,
    //     uint64 deadline,
    //     MilestoneType mType
    // ) internal {
    //     uint256 calculatedAmount = (core.goalAmount * percentage) / 10000;
        
    //     milestones[milestoneId] = Milestone({
    //         id: milestoneId,
    //         title: milestoneTitle,
    //         description: milestoneDescription,
    //         percentage: percentage,
    //         calculatedAmount: calculatedAmount,
    //         deadline: deadline,
    //         amountWithdrawn: 0,
    //         status: MilestoneStatus.Pending,
    //         mType: mType,
    //         evidenceURI: "",
    //         locationProofHash: bytes32(0),
    //         aiProofHash: bytes32(0),
    //         attestationVerifiedHash: bytes32(0), 
    //         zk_proofVerified: bytes32(0),
    //         locationVerified: false,
    //         aiVerified: false,
    //         attestationVerified: false,        
    //         zk_Verified: false,                 
    //         submittedAt: 0,
    //         verifiedAt: 0
    //     });
    // }
    
    /**
     * @notice Submits evidence for a completed milestone
     * @dev Requests oracle verification via Diamond
     * @param milestoneId ID of the milestone
     * @param evidenceURI URI pointing to evidence data
     */
    function submitEvidence(
        uint32 milestoneId,
        string calldata evidenceURI
    ) external override onlyInitialized onlyCreator onlyActive validMilestone(milestoneId) {
        Milestone storage milestone = milestones[milestoneId];
        
        // Check milestone status is valid for submission
        if (milestone.status != MilestoneStatus.Pending && 
            milestone.status != MilestoneStatus.Rejected) {
            revert CampaignInstance_InvalidMilestoneStatus();
        }
        
        // Update milestone with evidence
        milestone.evidenceURI = evidenceURI;
        milestone.status = MilestoneStatus.Submitted;
        milestone.submittedAt = uint64(block.timestamp);
        milestone.locationVerified = false;
        milestone.aiVerified = false;
        
        // Request oracle verification
        bytes32 evidenceHash = keccak256(abi.encodePacked(evidenceURI));
        _requestOracleVerification(milestoneId, evidenceHash);
        
        emit EvidenceSubmitted(milestoneId, evidenceURI);
        emit MilestoneStatusUpdated(milestoneId, MilestoneStatus.Pending, MilestoneStatus.Submitted);
    }
    
    /**
     * @dev Requests oracle verification from Diamond
     * @param milestoneId ID of milestone to verify
     * @param evidenceHash Hash of evidence data
     */
    function _requestOracleVerification(uint32 milestoneId, bytes32 evidenceHash) internal {
        // Call Diamond to coordinate oracle verification
        // Implementation depends on Diamond interface
        // Placeholder for now
    }
    
    /**
     * @notice Withdraws funds for an approved milestone
     * @dev Only callable by creator after milestone approval
     * @param milestoneId ID of the milestone to withdraw funds for
     */
    function withdrawMilestoneFunds(uint32 milestoneId) 
        external 
        override 
        onlyInitialized 
        onlyCreator 
        validMilestone(milestoneId) 
    {
        Milestone storage milestone = milestones[milestoneId];
        
        // Validate milestone status
        if (milestone.status != MilestoneStatus.Approved) {
            revert CampaignInstance_MilestoneNotApproved();
        }
        
        if (milestone.amountWithdrawn >= milestone.calculatedAmount) {
            revert CampaignInstance_MilestoneAlreadyPaid();
        }
        
        // Calculate remaining amount
        uint256 remainingAmount = milestone.calculatedAmount - milestone.amountWithdrawn;
        if (remainingAmount > core.totalRaised) {
            revert CampaignInstance_InsufficientFunds();
        }
        
        // Update state before transfer (CEI pattern)
        milestone.amountWithdrawn += remainingAmount;
        core.totalRaised -= remainingAmount;
        
        if (milestone.amountWithdrawn == milestone.calculatedAmount) {
            milestone.status = MilestoneStatus.Paid;
        }
        
        // Execute transfer
        _transferFunds(core.creator, remainingAmount);
        
        // Record spending for transparency
        _recordSpending(remainingAmount, "Milestone payout", bytes32(0), milestoneId);
        
        emit FundsWithdrawn(milestoneId, remainingAmount, core.creator);
        emit MilestoneStatusUpdated(milestoneId, MilestoneStatus.Approved, milestone.status);
    }

    /**
     * @dev Transfers funds to recipient (native or ERC20)
     * @param recipient Address to receive funds
     * @param amount Amount to transfer
     */
    function _transferFunds(address recipient, uint256 amount) internal {
        if (core.tokenAddress == address(0)) {
            // Native token transfer
            (bool success, ) = payable(recipient).call{value: amount}("");
            if (!success) revert CampaignInstance_TransferFailed();
        } else {
            // ERC20 token transfer
            IERC20(core.tokenAddress).safeTransfer(recipient, amount);
        }
    }
    
    // ============================================
    // COORDINATION WITH DIAMOND
    // ============================================
    
    // /**
    //  * @notice Processes oracle verification results from Diamond
    //  * @dev Called by Diamond coordination layer after oracle verification
    //  * @param milestoneId ID of the milestone being verified
    //  * @param oracleType Type of oracle that performed verification
    //  * @param verified Whether verification passed
    //  * @param proofHash Hash of the verification proof
    //  */
    // function processOracleResult(
    //     uint32 milestoneId,
    //     IOracleTypes.OracleType oracleType,
    //     bool verified,
    //     bytes32 proofHash
    // ) external override onlyInitialized onlyDiamond validMilestone(milestoneId) {
    //     Milestone storage milestone = milestones[milestoneId];
        
    //     if (milestone.status != MilestoneStatus.Submitted) {
    //         revert CampaignInstance_InvalidMilestoneStatus();
    //     }
        
    //     // Update verification status based on oracle type
    //     if (oracleType == IOracleTypes.OracleType.LOCATION) {
    //         milestone.locationVerified = verified;
    //         milestone.locationProofHash = proofHash;
    //     } else if (oracleType == IOracleTypes.OracleType.AI) {
    //         milestone.aiVerified = verified;
    //         milestone.aiProofHash = proofHash;
    //     } else if (oracleType == IOracleTypes.OracleType.ATTESTATION) {
    //         milestone.attestationVerified = verified;
    //         milestone.attestationVerifiedHash = proofHash;
    //     } else if (oracleType == IOracleTypes.OracleType.ZK_PROOF) {
    //         milestone.zk_Verified = verified;
    //         milestone.zk_proofVerified = proofHash;
    //     }
        
    //     milestone.verifiedAt = uint64(block.timestamp);
        
    //     // Check if all required verifications are complete
    //     if (milestone.locationVerified && 
    //         milestone.aiVerified && 
    //         milestone.attestationVerified && 
    //         milestone.zk_Verified) {
    //         _requestDAOVoting(milestoneId);
    //     }
        
    //     emit OracleResultProcessed(milestoneId, oracleType, verified);
    // }

       /**
     * @notice Processes oracle verification results from Diamond
     * @dev Called by Diamond coordination layer after oracle verification
     * @param milestoneId ID of the milestone being verified
     * @param oracleType Type of oracle that performed verification
     * @param verified Whether verification passed
     * @param proofHash Hash of the verification proof
     */
    function processOracleResult(
    uint32 milestoneId,
    OracleType oracleType,
    bool verified,
    bytes32 proofHash
) external onlyInitialized onlyDiamond validMilestone(milestoneId) {
    Milestone storage milestone = milestones[milestoneId];

    if (milestone.status != MilestoneStatus.Submitted) {
        revert CampaignInstance_InvalidMilestoneStatus();
    }

    _applyOracleResult(milestone, oracleType, verified, proofHash);

    if (_allVerificationsPassed(milestone)) {
        _requestDAOVoting(milestoneId);
    }

    emit OracleResultProcessed(milestoneId, oracleType, verified);
}


function _applyOracleResult(
    Milestone storage milestone,
    OracleType oracleType,
    bool verified,
    bytes32 proofHash
) internal {
    if (oracleType == OracleType.LOCATION) {
        milestone.locationVerified = verified;
        milestone.locationProofHash = proofHash;
    } else if (oracleType == OracleType.AI) {
        milestone.aiVerified = verified;
        milestone.aiProofHash = proofHash;
    } else if (oracleType == OracleType.ATTESTATION) {
        milestone.attestationVerified = verified;
        milestone.attestationVerifiedHash = proofHash;
    } else if (oracleType == OracleType.ZK_PROOF) {
        milestone.zk_Verified = verified;
        milestone.zk_proofVerified = proofHash;
    }

    milestone.verifiedAt = uint64(block.timestamp);
}


function _allVerificationsPassed(Milestone storage milestone) internal view returns (bool) {
    return milestone.locationVerified &&
           milestone.aiVerified &&
           milestone.attestationVerified &&
           milestone.zk_Verified;
}
    
    /**
     * @notice Processes voting results from Diamond
     * @dev Called by Diamond after DAO voting completes
     * @param milestoneId ID of the milestone that was voted on
     * @param approved Whether the milestone was approved
     * @param result Detailed voting results
     */
    function processVotingResult(
        uint32 milestoneId,
        bool approved,
        VotingResult calldata result
    ) external override onlyInitialized onlyDiamond validMilestone(milestoneId) {
        Milestone storage milestone = milestones[milestoneId];
        
        if (milestone.status != MilestoneStatus.Submitted) {
            revert CampaignInstance_InvalidMilestoneStatus();
        }
        
        MilestoneStatus oldStatus = milestone.status;
        MilestoneStatus newStatus = approved ? MilestoneStatus.Approved : MilestoneStatus.Rejected;
        
        milestone.status = newStatus;
        
        emit VotingResultProcessed(milestoneId, approved, result.totalVotes);
        emit MilestoneStatusUpdated(milestoneId, oldStatus, newStatus);
    }
    
    /**
     * @dev Requests DAO voting via Diamond
     * @param milestoneId ID of milestone to vote on
     */
    function _requestDAOVoting(uint32 milestoneId) internal {
        // Call Diamond to initiate DAO voting process
        // Implementation depends on Diamond interface
        // Placeholder for now
    }
    
    // ============================================
    // SPENDING TRACKING
    // ============================================
    
    /**
     * @dev Records spending for transparency (US4, US12)
     * @param amount Amount spent
     * @param spendingDescription Description of spending
     * @param receiptHash Hash of receipt/proof
     * @param milestoneId Associated milestone ID
     */
    function _recordSpending(
        uint256 amount,
        string memory spendingDescription,
        bytes32 receiptHash,
        uint32 milestoneId
    ) internal {
        uint32 spendingId = counters.nextSpendingId++;
        
        spendingRecords[spendingId] = SpendingRecord({
            amount: amount,
            description: spendingDescription,
            timestamp: uint64(block.timestamp),
            receiptHash: receiptHash,
            milestoneId: milestoneId
        });
    }
    
    /**
     * @notice Records additional spending (for post-withdrawal expenses)
     * @dev Allows creator to maintain transparency on fund usage
     * @param spendingDescription Description of the spending
     * @param amount Amount spent
     * @param receiptHash Hash of receipt/proof
     * @param milestoneId Associated milestone ID
     */
    function recordSpending(
        string calldata spendingDescription,
        uint256 amount,
        bytes32 receiptHash,
        uint32 milestoneId
    ) external onlyInitialized onlyCreator validMilestone(milestoneId) {
        _recordSpending(amount, spendingDescription, receiptHash, milestoneId);
    }
    
    // ============================================
    // CAMPAIGN STATE MANAGEMENT
    // ============================================
    
    /**
     * @notice Pauses the campaign
     * @dev Only callable by creator when campaign is active
     */
    function pauseCampaign() external onlyInitialized onlyCreator onlyActive {
        CampaignState oldState = core.state;
        core.state = CampaignState.Paused;
        
        emit CampaignStateUpdated(oldState, core.state);
    }
    
    /**
     * @notice Resumes a paused campaign
     * @dev Only callable by creator when campaign is paused
     */
    function resumeCampaign() external onlyInitialized onlyCreator {
        if (core.state != CampaignState.Paused) {
            revert CampaignInstance_CampaignNotActive();
        }
        
        CampaignState oldState = core.state;
        core.state = CampaignState.Active;
        
        emit CampaignStateUpdated(oldState, core.state);
    }
    
    /**
     * @notice Cancels the campaign
     * @dev Only callable by creator. Cannot cancel finalized campaigns.
     */
    function cancelCampaign() external onlyInitialized onlyCreator {
        if (core.state == CampaignState.Successful || 
            core.state == CampaignState.Failed || 
            core.state == CampaignState.Cancelled) {
            revert CampaignInstance_CampaignNotActive();
        }
        
        CampaignState oldState = core.state;
        core.state = CampaignState.Cancelled;
        
        emit CampaignStateUpdated(oldState, core.state);
    }
    


    /**
 * @notice Finalizes campaign after deadline
 * @dev Can be called by anyone after deadline. Sets final state based on funding success.
 */
function finalizeCampaign() external onlyInitialized {
    // Check deadline has passed
    if (block.timestamp <= core.deadline) {
        revert CampaignInstance_DeadlineNotReached();
    }
    
    // Prevent re-finalization
    if (core.state == CampaignState.Successful || 
        core.state == CampaignState.Failed ||
        core.state == CampaignState.Cancelled) {
        revert CampaignInstance_AlreadyFinalized();
    }
    
    CampaignState oldState = core.state;
    
    // Determine final state based on funding
    if (core.totalRaised >= core.goalAmount) {
        core.state = CampaignState.Successful;
        emit CampaignSuccessful(core.totalRaised, core.goalAmount);
    } else {
        core.state = CampaignState.Failed;
        emit CampaignFailed(core.totalRaised, core.goalAmount);
       
    }
    
    emit CampaignStateUpdated(oldState, core.state);
}

/**
 * @notice Claim refund for failed campaign
 */
function claimRefund() external onlyInitialized {
    if (core.state != CampaignState.Failed) {
        revert CampaignInstance_RefundNotAvailable();
    }
    
    uint256 contribution = getDonorBalance[msg.sender];
    if (contribution == 0) {
        revert CampaignInstance_NoContribution();
    }
    
    getDonorBalance[msg.sender] = 0;
    core.totalRaised -= contribution;
    
    _transferFunds(msg.sender, contribution);
    
    emit RefundClaimed(msg.sender, contribution);
}

/**
 * @notice Batch refund processing for failed campaigns 
 * @dev Only creator or contract owner can trigger batch refunds
 * @param recipients Array of donor addresses to refund
 */
function batchRefund(address[] calldata recipients) external onlyInitialized onlyCreator {
    if (core.state != CampaignState.Failed) {
        revert CampaignInstance_RefundNotAvailable();
    }
    
    for (uint256 i = 0; i < recipients.length; i++) {
        address donor = recipients[i];
        uint256 contribution = getDonorBalance[donor];
        
        if (contribution > 0) {
            getDonorBalance[donor] = 0;
            core.totalRaised -= contribution;
            _transferFunds(donor, contribution);
            emit RefundClaimed(donor, contribution);
        }
    }
}
    
    // ============================================
    // VIEW FUNCTIONS
    // ============================================

     function getCreator() external view override returns (address) {
        return core.creator;
    }
    
    function getGoalAmount() external view override returns (uint256) {
        return core.goalAmount;
    }
    
    function getTokenAddress() external view override returns (address) {
        return core.tokenAddress;
    }
    
    function getDeadline() external view override returns (uint64) {
        return core.deadline;
    }
    
    function getTotalRaised() external view override returns (uint256) {
        return core.totalRaised;
    }
    
    function getCampaignState() external view override returns (CampaignState) {
        return core.state;
    }
    
    /**
     * @notice Checks if campaign is currently active
     * @return bool True if campaign is active and not past deadline
     */
    function isActive() external view override returns (bool) {
        return core.state == CampaignState.Active && 
               block.timestamp <= core.deadline;
    }

    /**
 * @notice Gets pending registration data
 * @param pendingId ID of the pending registration
 * @return PendingRegistration struct with registration details
 */
function getPendingRegistration(uint32 pendingId) 
    external 
    view 
    returns (PendingRegistration memory) 
{
    return pendingRegistrations[pendingId];
}

/**
 * @notice Returns donors who haven't been refunded yet
 * @return Array of addresses with non-zero balances
 */
function getPendingRefunds() external view returns (address[] memory) {
uint256 count = 0;
    
    // First pass: count how many have balance > 0
    for (uint256 i = 0; i < donors.length; i++) {
        if (getDonorBalance[donors[i]] > 0) {
            count++;
        }
    }
    
    // If nobody to refund → return empty array early (saves gas)
    if (count == 0) {
        return new address[](0);
    }
    
    // Second pass: fill the array
    address[] memory pending = new address[](count);
    uint256 index = 0;
    
    for (uint256 i = 0; i < donors.length; i++) {
        address donor = donors[i];
        if (getDonorBalance[donor] > 0) {
            pending[index++] = donor;
        }
    }
    
    return pending;
}
    /**
     * @notice Gets milestone data by ID
     * @param milestoneId ID of the milestone
     * @return Milestone struct with all milestone data
     */
    function getMilestone(uint32 milestoneId) 
        external 
        view 
        override 
        validMilestone(milestoneId) 
        returns (Milestone memory) 
    {
        return milestones[milestoneId];
    }
    

    /**
 * @notice Returns the total number of milestones created
 * @return Total milestone count
 */
function getMilestoneCount() external view returns (uint32) {
    return counters.nextMilestoneId - 1;  
}

/**
 * @notice Returns the next milestone ID to be assigned
 * @return Next available milestone ID
 */
function getNextMilestoneId() external view returns (uint32) {
    return counters.nextMilestoneId;  
}  
    /**
     * @notice Gets all donor addresses
     * @return Array of all donor addresses
     */
    function getAllDonors() external view returns (address[] memory) {
        return donors;
    }

    
    
    /**
     * @notice Gets campaign ERC20 token balance
     * @return Current ERC20 token balance (0 if native token)
     */
    function getTokenBalance() external view returns (uint256) {
        if (core.tokenAddress == address(0)) return 0;
        return IERC20(core.tokenAddress ).balanceOf(address(this));
    }
    
    /**
     * @notice Gets spending record by ID
     * @param spendingId ID of the spending record
     * @return SpendingRecord struct with spending details
     */
    function getSpendingRecord(uint32 spendingId) 
        external 
        view 
        returns (SpendingRecord memory) 
    {
        return spendingRecords[spendingId];
    }
    
    /**
     * @notice Gets DAO member information
     * @param member Address of the DAO member
     * @return DAOMember struct with member details
     */
    function getDAOMember(address member) 
        external 
        view 
        returns (DAOMember memory) 
    {
        return daoMembers[member];
    }
    
    /**
     * @notice Gets total number of donors
     * @return Number of unique donors
     */
    function getDonorCount() external view returns (uint256) {
        return donors.length;
    }
    
    /**
     * @notice Checks if address is a donor
     * @param account Address to check
     * @return bool True if address has donated
     */
    function isDonor(address account) external view returns (bool) {
        return getDonorBalance[account] > 0;
    }
    
    /**
     * @notice Gets campaign progress as percentage
     * @return Percentage of goal reached (in basis points, 10000 = 100%)
     */
    function getProgress() external view returns (uint256) {
        if (core.goalAmount == 0) return 0;
        return (core.totalRaised * 10000) / core.goalAmount;
    }
    
    /**
     * @notice Gets time remaining until deadline
     * @return Seconds remaining (0 if past deadline)
     */
    function getTimeRemaining() external view returns (uint256) {
        if (block.timestamp >= core.deadline) return 0;
        return core.deadline - block.timestamp;
    }

       /** 
     * @return Current native token balance
     * @notice Gets ERC20 token balance
     */
    function getBalance() external view returns (uint256) {
        return address(this).balance;
    }
    
    // ============================================
    // RECEIVE FUNCTION
    // ============================================
    
    /**
     * @notice Accepts native token donations via direct transfer
     * @dev Only works for campaigns using native token (address(0))
     *      Performs basic validation and updates state
     */
    receive() external payable {
        require(core.tokenAddress == address(0), "Direct donations not allowed for ERC20 campaigns");
        require(core.state == CampaignState.Active, "Campaign not active");
        require(block.timestamp <= core.deadline, "Campaign ended");
        
        // Update total raised
        core.totalRaised += msg.value;
        
        // Update donor records
        if (getDonorBalance[msg.sender] == 0) {
            donors.push(msg.sender);
        }
        getDonorBalance[msg.sender] += msg.value;
        
        // Register with Diamond
         
    DonationData memory receiveData = DonationData({
        donor: msg.sender,
        amount: msg.value,
        isNative: true
    });

      _registerDonationWithDiamond(receiveData);
        
        emit DonationReceived(msg.sender, msg.value, core.totalRaised);
        
        // Check if goal reached
        if (core.totalRaised >= core.goalAmount) {
            core.state = CampaignState.Successful;
        }
    }

   
    
   }