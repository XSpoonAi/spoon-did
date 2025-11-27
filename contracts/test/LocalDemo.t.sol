// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Test.sol";

import {SpoonIdentityRegistry} from "../src/SpoonIdentityRegistry.sol";
import {SpoonReputationRegistry} from "../src/SpoonReputationRegistry.sol";
import {ISpoonReputationRegistry} from "../src/interfaces/ISpoonReputationRegistry.sol";
import {SpoonValidationRegistry} from "../src/SpoonValidationRegistry.sol";

contract LocalDemoTest is Test {
    SpoonIdentityRegistry identity;
    SpoonReputationRegistry reputation;
    SpoonValidationRegistry validation;

    address admin = makeAddr("admin");
    address registrar = makeAddr("registrar");
    address client = makeAddr("client");
    address validator = makeAddr("validator");

    function setUp() public {
        vm.startPrank(admin);
        identity = new SpoonIdentityRegistry(admin);
        identity.grantRole(identity.REGISTRAR_ROLE(), registrar);
        reputation = new SpoonReputationRegistry(identity, admin);
        validation = new SpoonValidationRegistry(identity, admin);
        vm.stopPrank();
    }

    function test_end_to_end_register_feedback_validation() public {
        // registrar registers agent
        vm.prank(registrar);
        uint256 agentId = identity.register("ipfs://agentCard.json");
        assertEq(agentId, 1);
        assertTrue(identity.agentExists(agentId));

        // client submits feedback (no auth required in this fork)
        ISpoonReputationRegistry.Feedback memory fb = ISpoonReputationRegistry.Feedback({
            score: 90,
            normalizedScore: 90,
            tag1: bytes32("defi"),
            tag2: bytes32("trade"),
            capability: bytes32("yield"),
            name: bytes32("demo"),
            fileUri: "ipfs://evidence",
            fileHash: bytes32(uint256(0xabc)),
            paymentProofHash: bytes32(uint256(0x123)),
            createdAt: 0,
            revoked: false
        });

        vm.prank(client);
        reputation.submitFeedback(agentId, fb, bytes(""));

        // check feedback count and aggregate
        assertEq(reputation.getFeedbackCount(agentId, client), 1);
        (int16 aggScore, uint64 samples) = reputation.aggregateScore(agentId);
        assertEq(aggScore, 90);
        assertEq(samples, 1);

        // admin (requester) asks validator to validate
        string memory reqUri = "ipfs://validation/request";
        string memory stage = "stage-1";
        vm.prank(admin);
        validation.validationRequest(
            validator,
            agentId,
            reqUri,
            bytes32(0),
            stage
        );

        bytes32 reqHash = keccak256(abi.encodePacked(validator, agentId, reqUri, stage));

        // validator responds with score 95
        vm.prank(validator);
        validation.validationResponse(
            reqHash,
            95,
            stage,
            "ipfs://validation/resp",
            bytes32(uint256(0x456)),
            bytes32("pass"),
            bytes32(uint256(0x999))
        );

        // verify response stored
        SpoonValidationRegistry.Response memory resp = validation.getResponse(reqHash);
        assertEq(resp.response, 95);
        assertEq(resp.validator, validator);
    }
}
