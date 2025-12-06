// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import { IOracleTypes } from "../interfaces/IOracleTypes.sol";

/// @title LibAppStorage
/// @notice Shared application storage library for the EcoFundMe diamond.
/// @dev Provides centralized storage layout following EIP-2535 Diamond Standard.
///      Use via `LibAppStorage.diamondStorage()` from all facets.
///      IMPORTANT: Maintain append-only storage layout to prevent slot collisions.
library LibAppStorage {
    /// -----------------------------------------------------------------------
    /// Storage Slot
    /// -----------------------------------------------------------------------

    /// @notice Storage position identifier for AppStorage
    /// @dev Bump version suffix (v1, v2, etc.) on incompatible storage layout changes
    bytes32 internal constant APP_STORAGE_POSITION = keccak256("ecofundme.app.storage.v1");

    /// -----------------------------------------------------------------------
    /// Enums
    /// -----------------------------------------------------------------------

    /// @notice Campaign lifecycle states
    enum CampaignState {
        Draft,
        Active,
        Paused,
        Successful,
        Failed,
        Cancelled
    }

    /// @notice Milestone approval workflow states
    enum MilestoneStatus {
        Pending,
        Submitted,
        Approved,
        Rejected,
        Paid,
        Cancelled
    }

    /// @notice Types of milestones for different funding approaches
    enum MilestoneType {
        FUNDING_PROPOSAL, // Milestone releases funds for work
        WORK_DELIVERY // Milestone delivers completed work

    }

    /// @notice Task completion tracking states
    enum TaskStatus {
        Pending,
        InProgress,
        Completed,
        Blocked,
        Cancelled
    }

    /// @notice Offramp withdrawal processing states
    enum WithdrawalStatus {
        Requested,
        Processing,
        Completed,
        Failed,
        Cancelled
    }

      // Oracle coordination
    enum OracleType { LOCATION, AI, COMPLIANCE }
    enum OracleRequestStatus { PENDING, PROCESSING, COMPLETED, FAILED }

    /// -----------------------------------------------------------------------
    /// Structs (Optimized for Gas & Storage)
    /// -----------------------------------------------------------------------

        struct OracleRequest {
        uint256 campaignId;
        uint32 milestoneId;
        IOracleTypes.OracleType oracleType;
        bytes32 evidenceHash;
        uint64 requestedAt;
        OracleRequestStatus status;
        bool verified;
    }
    
    struct Vote {
        address voter;
        uint256 campaignId;
        uint32 milestoneId;
        bool approve;
        uint256 power;
        uint64 timestamp;
        bool voted;
    }
    

    /// @notice Geolocation proof for evidence validation
    /// @dev Coordinates stored as int32 scaled by 1e6 (microdegrees)
    ///      Example: 40.7128° → 40712800
    struct LocationProof {
        int32 latitude;
        ///< Scaled latitude: degrees * 1e6
        int32 longitude;
        ///< Scaled longitude: degrees * 1e6
        uint64 timestamp;
        ///< When location was verified
        bytes32 glassProofHash;
        ///< Glass-to-Glass protocol proof identifier
        address verifiedBy;
    }
    ///< Address of location verification oracle

    /// @notice AI-generated content detection result
    /// @dev Confidence stored as 0-10000 (basis points, 10000 = 100%)
    struct AIProofOfWorkResult {
        bool isReal;
        ///< True if content is human-generated
        uint16 confidence;
        ///< Detection confidence (0-10000, where 10000 = 100%)
        address verifiedBy;
        ///< Address of AI verification oracle
        uint64 timestamp;
    }
    ///< When verification was performed

    /// @notice Campaign funding milestone definition
    struct Milestone {
        uint32 id;
        ///< Unique identifier within campaign
        string title;
        ///< Human-readable milestone name
        string description;
        ///< Detailed milestone description
        uint32 percentage;
        ///< Percentage of total funds * 100 (e.g., 2500 = 25%)
        uint256 calculatedAmount;
        ///< Actual token amount (goalAmount * percentage / 10000)
        uint64 deadline;
        ///< Submission deadline timestamp
        uint256 amountWithdrawn;
        ///
        MilestoneStatus status;
        ///< Current approval state
        MilestoneType mType;
        ///< Funding or delivery milestone type
        string evidenceURI;
        ///< IPFS/Arweave URI for submitted evidence
        bytes32 locationProofHash;
        ///< Hash of location verification proof
        bytes32 aiProofOfWorkHash;
        // Now stores the ENTIRE LocationProof data structure (latitude, longitude, timestamp, etc.)
        LibAppStorage.LocationProof locationProof;
        // Now stores the ENTIRE AIProofOfWorkResult data structure (isReal, confidence, verifiedBy)
        LibAppStorage.AIProofOfWorkResult aiProof;
    }
    ///< Hash of AI verification proof

    /// @notice Campaign expenditure tracking record
    /// @dev Category stored as bytes32 hash for gas efficiency
    struct SpendingRecord {
        uint256 amount;
        ///< Amount spent in smallest token units
        bytes32 category;
        ///< keccak256(categoryName) for gas efficiency
        string description;
        ///< Human-readable spending description
        uint64 timestamp;
        ///< When spending occurred
        bytes32 receiptHash;
        ///< IPFS hash of receipt/documentation
        uint32 milestoneId;
    }
    ///< Associated milestone ID

    /// @notice Climate project task definition
    struct Task {
        uint32 id;
        ///< Unique identifier within campaign
        string title;
        ///< Task title
        string description;
        ///< Detailed task description
        TaskStatus status;
        ///< Current completion state
        uint64 deadline;
        ///< Completion deadline
        bytes32 completionProofHash;
        ///< Hash of completion evidence
        uint32[] dependencies;
        ///< Task IDs that must complete first
        uint32 milestoneId;
    }
    ///< Parent milestone ID

    /// @notice Aggregated voting results from external ZK rollup
    struct VotingResult {
        uint256 approvalVotes;
        ///< Total YES votes (weighted by donation)
        uint256 rejectionVotes;
        ///< Total NO votes (weighted by donation)
        uint256 totalVotes;
        ///< Sum of approval + rejection votes
        bytes32 verificationHash;
        ///< Hash of ZK proof/verification data
        bytes32 batchId;
        ///< External voting system batch identifier
        bytes32 offchainVoteId;
        ///< Reference to off-chain voting records
        address submittedBy;
        ///< Voting system operator address
        uint64 submittedAt;
        ///< When results were submitted
        uint16 approvalPercentage;
    }
    ///< Approval % * 100 (e.g., 5050 = 50.5%)

    /// @notice DAO member information for campaign governance
    struct DAOMember {
        address memberAddress;
        ///< Member's identity contract address
        uint256 donationAmount;
        ///< Total donated to campaign
        uint256 votingPower;
        ///< Voting power proportional to donation
        bool isActive;
        ///< Membership active status
        uint64 joinedAt;
    }
    ///< When member joined DAO

    /// @notice Offramp withdrawal request for converting crypto to fiat
    struct WithdrawalRequest {
        uint256 amount;
        ///< Amount to withdraw
        address offrampProvider;
        ///< Registered offramp service address
        bytes withdrawalData;
        ///< Encoded withdrawal details (bank info, etc.)
        WithdrawalStatus status;
        ///< Current processing state
        bytes32 transactionId;
        ///< Offramp provider transaction ID
        uint32 milestoneId;
        ///< Source milestone ID
        uint64 requestedAt;
        // < To track who requested the withdrawal,
        address requester;
        uint64 campaignId;
    }
    ///< When request was submitted

    /// @notice Creator reputation and credibility scoring
    /// @dev All scores stored as scaled integers for gas efficiency
    struct CredibilityProfile {
        uint32 baseScore;
        ///< Base credibility score (0-65535)
        uint32 projectsCompleted;
        ///< Count of successfully delivered projects
        uint32 projectsFailed;
        ///< Count of failed/cancelled projects
        uint256 totalFundsRaised;
        ///< Lifetime funds raised across all projects
        uint256 totalFundsDisbursed;
        ///< Lifetime funds successfully delivered
        uint16 avgCommunityRating;
        ///< Average donor rating * 100 (e.g., 425 = 4.25)
        bool hasKYBVerification;
        ///< Business verification status
        bool hasBusinessVerification;
    }
    ///< Additional business credential checks

    /// @notice ONCHAINID identity information for a user
    struct IdentityInfo {
        address identityContract;
        ///< ONCHAINID ERC734/735 contract address
        address kybClaimIssuer;
        ///< Address of KYB claim issuer
        uint64 kybClaimExpiresAt;
        ///< KYB claim expiration timestamp
        uint64 linkedAt;
        ///< When identity was linked to platform
        bool isVerified;
    }
    ///< Manual verification flag (admin override)

    // /// @notice Community access tier configuration
    // struct CommunityTier {
    //     uint256 minDonation;
    //     ///< Minimum donation to qualify for tier
    //     bool isPrivate;
    //     ///< True for exclusive, private communities
    //     bytes32 tierNameHash;
    // }

        
    /// @notice Community tier configuration
    struct CommunityTier {
        uint32 id;                    // Unique tier ID (1, 2, 3, ...)
        string name;                  // "Bronze", "Silver", "Gold", "Platinum"
        uint256 minDonation;          // Minimum donation to qualify (FR1.1.1)
        bool isPrivate;               // Public vs private community (FR1.1.2)
        string[] accessBenefits;      // Array of benefits/access descriptions
        bool isActive;                // Whether tier is currently active
        uint64 createdAt;             // When tier was created
    }
    
    /// @notice Donor's tier membership information
    struct DonorTierInfo {
        uint32 tierId;                // Current tier ID
        uint64 joinedAt;              // When donor joined this tier
        uint256 joinedWithDonation;   // Donation amount when joined
        bool hasAccess;               // Whether donor currently has access
    }
    
    ///< keccak256(tierName) for gas efficiency

    /// -----------------------------------------------------------------------
    /// Core Campaign Model
    /// -----------------------------------------------------------------------

    /// @notice Complete campaign data structure with nested mappings
    /// @dev Mappings inside structs are Diamond-compatible and gas efficient
    struct CampaignData {
        // Basic campaign info
        address creator;
        ///< Campaign creator's identity contract
        string title;
        ///< Campaign title
        string description;
        ///< Detailed campaign description
        string category;
        ///< Climate solution category
        string imageURI;
        ///< Campaign image/metadata URI
        uint256 minDonation;
        uint256 maxDonation;
        uint256 requiredDonationAmount;
        uint256 donationUnit;
        // Funding parameters
        uint256 goalAmount;
        ///< Total funding goal in smallest token units
        uint64 duration;
        ///< Campaign duration in seconds
        uint256 currentBalance;
        ///< Current donated amount
        CampaignState status;
        ///< Current campaign status

        // Timestamps
        uint64 deadline;
        ///< Funding deadline
        uint64 createdAt;
        ///< Campaign creation timestamp

        // Token configuration
        address erc20Token;
        ///< ERC20 token address (address(0) for native)

        // Counters for ID generation
        uint32 nextMilestoneId;
        uint32 nextTaskId;
        uint32 nextSpendingId;
        mapping(address => bool) institutionalDonors;
        ///< Which donors are institutional for this campaign
        uint256 institutionalDonationTotal;
        ///< Sum of all institutional donations
        uint256 institutionalDonorCount;
        ///< Count of unique institutional donors /// How many institutions donated to this campaign

        // Nested data structures
        mapping(uint32 => Milestone) milestones;
        ///< Milestone ID → Milestone
        mapping(uint32 => Task) tasks;
        ///< Task ID → Task
        mapping(uint32 => SpendingRecord) spending;
        ///< Spending ID → SpendingRecord
        mapping(address => uint256) donorBalances;
        ///< Donor → donation amount
        mapping(address => DAOMember) daoMembers;
        ///< Donor → DAO membership

        // Arrays for iteration
        address[] donors;
        ///< List of all donors

        // Counters for iteration
        uint32 milestoneCount;
        ///< Total milestones
        uint32 taskCount;
        ///< Total tasks
        uint32 spendingCount;

        address campaignAddress;
    }
    ///< Total spending records

    /// @notice Centralized storage layout for all diamond facets.
    /// @dev This struct defines the shared storage under EIP-2535.
    ///      Never modify the order of fields; only append to the bottom.
    struct AppStorage {

      
        uint32  nextTierId;                          // Next available tier ID
        uint32[]  activeTierIds;                     // List of active tier IDs
        
        // Donor tier tracking (FR1.1.3)
        mapping(address => DonorTierInfo) donorTierInfo;   // donor → tier info

        
        
        // Private community access lists
        mapping(uint32 => address[]) privateCommunityMembers;  // tierId → member list
        mapping(uint32 => mapping(address => bool)) isPrivateMember;  // tierId → donor → has access
        
        // Tier statistics
        mapping(uint32 => uint256) tierMemberCount;
        // ===============================================================
        //                        PLATFORM / GOVERNANCE
        // ===============================================================
        uint256 version;
        /// Storage layout version used for upgrades/migrations
        address admin;
        /// Platform admin or multisig controlling protocol-level config
        address governanceAddress;
        /// DAO governance module or governanceFacet controller
        address diamondOwner;
        /// Diamond ownership reference for internal permission checks

        // ===============================================================
        //                        ORACLE INTEGRATIONS
        // ===============================================================
        address locationOracleAddress;
        /// Geo-location verification oracle
        address aiOracleAddress;
        /// LLM-based scoring / AI oracle
        mapping(bytes32 => address) oracleProviders;
        /// serviceIdHash => oracle contract address

        
        // ===============================================================
        //                    CHAINLINK AUTOMATION / REGISTRY
        // ===============================================================
        address linkToken;
        /// LINK token used to fund Automation upkeeps
        address automationRegistrar;
        /// Chainlink Automation Registrar contract
        address automationRegistry;
        /// Chainlink Automation Registry contract
        address linkTreasury;
        /// Internal treasury wallet where LINK is stored for upkeeps
        uint256 defaultUpkeepFunding;
        /// Default amount of LINK to send for new upkeeps
        uint256 defaultUpkeepGasLimit;
        /// Gas limit configuration for Chainlink upkeep executions
        mapping(address => bool) campaignAutomationStatus;
        /// campaignAddress => is automation active

        // ===============================================================
        //                          CAMPAIGN DATA
        // ===============================================================
        uint256 campaignCount;
        /// Total number of campaigns created globally
        uint256 nextCampaignId;
        uint256 nextAutomationCheckId;
        mapping(uint256 => CampaignData) campaigns;
        /// campaignId => CampaignData struct
        mapping(address => uint256[]) campaignsByCreator;
        /// creatorAddress => list of campaignIds

        ///
        mapping(uint256 => address) campaignIdToAddress;
        mapping(address => uint256) campaignAddressToId;
        address[] deployedCampaigns;
        /// List of ALL deployed campaign instance addresses
        address campaignLogicImplementation;
        /// Base implementation used for cloning new campaign instances

        // ===============================================================
        //                    TREASURY / TOKEN MANAGEMENT
        // ===============================================================
        mapping(bytes32 => address) facetRegistry;
        /// facetNameHash => facetAddress for introspection / admin use
        address daoTokenAddress;
        /// Governance / DAO token contract address
        mapping(address => uint256) daoMemberVotingWeight;
        /// delegateAddress => voting power from DAO token

        // ===============================================================
        //                        IDENTITY / ONCHAINID
        // ===============================================================
        mapping(address => IdentityInfo) identities;
        /// wallet => identity metadata (KYB/KYC score, timestamps, etc.)
        mapping(address => address) userToIdentity;
        /// user wallet => ONCHAINID identity contract
        mapping(address => address) identityToUser;
        /// identity contract => user wallet
        address onchainIdRegistry;
        /// ONCHAINID registry contract
        mapping(address => bool) trustedClaimIssuer;
        /// whitelisted issuers allowed to sign KYB/KYC claims
        mapping(address => bytes32) userOnchainIds;
        /// user wallet => ONCHAINID UUID
        address identityFactory;
        /// Factory contract that deploys identity proxy contracts

        // Donor tracking across campaigns
    mapping(address => uint256) totalDonations;
    mapping(address => uint256) votingPower;
    mapping(address => uint32) donorTiers;

        // DAO voting
    mapping(bytes32 => Vote) votes;
    mapping(uint256 => mapping(uint32 => VotingResult)) votingResults;
    uint256 daoMemberCount;

     mapping(address => DAOMember) daoMembers;

        // ===============================================================
        //                      COMMUNITY / REPUTATION
        // ===============================================================
        mapping(uint32 => CommunityTier) communityTiers;
        /// tierId => tier configuration (constraints, perks, etc.)
        uint32 communityTierCount;
        /// Total number of community tiers
        mapping(address => CredibilityProfile) credibility;
        /// user => reputation metrics for platform trust scoring

        // ===============================================================
        //                    INSTITUTIONAL DONOR SYSTEM
        // ===============================================================
        mapping(address => bool) isInstitutionalDonor;
        /// True if wallet belongs to an institutional entity
        mapping(address => string) institutionalName;
        /// entity wallet => legal business name
        mapping(address => bytes32) institutionalId;
        /// entity wallet => hashed registration/LEI number
        mapping(address => uint256) totalInstitutionalDonations;
        /// total donations across all campaigns
        mapping(address => mapping(uint256 => uint256)) institutionalDonationsByCampaign;
        /// wallet => (campaignId => donationAmount)
        mapping(address => bool) requiresEnhancedReporting;
        /// Flag indicating stricter auditing requirement
        uint256 institutionalDonorCount;
        /// Count of onboarded institutional donors

        mapping(bytes32 => OracleRequest) oracleRequests;


        // ===============================================================
        //                        WITHDRAWAL FLOWS
        // ===============================================================
        mapping(bytes32 => WithdrawalRequest) withdrawals;
        /// withdrawalRequestId => WithdrawalRequest payload

        // ===============================================================
        //                     ACCESS CONTROL & OPERATORS
        // ===============================================================
        mapping(address => bool) operators;
        /// Protocol-approved operators allowed to manage certain flows

        // ===============================================================
        //                     OPERATIONAL SAFETY CONTROLS
        // ===============================================================
        mapping(address => bool) pausedCampaign;
    }
    /// creatorAddress => has paused operations across their campaigns

    ///< ONCHAINID identity factory address

    /// -----------------------------------------------------------------------
    /// Custom Errors
    /// -----------------------------------------------------------------------

    /// @notice Campaign does not exist
    error LibAS__CampaignDoesNotExist(uint256 campaignId);

    /// @notice Caller is not platform admin
    error LibAS__NotAdmin(address caller);

    /// @notice Caller is not authorized operator
    error LibAS__NotOperator(address caller);

    /// @notice Milestone does not exist in campaign
    error LibAS__InvalidMilestone(uint256 campaignId, uint32 milestoneId);

    /// @notice Identity already verified
    error LibAS__AlreadyVerified();

    /// @notice Zero address provided where not allowed
    error LibAS__ZeroAddress();

    /// -----------------------------------------------------------------------
    /// Storage Accessor
    /// -----------------------------------------------------------------------

    /// @notice Retrieve the AppStorage struct from the diamond storage slot
    /// @return s Reference to the AppStorage struct
    /// @dev Uses assembly for efficient storage slot access
    function diamondStorage() internal pure returns (AppStorage storage s) {
        bytes32 position = APP_STORAGE_POSITION;
        assembly {
            s.slot := position
        }
    }

    /// -----------------------------------------------------------------------
    /// Access Control Helpers
    /// -----------------------------------------------------------------------

    /// @notice Require that caller is platform admin
    /// @param s AppStorage reference
    /// @dev Reverts with LibAS__NotAdmin if check fails
    function requireAdmin(AppStorage storage s) internal view {
        if (msg.sender != s.admin) revert LibAS__NotAdmin(msg.sender);
    }

    /// @notice Require that caller is authorized operator
    /// @param s AppStorage reference
    /// @dev Reverts with LibAS__NotOperator if check fails
    function requireOperator(AppStorage storage s) internal view {
        if (!s.operators[msg.sender]) revert LibAS__NotOperator(msg.sender);
    }

    /// -----------------------------------------------------------------------
    /// Campaign Validation Helpers
    /// -----------------------------------------------------------------------

    /// @notice Check if a campaign exists
    /// @param s AppStorage reference
    /// @param campaignId Campaign identifier to check
    /// @return true if campaign exists, false otherwise
    /// @dev Campaign ID must be > 0 and creator must not be zero address
    function campaignExists(AppStorage storage s, uint256 campaignId) internal view returns (bool) {
        if (campaignId == 0) return false;
        CampaignData storage cd = s.campaigns[campaignId];
        return cd.creator != address(0);
    }

    /// @notice Require that a campaign exists, revert otherwise
    /// @param s AppStorage reference
    /// @param campaignId Campaign identifier to validate
    /// @dev Reverts with LibAS__CampaignDoesNotExist if campaign doesn't exist
    function mustExistCampaign(AppStorage storage s, uint256 campaignId) internal view {
        if (!campaignExists(s, campaignId)) revert LibAS__CampaignDoesNotExist(campaignId);
    }

    /// -----------------------------------------------------------------------
    /// Campaign Lifecycle Helpers
    /// -----------------------------------------------------------------------

    /// @notice Allocate a new campaign ID and initialize basic counters
    /// @param s AppStorage reference
    /// @param creator Campaign creator address
    /// @return campaignId Newly allocated campaign identifier
    /// @dev Initializes counters, sets initial state to Draft, updates creator index
    /// @dev Reverts with LibAS__ZeroAddress if creator is zero address
    function allocateCampaignId(AppStorage storage s, address creator) internal returns (uint256 campaignId) {
        if (creator == address(0)) revert LibAS__ZeroAddress();

        s.campaignCount += 1;
        campaignId = s.campaignCount;
        CampaignData storage cd = s.campaigns[campaignId];

        cd.creator = creator;
        cd.createdAt = uint64(block.timestamp);
        cd.status = CampaignState.Draft;
        cd.nextMilestoneId = 1;
        cd.nextTaskId = 1;
        cd.nextSpendingId = 1;

        // Register in creator index
        s.campaignsByCreator[creator].push(campaignId);
    }

    /// -----------------------------------------------------------------------
    /// Withdrawal Helpers
    /// -----------------------------------------------------------------------

    /// @notice Compute unique identifier for withdrawal request
    /// @param / *s */ AppStorage reference (unused, kept for interface consistency)
    /// @param campaignId Source campaign ID
    /// @param milestoneId Source milestone ID
    /// @param requester Withdrawal requester address
    /// @param requestedAt Request timestamp
    /// @return withdrawalId Unique bytes32 identifier for withdrawal request
    /// @dev Uses keccak256 over concatenated parameters
    function withdrawalRequestId(
        AppStorage storage, /* s */
        uint256 campaignId,
        uint32 milestoneId,
        address requester,
        uint64 requestedAt
    ) internal pure returns (bytes32) {
        return keccak256(abi.encode(campaignId, milestoneId, requester, requestedAt));
    }

    /// -----------------------------------------------------------------------
    /// Developer Notes
    /// -----------------------------------------------------------------------

    /// @notice Important storage layout guidelines for maintainers
    /// @dev Storage Layout Rules:
    ///      1. APPEND-ONLY: Always add new fields to END of AppStorage struct
    ///      2. NO REORDERING: Never reorder existing struct fields
    ///      3. MAPPINGS OK: Mappings inside structs are Diamond-compatible
    ///      4. PACKING: Use smallest integer types possible (uint32, uint64, etc.)
    ///      5. VERSIONING: Bump APP_STORAGE_POSITION on incompatible changes
    ///      6. MIGRATION: Plan state migration for breaking changes
    ///
    /// @dev Current Optimizations:
    ///      - Timestamps: uint64 (good until year 292,277,026,596)
    ///      - IDs: uint32 (supports 4.2B+ items per campaign)
    ///      - Percentages: uint32 with 2-decimal precision (10000 = 100%)
    ///      - Coordinates: int32 scaled by 1e6 (7 decimal places precision)
    ///
    /// @dev When adding new features:
    ///      1. Add to END of AppStorage
    ///      2. Consider gas implications of new mappings
    ///      3. Add helper functions in this library
    ///      4. Update version if breaking change needed
}
