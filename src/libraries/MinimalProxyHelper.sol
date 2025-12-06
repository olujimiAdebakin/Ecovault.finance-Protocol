// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;
import "lib/openzeppelin-contracts/contracts/proxy/Clones.sol";

/**
 * @title MinimalProxyHelper
 * @notice Provides a static function to deploy EIP-1167 minimal proxy contracts
 * with immediate initialization, which is highly gas-efficient for mass deployment.
 */
library MinimalProxyHelper {
    /**
     * @notice Deploys a new minimal proxy (clone) that delegates all calls to the implementation.
     * @param _implementation The address of the logic contract to clone.
     * @param _data The calldata for the function to call on the proxy immediately after deployment (e.g., initialize).
     * @return proxyAddress The address of the newly deployed minimal proxy contract.
     */
    function clone(address _implementation, bytes memory _data) internal returns (address proxyAddress) {
        // The EIP-1167 runtime bytecode is:
        // 36: CALLDATASIZE (push 0x20, size 1)
        // 3d: RETURNDATASIZE (push 0x20, size 1)
        // 3d: RETURNDATASIZE (push 0x20, size 1)
        // 37: CALLDATACOPY (copies calldata to memory)
        // 3d: RETURNDATASIZE (push 0x20, size 1)
        // 3d: RETURNDATASIZE (push 0x20, size 1)
        // 3d: RETURNDATASIZE (push 0x20, size 1)
        // 36: CALLDATASIZE (push 0x20, size 1)
        // 3d: RETURNDATASIZE (push 0x20, size 1)
        // 73<addr>: PUSH20 <implementation address> (push 0x73, size 21)
        // 5a: GAS (push 0x5a, size 1)
        // f4: DELEGATECALL (call implementation)
        // 3d: RETURNDATASIZE (push 0x20, size 1)
        // 82: DUP3 (push 0x82, size 1)
        // 80: DUP1 (push 0x80, size 1)
        // 3e: RETURNDATACOPY (copy return data to memory)
        // 90: SWAP1 (swap stack elements)
        // 3d: RETURNDATASIZE (push 0x20, size 1)
        // 91: SWAP2 (swap stack elements)
        // 602b: PUSH1 0x2b (push 0x60, size 2)
        // 57: JUMPI (jump if not zero)
        // fd: REVERT (revert if failed)
        // 5b: JUMPDEST (jump destination)
        // f3: RETURN (return data)

        bytes20 implementationBytes = bytes20(_implementation);
        bytes memory creationCode = abi.encodePacked(
            hex"3d602d8060093d393d81f3363d3d373d3d3d363d73", // Init code prefix
            implementationBytes, // The 20-byte implementation address
            hex"5af43d82803e903d91602b57fd5bf3" // Init code suffix
        );

        assembly {
            // Deploy the minimal proxy contract
            proxyAddress := create(0, add(creationCode, 0x20), mload(creationCode))
        }

        // Check for deployment success
        require(proxyAddress != address(0), "MinimalProxyHelper: CLONE_FAILED");

        // Immediately call the initialization function on the new proxy contract
        // (bool success, bytes memory returnData) = proxyAddress.call(_data);

        // If the initialization call fails, we revert with the reason from the proxy
        (bool success, ) = proxyAddress.call(_data);
if (!success) {
    assembly {
        let size := returndatasize()
        returndatacopy(0, 0, size)
        revert(0, size)
    }
}


        
      
    }

        /**
     * @notice Deploy a minimal proxy clone deterministically using CREATE2.
     * @param implementation The address of the contract to clone.
     * @param initData Calldata to call on the clone after deployment (usually initialize).
     * @param salt A salt to create a deterministic address.
     * @return instance The address of the deployed clone.
     */
    function cloneDeterministic(
        address implementation,
        bytes memory initData,
        bytes32 salt
    ) internal returns (address instance) {
        instance = Clones.cloneDeterministic(implementation, salt);
        
        // Call initialization function
        (bool success, bytes memory returnData) = instance.call(initData);
        require(success, _getRevertMsg(returnData));
    }

    /// @dev Extract revert message from failed call return data
    function _getRevertMsg(bytes memory returnData) private pure returns (string memory) {
        // If return data length < 68, then the transaction failed silently (without a message)
        if (returnData.length < 68) return "CloneFactory: Initialization failed";

        assembly {
            // Slice the sighash.
            returnData := add(returnData, 0x04)
        }
        return abi.decode(returnData, (string));
    }

    function computeAddress(address implementation, bytes32 salt) internal view returns (address predicted) {
    bytes20 targetBytes = bytes20(implementation);
    bytes32 codeHash = keccak256(
        abi.encodePacked(
            hex"3d602d80600a3d3981f3",
            hex"363d3d373d3d3d363d73",
            targetBytes,
            hex"5af43d82803e903d91602b57fd5bf3"
        )
    );

    predicted = address(uint160(uint256(
        keccak256(
            abi.encodePacked(
                bytes1(0xff),
                address(this),  // deployer address
                salt,
                codeHash
            )
        )
    )));
}

}
