// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {LibAppStorage} from "../libraries/LibAppStorage.sol";

error NotOwner();

contract OwnershipFacet {
    modifier onlyOwner() {
        LibAppStorage.AppStorage storage s = LibAppStorage.diamondStorage();
        if (msg.sender != s.diamondOwner) {
            revert NotOwner();
        }
        _;
    }
}
