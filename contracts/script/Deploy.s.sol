// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";

import {SpoonIdentityRegistry} from "../src/SpoonIdentityRegistry.sol";
import {SpoonReputationRegistry} from "../src/SpoonReputationRegistry.sol";
import {SpoonValidationRegistry} from "../src/SpoonValidationRegistry.sol";

contract Deploy is Script {
    function run() external {
        uint256 privateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(privateKey);

        vm.startBroadcast(privateKey);

        SpoonIdentityRegistry identity = new SpoonIdentityRegistry(deployer);
        SpoonReputationRegistry reputation = new SpoonReputationRegistry(identity, deployer);
        SpoonValidationRegistry validation = new SpoonValidationRegistry(identity, deployer);

        vm.stopBroadcast();

        console.log("identity", address(identity));
        console.log("reputation", address(reputation));
        console.log("validation", address(validation));
    }
}
