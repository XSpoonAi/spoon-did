// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";
import {SignatureChecker} from "@openzeppelin/contracts/utils/cryptography/SignatureChecker.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/security/Pausable.sol";

import {ISpoonIdentityRegistry} from "./interfaces/ISpoonIdentityRegistry.sol";
import {ISpoonReputationRegistry} from "./interfaces/ISpoonReputationRegistry.sol";

contract SpoonReputationRegistry is AccessControl, Pausable, ISpoonReputationRegistry {
    using ECDSA for bytes32;

    bytes32 public constant FEEDBACK_ROLE = keccak256("FEEDBACK_ROLE");

    ISpoonIdentityRegistry public immutable identityRegistry;

    mapping(uint256 => mapping(address => uint64)) private _latestIndex;
    mapping(uint256 => mapping(address => mapping(uint64 => Feedback))) private _feedback;

    mapping(uint256 => int256) private _scoreSum;
    mapping(uint256 => uint256) private _scoreSamples;

    bytes32 private constant FEEDBACK_AUTH_TYPEHASH = keccak256(
        "FeedbackAuth(uint256 agentId,address client,uint64 maxIndex,uint256 deadline)"
    );

    struct FeedbackAuth {
        uint256 agentId;
        address client;
        uint64 maxIndex;
        uint256 deadline;
    }

    mapping(bytes32 => bool) public usedAuthorizations;

    constructor(ISpoonIdentityRegistry identityRegistry_, address admin) {
        identityRegistry = identityRegistry_;
        _setupRole(DEFAULT_ADMIN_ROLE, admin);
        _setupRole(FEEDBACK_ROLE, admin);
    }

    modifier onlyAgentOwner(uint256 agentId) {
        require(identityRegistry.ownerOf(agentId) == msg.sender, "SpoonReputationRegistry: not agent owner");
        _;
    }

    function submitFeedback(
        uint256 agentId,
        Feedback calldata feedback,
        bytes calldata authorization
    ) external whenNotPaused {
        require(identityRegistry.agentExists(agentId), "SpoonReputationRegistry: agent not registered");
        _validateScore(feedback);

        address client = msg.sender;
        uint64 feedbackIndex = ++_latestIndex[agentId][client];

        require(feedback.score <= 100, "SpoonReputationRegistry: invalid score");
        require(feedback.normalizedScore >= -100 && feedback.normalizedScore <= 100, "SpoonReputationRegistry: invalid normalized score");

        if (authorization.length > 0) {
            _verifyAuthorization(agentId, client, feedbackIndex, authorization);
        }

        _feedback[agentId][client][feedbackIndex] = feedback;
        _updateAggregate(agentId, feedback.normalizedScore, feedbackIndex);

        emit FeedbackSubmitted(
            agentId,
            client,
            feedbackIndex,
            feedback.score,
            feedback.normalizedScore,
            feedback.fileUri,
            feedback.fileHash,
            feedback.paymentProofHash
        );
    }

    function revokeFeedback(uint256 agentId, uint64 feedbackIndex) external {
        Feedback storage fb = _feedback[agentId][msg.sender][feedbackIndex];
        require(fb.createdAt != 0, "SpoonReputationRegistry: feedback not found");
        require(!fb.revoked, "SpoonReputationRegistry: already revoked");
        fb.revoked = true;
        _scoreSum[agentId] -= fb.normalizedScore;
        _scoreSamples[agentId] -= 1;

        emit FeedbackRevoked(agentId, msg.sender, feedbackIndex);
    }

    function pause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    function getFeedback(uint256 agentId, address client, uint64 index)
        external
        view
        returns (Feedback memory)
    {
        return _feedback[agentId][client][index];
    }

    function getFeedbackCount(uint256 agentId, address client) external view returns (uint64) {
        return _latestIndex[agentId][client];
    }

    function aggregateScore(uint256 agentId)
        external
        view
        returns (int16 normalizedScore, uint64 samples)
    {
        samples = uint64(_scoreSamples[agentId]);
        if (samples == 0) {
            return (0, 0);
        }
        int256 sum = _scoreSum[agentId];
        normalizedScore = int16(sum / int256(uint256(samples)));
    }

    function setFeedbackRole(address account, bool enabled) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (enabled) {
            _grantRole(FEEDBACK_ROLE, account);
        } else {
            _revokeRole(FEEDBACK_ROLE, account);
        }
    }

    function _validateScore(Feedback calldata feedback) internal pure {
        require(feedback.score <= 100, "SpoonReputationRegistry: score > 100");
        require(
            feedback.normalizedScore >= -100 && feedback.normalizedScore <= 100,
            "SpoonReputationRegistry: normalized score out of range"
        );
    }

    function _verifyAuthorization(
        uint256 agentId,
        address client,
        uint64 index,
        bytes calldata authorization
    ) internal {
        FeedbackAuth memory auth = abi.decode(authorization, (FeedbackAuth));
        require(auth.agentId == agentId, "SpoonReputationRegistry: auth agent mismatch");
        require(auth.client == client, "SpoonReputationRegistry: auth client mismatch");
        require(block.timestamp <= auth.deadline, "SpoonReputationRegistry: auth expired");
        require(index <= auth.maxIndex, "SpoonReputationRegistry: auth index exceeded");

        bytes32 digest = keccak256(
            abi.encode(
                FEEDBACK_AUTH_TYPEHASH,
                auth.agentId,
                auth.client,
                auth.maxIndex,
                auth.deadline
            )
        ).toEthSignedMessageHash();

        require(
            SignatureChecker.isValidSignatureNow(auth.client, digest, authorization),
            "SpoonReputationRegistry: invalid signature"
        );
    }

    function _updateAggregate(uint256 agentId, int16 normalizedScore, uint64 feedbackIndex) internal {
        Feedback storage fb = _feedback[agentId][msg.sender][feedbackIndex];
        fb.createdAt = uint64(block.timestamp);
        _scoreSum[agentId] += normalizedScore;
        _scoreSamples[agentId] += 1;
    }
}
