// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";

import {SpoonIdentityRegistry} from "../src/SpoonIdentityRegistry.sol";

contract IdentityPermissionsTest is Test {
    SpoonIdentityRegistry identity;

    address admin = makeAddr("admin");
    address registrar = makeAddr("registrar");
    address user1 = makeAddr("user1");
    address user2 = makeAddr("user2");

    function setUp() public {
        vm.startPrank(admin);
        identity = new SpoonIdentityRegistry(admin);
        identity.grantRole(identity.REGISTRAR_ROLE(), registrar);
        vm.stopPrank();
    }

    function test_user_can_register_and_own_agent() public {
        vm.prank(user1);
        uint256 agentId = identity.register("ipfs://agent1.json");
        assertEq(identity.ownerOf(agentId), user1);
        assertEq(identity.tokenURI(agentId), "ipfs://agent1.json");
    }

    function test_user_can_update_own_card_metadata_and_uri() public {
        vm.prank(user1);
        uint256 agentId = identity.register("ipfs://agent1.json");

        vm.prank(user1);
        identity.setTokenURI(agentId, "ipfs://agent1_v2.json");
        assertEq(identity.tokenURI(agentId), "ipfs://agent1_v2.json");

        vm.prank(user1);
        identity.setMetadata(agentId, "displayName", bytes("Alice"));
        bytes memory value = identity.getMetadata(agentId, "displayName");
        assertEq(keccak256(value), keccak256(bytes("Alice")));
    }

    function test_other_user_cannot_modify() public {
        vm.prank(user1);
        uint256 agentId = identity.register("ipfs://agent1.json");

        vm.prank(user2);
        vm.expectRevert(bytes("SpoonIdentityRegistry: not authorized"));
        identity.setTokenURI(agentId, "ipfs://hacked.json");
    }

    function test_registrar_can_modify_any() public {
        vm.prank(user1);
        uint256 agentId = identity.register("ipfs://agent1.json");

        vm.prank(registrar);
        identity.setTokenURI(agentId, "ipfs://admin_update.json");
        assertEq(identity.tokenURI(agentId), "ipfs://admin_update.json");
    }

    function test_account_pause_blocks_user_and_registrar_but_allows_admin() public {
        vm.prank(user1);
        uint256 agentId = identity.register("ipfs://agent1.json");

        vm.prank(admin);
        identity.setAccountPaused(user1, true);

        vm.prank(user1);
        vm.expectRevert(bytes("SpoonIdentityRegistry: account paused"));
        identity.setTokenURI(agentId, "ipfs://blocked.json");

        vm.prank(registrar);
        vm.expectRevert(bytes("SpoonIdentityRegistry: owner account paused"));
        identity.setTokenURI(agentId, "ipfs://blocked_by_owner_pause.json");

        vm.prank(admin);
        identity.setTokenURI(agentId, "ipfs://allowed_by_admin.json");
        assertEq(identity.tokenURI(agentId), "ipfs://allowed_by_admin.json");
    }

    function test_agent_pause_blocks_user_and_registrar_but_allows_admin() public {
        vm.prank(user1);
        uint256 agentId = identity.register("ipfs://agent1.json");

        vm.prank(admin);
        identity.setAgentPaused(agentId, true);

        vm.prank(user1);
        vm.expectRevert(bytes("SpoonIdentityRegistry: agent paused"));
        identity.setTokenURI(agentId, "ipfs://blocked.json");

        vm.prank(registrar);
        vm.expectRevert(bytes("SpoonIdentityRegistry: agent paused"));
        identity.setTokenURI(agentId, "ipfs://blocked_registrar.json");

        vm.prank(admin);
        identity.setTokenURI(agentId, "ipfs://allowed_by_admin.json");
        assertEq(identity.tokenURI(agentId), "ipfs://allowed_by_admin.json");
    }

    function test_global_pause_blocks_user_and_registrar_register_but_allows_admin() public {
        vm.prank(admin);
        identity.pause();

        vm.prank(user1);
        vm.expectRevert(bytes("SpoonIdentityRegistry: paused"));
        identity.register("ipfs://agent1.json");

        vm.prank(registrar);
        vm.expectRevert(bytes("SpoonIdentityRegistry: paused"));
        identity.register("ipfs://agent_registrar.json");

        vm.prank(admin);
        uint256 agentId = identity.register("ipfs://agent_admin.json");
        assertEq(identity.ownerOf(agentId), admin);
    }
}

