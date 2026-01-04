// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";

import {SpoonAgentRegistry} from "../src/SpoonAgentRegistry.sol";

contract DeployAgentRegistry is Script {
    function run() external {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(privateKey);

        SpoonAgentRegistry registry = new SpoonAgentRegistry();

        vm.stopBroadcast();
        console.log("agentRegistry", address(registry));
    }
}

