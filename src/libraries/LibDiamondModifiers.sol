// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {LibAppStorage} from "./LibAppStorage.sol";

/**
 * @title LibDiamondModifiers
 * @notice Provides commonly used access control logic, such as onlyOwner, for Diamond facets.
 * These functions use the Diamond's shared storage to check state variables like 'diamondOwner'.
 */
library LibDiamondModifiers {
    // --- ERROR CODES ---
    error Modifiers_NotOwner();

    /**
     * @notice Ensures that the function caller is the designated owner of the Diamond.
     */
    modifier onlyOwner() {
        if (msg.sender != LibAppStorage.diamondStorage().diamondOwner) {
            revert Modifiers_NotOwner();
        }
        _;
    }
}
