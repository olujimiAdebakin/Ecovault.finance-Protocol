// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {LibAppStorage} from "../libraries/LibAppStorage.sol";

// Define the custom errors to be used
error AutomationFacet_UpkeepCheckFailed();
error AutomationFacet_UpkeepNotNeeded();
error AutomationFacet_InvalidCampaignId();

contract AutomationFacet {
    // Standard Diamond Storage Access
    using LibAppStorage for LibAppStorage.AppStorage;

    // --- Events ---
    event CampaignFinalized(uint256 indexed campaignId, LibAppStorage.CampaignState newStatus);

    // --- Chainlink Automation Logic (US19) ---

    /**
     * @notice Checks for the next campaign that has passed its deadline and is still Active.
     * @dev Called off-chain by Chainlink Automation. Optimized to check a single, tracked ID.
     * @param checkData Arbitrary data (unused).
     * @return upkeepNeeded True if there's a campaign to finalize.
     * @return performData The ID of the next campaign to finalize.
     */
    function checkUpkeep(bytes calldata checkData)
        external
        view
        returns (bool upkeepNeeded, bytes memory performData)
    {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        uint256 campaignId = s.nextAutomationCheckId;

        // Check if there are any campaigns left to check
        if (campaignId >= s.nextCampaignId) {
            // All active campaigns have been checked or finalized.
            return (false, bytes(""));
        }

        LibAppStorage.CampaignData storage campaign = s.campaigns[campaignId];

        // 1. Check if the campaign is Active
        if (campaign.status != LibAppStorage.CampaignState.Active) {
            // If not active, but the ID is less than nextCampaignId, we still return false.
            // The ID will be incremented in performUpkeep to skip this one.
            return (false, abi.encode(campaignId)); // Returning the ID allows performUpkeep to just increment
        }

        // 2. Check if the deadline has passed
        upkeepNeeded = (block.timestamp >= campaign.deadline);

        if (upkeepNeeded) {
            // Encode the ID of the campaign to finalize
            performData = abi.encode(campaignId);
        } else {
            // If the deadline is not met, return false, but keep the current ID for the next check.
            performData = bytes("");
        }

        return (upkeepNeeded, performData);
    }

    /**
     * @notice Finalizes the campaign status (Successful or Failed) after its deadline has passed.
     * @dev Called on-chain by Chainlink Automation when upkeep is needed.
     * Updates the automation pointer for the next check.
     * @param performData The Campaign ID to finalize, received from checkUpkeep.
     */
    function performUpkeep(bytes calldata performData) external {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();

        // Security: While Chainlink is the economic barrier, we can add a basic sender check
        // if a specific Upkeep Keeper address is known and stored in AppStorage.
        // For now, we rely on the external caller providing the correct ID.

        // Decode the ID passed from checkUpkeep
        (uint256 campaignId) = abi.decode(performData, (uint256));

        // Check if the ID is valid
        if (campaignId == 0 || campaignId >= s.nextCampaignId) {
            revert AutomationFacet_InvalidCampaignId();
        }

        LibAppStorage.CampaignData storage campaign = s.campaigns[campaignId];

        // Security check: Must be Active and deadline must be met.
        if (campaign.status != LibAppStorage.CampaignState.Active) {
            // Even if the status is not active, we must advance the pointer to avoid checking it forever.
            s.nextAutomationCheckId = campaignId + 1;
            revert AutomationFacet_UpkeepNotNeeded();
        }

        if (block.timestamp < campaign.deadline) {
            revert AutomationFacet_UpkeepNotNeeded();
        }

        // --- Finalization Logic ---

        LibAppStorage.CampaignState newStatus;

        if (campaign.currentBalance >= campaign.goalAmount) {
            newStatus = LibAppStorage.CampaignState.Successful;
        } else {
            // Note: If Failed, funds are usually eligible for refund/withdrawal by donors.
            newStatus = LibAppStorage.CampaignState.Failed;
        }

        campaign.status = newStatus;

        // --- Update Automation Pointer (Crucial for Gas Efficiency) ---
        // Move the pointer to the next ID to check in the future.
        s.nextAutomationCheckId = campaignId + 1;

        emit CampaignFinalized(campaignId, newStatus);
    }
}
