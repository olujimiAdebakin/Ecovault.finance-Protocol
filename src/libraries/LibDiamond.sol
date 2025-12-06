// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {IDiamondCut} from "../interfaces/IDiamondCut.sol";

library LibDiamond {
    bytes32 internal constant DIAMOND_STORAGE_POSITION = keccak256("diamond.standard.ecofundme.storage");

    struct FacetAddressAndPosition {
        address facetAddress;
        uint96 functionSelectorPosition;
    }

    struct FacetFunctionSelectors {
        bytes4[] functionSelectors;
        uint16 facetAddressPosition;
    }

    // Facet struct from your loupe interface
    // struct Facet {
    //     address facetAddress;
    //     bytes4[] functionSelectors;
    // }

    struct DiamondStorage {
        // function selector => facet address and selector position in facetFunctionSelectors.functionSelectors array
        mapping(bytes4 => FacetAddressAndPosition) selectorToFacetAndPosition;
        // facet address => function selectors struct
        mapping(address => FacetFunctionSelectors) facetFunctionSelectors;
        // facet address => position in facetAddresses array
        mapping(address => uint96) facetAddressPosition;
        // array of facet addresses
        address[] facetAddresses;
        // owner of the contract
        address contractOwner;
        // supported interfaces
        mapping(bytes4 => bool) supportedInterfaces;
    }

    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);
    event DiamondCut(IDiamondCut.FacetCut[] _diamondCut, address _init, bytes _calldata);

    function diamondStorage() internal pure returns (DiamondStorage storage ds) {
        bytes32 position = DIAMOND_STORAGE_POSITION;
        assembly {
            ds.slot := position
        }
    }

    // Ownership management
    function setContractOwner(address _newOwner) internal {
        DiamondStorage storage ds = diamondStorage();
        address previousOwner = ds.contractOwner;
        ds.contractOwner = _newOwner;
        emit OwnershipTransferred(previousOwner, _newOwner);
    }

    function contractOwner() internal view returns (address) {
        return diamondStorage().contractOwner;
    }

    function enforceIsContractOwner() internal view {
        require(msg.sender == diamondStorage().contractOwner, "LibDiamond: Must be contract owner");
    }

    // Diamond Cut - add/replace/remove functions
    function diamondCut(IDiamondCut.FacetCut[] memory _diamondCut, address _init, bytes memory _calldata) internal {
        for (uint256 facetIndex; facetIndex < _diamondCut.length; facetIndex++) {
            IDiamondCut.FacetCutAction action = _diamondCut[facetIndex].action;
            address facetAddress = _diamondCut[facetIndex].facetAddress;
            bytes4[] memory functionSelectors = _diamondCut[facetIndex].functionSelectors;
            require(functionSelectors.length > 0, "LibDiamond: No selectors in facet to cut");

            if (action == IDiamondCut.FacetCutAction.Add) {
                addFunctions(facetAddress, functionSelectors);
            } else if (action == IDiamondCut.FacetCutAction.Replace) {
                replaceFunctions(facetAddress, functionSelectors);
            } else if (action == IDiamondCut.FacetCutAction.Remove) {
                removeFunctions(facetAddress, functionSelectors);
            } else {
                revert("LibDiamond: Incorrect FacetCutAction");
            }
        }
        emit DiamondCut(_diamondCut, _init, _calldata);
        initializeDiamondCut(_init, _calldata);
    }

    function addFunctions(address _facetAddress, bytes4[] memory _functionSelectors) internal {
        require(_facetAddress != address(0), "LibDiamond: Add facet can't be address(0)");
        DiamondStorage storage ds = diamondStorage();

        uint96 selectorPosition = uint96(ds.facetFunctionSelectors[_facetAddress].functionSelectors.length);

        if (selectorPosition == 0) {
            addFacetAddress(ds, _facetAddress);
        }

        for (uint256 i; i < _functionSelectors.length; i++) {
            bytes4 selector = _functionSelectors[i];
            address oldFacet = ds.selectorToFacetAndPosition[selector].facetAddress;
            require(oldFacet == address(0), "LibDiamond: Function already exists");
            ds.facetFunctionSelectors[_facetAddress].functionSelectors.push(selector);
            ds.selectorToFacetAndPosition[selector] = FacetAddressAndPosition(_facetAddress, selectorPosition);
            selectorPosition++;
        }
    }

    function replaceFunctions(address _facetAddress, bytes4[] memory _functionSelectors) internal {
        require(_facetAddress != address(0), "LibDiamond: Replace facet can't be address(0)");
        DiamondStorage storage ds = diamondStorage();

        uint96 selectorPosition = uint96(ds.facetFunctionSelectors[_facetAddress].functionSelectors.length);

        if (selectorPosition == 0) {
            addFacetAddress(ds, _facetAddress);
        }

        for (uint256 i; i < _functionSelectors.length; i++) {
            bytes4 selector = _functionSelectors[i];
            address oldFacet = ds.selectorToFacetAndPosition[selector].facetAddress;
            require(oldFacet != _facetAddress, "LibDiamond: Can't replace function with same function");
            removeFunction(ds, oldFacet, selector);
            ds.facetFunctionSelectors[_facetAddress].functionSelectors.push(selector);
            ds.selectorToFacetAndPosition[selector] = FacetAddressAndPosition(_facetAddress, selectorPosition);
            selectorPosition++;
        }
    }

    function removeFunctions(address _facetAddress, bytes4[] memory _functionSelectors) internal {
        require(_facetAddress == address(0), "LibDiamond: Remove facet address must be address(0)");
        DiamondStorage storage ds = diamondStorage();

        for (uint256 i; i < _functionSelectors.length; i++) {
            bytes4 selector = _functionSelectors[i];
            address oldFacet = ds.selectorToFacetAndPosition[selector].facetAddress;
            removeFunction(ds, oldFacet, selector);
        }
    }

    function addFacetAddress(DiamondStorage storage ds, address _facetAddress) internal {
        ds.facetAddressPosition[_facetAddress] = uint96(ds.facetAddresses.length);
        ds.facetAddresses.push(_facetAddress);
    }

    function removeFunction(DiamondStorage storage ds, address _facetAddress, bytes4 _selector) internal {
        require(_facetAddress != address(0), "LibDiamond: Function does not exist");
        // Remove selector from facetFunctionSelectors
        uint96 selectorPosition = ds.selectorToFacetAndPosition[_selector].functionSelectorPosition;
        uint256 lastSelectorPosition = ds.facetFunctionSelectors[_facetAddress].functionSelectors.length - 1;

        if (selectorPosition != lastSelectorPosition) {
            bytes4 lastSelector = ds.facetFunctionSelectors[_facetAddress].functionSelectors[lastSelectorPosition];
            ds.facetFunctionSelectors[_facetAddress].functionSelectors[selectorPosition] = lastSelector;
            ds.selectorToFacetAndPosition[lastSelector].functionSelectorPosition = selectorPosition;
        }

        ds.facetFunctionSelectors[_facetAddress].functionSelectors.pop();
        delete ds.selectorToFacetAndPosition[_selector];

        // Remove facet address if no more selectors
        if (ds.facetFunctionSelectors[_facetAddress].functionSelectors.length == 0) {
            uint96 lastFacetPosition = uint96(ds.facetAddresses.length - 1);
            uint96 facetPosition = ds.facetAddressPosition[_facetAddress];

            if (facetPosition != lastFacetPosition) {
                address lastFacetAddress = ds.facetAddresses[lastFacetPosition];
                ds.facetAddresses[facetPosition] = lastFacetAddress;
                ds.facetAddressPosition[lastFacetAddress] = facetPosition;
                // also update the facetFunctionSelectors struct's position if you rely on it elsewhere
                ds.facetFunctionSelectors[lastFacetAddress].facetAddressPosition = uint16(facetPosition);
            }

            ds.facetAddresses.pop();
            delete ds.facetAddressPosition[_facetAddress];
            delete ds.facetFunctionSelectors[_facetAddress];
        }
    }

    function initializeDiamondCut(address _init, bytes memory _calldata) internal {
        if (_init == address(0)) {
            require(_calldata.length == 0, "LibDiamond: _init is address(0) but calldata is not empty");
            return;
        }
        require(isContract(_init), "LibDiamond: _init address is not a contract");

        (bool success, bytes memory error) = _init.delegatecall(_calldata);
        require(success, string(error));
    }

    function isContract(address _addr) internal view returns (bool) {
        uint256 size;
        assembly {
            size := extcodesize(_addr)
        }
        return size > 0;
    }
}
