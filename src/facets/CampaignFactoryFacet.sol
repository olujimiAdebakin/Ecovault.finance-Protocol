// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {LibAppStorage} from "../libraries/LibAppStorage.sol";
import {LibDiamondModifiers} from "../libraries/LibDiamondModifiers.sol";
import {ICampaignInstance} from "../interfaces/ICampaignInstance.sol";
import {IIdentityFacet} from "../interfaces/IIdentityFacet.sol";
import {MinimalProxyHelper} from "../libraries/MinimalProxyHelper.sol";
import {OwnershipFacet} from "./OwnershipFacet.sol";
import {IERC20} from "lib/openzeppelin-contracts/contracts/interfaces/IERC20.sol";
import {IERC20Metadata} from "lib/openzeppelin-contracts/contracts/interfaces/IERC20Metadata.sol";

/**
 * @title CampaignFactoryFacet
 * @notice Handles the creation of new, dedicated CampaignInstance contracts using EIP-1167 minimal proxies.
 * @dev Implements the factory pattern for campaign deployment with KYB verification and proper initialization.
 *      Uses CREATE2 for deterministic addresses when possible.
 */
contract CampaignFactoryFacet is OwnershipFacet{
    // --- IMPORT MODIFIERS ---
    using LibDiamondModifiers for *;

    uint256 private constant KYB_EXPIRY_PERIOD = 30 days;

    // ============ ERRORS ============
    error Factory_NotKYBVerified();
    error Factory_ZeroGoal();
    error Factory_InvalidDuration();
    error Factory_InvalidToken();
    error Factory_ImplementationNotSet();
    error Factory_InvalidTitle();
    error Factory_CampaignAlreadyInitialized();
    error Factory_ProxyDeploymentFailed();
    error Factory_InitializationFailed();
    error Factory_InvalidImplementation();
    error Factory_InvalidCampaignAddress();
error Factory_InstanceInitializationFailed();
error Factory_KYBExpired();
error Factory_NoIdentityContract();
error Factory_TokenNotContract();
error Factory_TokenNotERC20();
error Factory_NotERC20();
error Factory_NotContract();


    // ============ EVENTS ============
    event CampaignCreated(
        uint256 indexed campaignId,
        address indexed campaignAddress,
        address indexed creator,
        string title,
        string description,
        uint256 goalAmount,
        address token,
        uint64 duration
    );

    event CampaignImplementationUpdated(
        address indexed oldImplementation, address indexed newImplementation, address indexed updater
    );

    event CampaignDeploymentFailed(uint256 campaignId, address creator, string reason);

    // ============ SETUP FUNCTIONS ============

    /**
     * @notice Sets the address of the CampaignInstance implementation (blueprint) used for cloning.
     * @dev Must be called by the Diamond owner/admin before creating any campaigns.
     *      Implements a two-step update pattern for safety.
     * @param newImplementation The address of the deployed CampaignInstance logic contract.
     */
    function setCampaignImplementation(address newImplementation) external onlyOwner {
        LibAppStorage.AppStorage storage ds = LibAppStorage.diamondStorage();

        if (newImplementation == address(0)) {
            revert Factory_InvalidToken();
        }

        // Check that the new implementation is a contract
        uint256 size;
        assembly {
            size := extcodesize(newImplementation)
        }
        if (size == 0) {
            revert Factory_ImplementationNotSet();
        }

        address oldImplementation = ds.campaignLogicImplementation;
        ds.campaignLogicImplementation = newImplementation;

        emit CampaignImplementationUpdated(oldImplementation, newImplementation, msg.sender);
    }

    // ============ CORE FUNCTIONS ============

    /**
     * @notice Deploys a new CampaignInstance contract as an EIP-1167 clone and registers it.
     * @dev Implements proper input validation, KYB verification, and atomic deployment.
     *      Uses minimal proxy pattern for gas efficiency and CREATE2 for deterministic addresses.
     * @param title The title of the campaign (must be non-empty).
     * @param description The description of the campaign.
     * @param goalAmount The target amount of tokens to raise (must be > 0).
     * @param token The address of the ERC20 token to accept (address(0) for native token).
     * @param duration The duration of the campaign in seconds (must be > 0).
     * @return campaignAddress The address of the newly deployed campaign contract.
     * @return campaignId The unique ID assigned to the campaign.
     */
    function createNewCampaign(string calldata title,  string calldata description, uint256 goalAmount, address token, uint64 duration)
        external
        returns (address campaignAddress, uint256 campaignId)
    {
        LibAppStorage.AppStorage storage ds = LibAppStorage.diamondStorage();

        // --- INPUT VALIDATION ---
        _validateCampaignParameters(title, goalAmount, token, duration);

        address implementation = ds.campaignLogicImplementation;
        if (implementation == address(0)) {
            revert Factory_ImplementationNotSet();
        }

        // --- SECURITY CHECK: IDENTITY VERIFICATION (KYB) ---
        IIdentityFacet identityFacet = IIdentityFacet(address(this));
        // (bool isKYBVerified,,) = identityFacet.isKYBVerified(msg.sender);
        // if (!isKYBVerified) {
        //     revert Factory_NotKYBVerified();
        // }

        // Check if user has an identity contract deployed
        (
    address identityContract
    ,
    ,
    ,
    ,
    ,
    ,
    ,
    ,
) = identityFacet.getIdentityStatus(msg.sender);

        if (identityContract == address(0)) {
            revert Factory_NoIdentityContract();
        }

        // Check if identity is KYB verified
        (bool isKYBVerified, uint256 verifiedAt,) = identityFacet.isKYBVerified(msg.sender);
        if (!isKYBVerified) {
            revert Factory_NotKYBVerified();
        }

        if (verifiedAt + KYB_EXPIRY_PERIOD < block.timestamp) {
            revert Factory_KYBExpired();
        }

        // --- ALLOCATE UNIQUE CAMPAIGN ID ---
        campaignId = LibAppStorage.allocateCampaignId(ds, msg.sender);

        // --- DEPLOY CAMPAIGN INSTANCE ---
        campaignAddress = _deployCampaignInstance(
            implementation,
            campaignId,
            address(this), // Diamond address
            token
        );

        if (campaignAddress == address(0)) {
            emit CampaignDeploymentFailed(campaignId, msg.sender, "Proxy deployment failed");
            revert Factory_ProxyDeploymentFailed();
        }

        // --- INITIALIZE CAMPAIGN DATA ---
        // _initializeCampaignData(campaignId, msg.sender, campaignAddress, title, goalAmount, token, duration);

          _initializeCampaignInstance(
        campaignAddress,
        campaignId,
        title,
        description,
        goalAmount,
        token,
        duration,
        msg.sender
    );

        _registerCampaignInDiamond(
        campaignId,
        msg.sender,
        campaignAddress,
        title,
        description,
        goalAmount,
        token,
        duration
    );

        // --- REGISTER CAMPAIGN ---
        ds.deployedCampaigns.push(campaignAddress);
        ds.campaignIdToAddress[campaignId] = campaignAddress;
        ds.campaignAddressToId[campaignAddress] = campaignId;

        emit CampaignCreated(campaignId, campaignAddress, msg.sender, title, description, goalAmount, token, duration);

        return (campaignAddress, campaignId);
    }

    /**
     * @notice Computes the deterministic address for a campaign before deployment.
     * @notice Know address before deploying - Can share/promote campaign URL immediately
     * @dev Useful for frontend integration and address pre-computation.
     * @param creator The address of the campaign creator.
     * @param salt Additional salt for CREATE2 deployment.
     * @return The pre-computed address of the campaign.
     */
    function computeCampaignAddress(address creator, bytes32 salt) external view returns (address) {
        LibAppStorage.AppStorage storage ds = LibAppStorage.diamondStorage();
        address implementation = ds.campaignLogicImplementation;

        if (implementation == address(0)) {
            revert Factory_ImplementationNotSet();
        }

        return
            MinimalProxyHelper.computeAddress(implementation, keccak256(abi.encodePacked(creator, salt, block.chainid)));
    }

    // ============ VIEW FUNCTIONS ============

    /**
     * @notice Returns the list of all campaign addresses deployed by this factory.
     * @return campaigns An array of campaign contract addresses.
     */
    function getAllCampaigns() external view returns (address[] memory campaigns) {
        LibAppStorage.AppStorage storage ds = LibAppStorage.diamondStorage();
        return ds.deployedCampaigns;
    }

    /**
     * @notice Gets campaign address by ID.
     * @param campaignId The ID of the campaign.
     * @return The address of the campaign contract.
     */
    function getCampaignAddress(uint256 campaignId) external view returns (address) {
        LibAppStorage.AppStorage storage ds = LibAppStorage.diamondStorage();
        return ds.campaignIdToAddress[campaignId];
    }

    /**
     * @notice Gets campaign ID by address.
     * @param campaignAddress The address of the campaign contract.
     * @return The ID of the campaign.
     */
    function getCampaignId(address campaignAddress) external view returns (uint256) {
        LibAppStorage.AppStorage storage ds = LibAppStorage.diamondStorage();
        return ds.campaignAddressToId[campaignAddress];
    }

    /**
     * @notice Gets the address of the contract used as the blueprint for new campaigns.
     * @return The address of the CampaignInstance implementation contract.
     */
    function getCampaignImplementation() external view returns (address) {
        LibAppStorage.AppStorage storage ds = LibAppStorage.diamondStorage();
        return ds.campaignLogicImplementation;
    }

    /**
     * @notice Gets the total number of deployed campaigns.
     * @return The count of deployed campaigns.
     */
    function getCampaignCount() external view returns (uint256) {
        LibAppStorage.AppStorage storage ds = LibAppStorage.diamondStorage();
        return ds.deployedCampaigns.length;
    }

    // ============ INTERNAL FUNCTIONS ============

    /**
     * @dev Validates campaign creation parameters.
     */
    function _validateCampaignParameters(string calldata title, uint256 goalAmount, address token, uint64 duration)
        internal
        view
    {
        // Check for empty title
        bytes memory titleBytes = bytes(title);
        if (titleBytes.length == 0) {
            revert Factory_InvalidTitle();
        }

        // Validate goal amount
        if (goalAmount == 0) {
            revert Factory_ZeroGoal();
        }

        // Validate duration (minimum 1 day = 86400 seconds)
        if (duration < 86400) {
            revert Factory_InvalidDuration();
        }

        // Check that token is not the zero address
        if (token == address(0)) {
            revert Factory_InvalidToken();
        }

        if (token != address(0)) {
        // Contract existence
        if (token.code.length == 0) {
        revert Factory_NotContract();
    }
    
    // ERC20 interface check
    try IERC20(token).balanceOf(address(this)) returns (uint256) {
        // Optional: Also check decimals() for better validation
        try IERC20Metadata(token).decimals() returns (uint8) {
            // Token looks valid
        } catch {
            revert Factory_NotERC20();
        }
    } catch {
        revert Factory_NotERC20();
    }
}
    }
/**
 * @dev Deploys a CampaignInstance using minimal proxy pattern.
 * @notice Creates cheap, deterministic campaign clone with initialization.
 * @param implementation Campaign logic contract address (template).
 * @param campaignId Unique ID for this campaign.
 * @param diamondAddress Diamond proxy address for storage access.
 * @param token ERC20 token address (or address(0) for native).
 * @return campaignAddress The deployed campaign clone address.
 * @dev Uses deterministic salt: hash(campaignId, diamondAddress, token, chainId).
 *      Ensures same inputs → same address across all chains.
 *      Gas efficient: ~50k gas vs 200k+ for full contract deployment.
 */
    function _deployCampaignInstance(address implementation, uint256 campaignId, address diamondAddress, address token)
        internal
        returns (address)
    {
        // Prepare initialization data
        bytes memory initializationData =
            abi.encodeWithSelector(ICampaignInstance.initializeCampaign.selector, campaignId, diamondAddress, token);

        // Generate salt for deterministic deployment
        bytes32 salt = keccak256(abi.encodePacked(campaignId, diamondAddress, token, block.chainid));

        // Deploy minimal proxy
        address campaignAddress = MinimalProxyHelper.cloneDeterministic(implementation, initializationData, salt);

        return campaignAddress;
    }

    /**
     * @notice 
 * @dev Initializes the CampaignInstance with actual campaign data.
 * @param campaignAddress The address of the deployed CampaignInstance
 * @param campaignId The unique campaign ID
 * @param title Campaign title
 * @param goalAmount Funding goal
 * @param token ERC20 token address (address(0) for native)
 * @param duration Campaign duration in seconds
 * @param creator Campaign creator address
 */
function _initializeCampaignInstance(
    address campaignAddress,
    uint256 campaignId,
    string calldata title,
     string calldata description,
    uint256 goalAmount,
    address token,
    uint64 duration,
    address creator
) internal {
    // Verify the contract exists
    if (campaignAddress == address(0)) {
        revert Factory_InvalidCampaignAddress();
    }
    
    // Check contract code size
    uint256 codeSize;
    assembly {
        codeSize := extcodesize(campaignAddress)
    }
    if (codeSize == 0) {
        revert Factory_InvalidCampaignAddress();
    }
    
    // Initialize the CampaignInstance with its data
    ICampaignInstance instance = ICampaignInstance(campaignAddress);
    
    // This call stores ACTUAL campaign data in the CampaignInstance contract
instance.initializeCampaign(
    creator,          // address _creator
    campaignId,       // uint256 _campaignId
    address(this),    // address _diamondAddress
    title,            // string calldata _title
    description,      // string calldata _description - missing in your current call
    goalAmount,       // uint256 _goalAmount
    token,            // address _token
    duration          // uint64 _duration
);
}

    /**
     * @dev Initializes campaign data in storage.
     */
    function _registerCampaignInDiamond(
        uint256 campaignId,
        address creator,
        address campaignAddress,
        string calldata title,
        string calldata description,
        uint256 goalAmount,
        address token,
        uint64 duration
    ) internal {
        LibAppStorage.AppStorage storage ds = LibAppStorage.diamondStorage();
        LibAppStorage.CampaignData storage campaign = ds.campaigns[campaignId];

        // Ensure campaign is not already initialized
        if (campaign.creator != address(0)) {
            revert Factory_CampaignAlreadyInitialized();
        }

        // Initialize campaign data
        campaign.creator = creator;
        campaign.campaignAddress = campaignAddress;
        campaign.title = title;
        campaign.goalAmount = goalAmount;
        campaign.description = description;
        campaign.erc20Token = token;
        campaign.duration = duration;
        campaign.deadline = uint64(block.timestamp + duration);
        campaign.status = LibAppStorage.CampaignState.Active;
        campaign.createdAt = uint64(block.timestamp);

        // Initialize milestone tracking
        campaign.nextMilestoneId = 1;
    }
}
