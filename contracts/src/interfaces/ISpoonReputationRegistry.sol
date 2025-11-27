// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface ISpoonReputationRegistry {
    struct Feedback {
        uint8 score; // 0-100 mapped internally
        int16 normalizedScore; // -100 to 100
        bytes32 tag1;
        bytes32 tag2;
        bytes32 capability;
        bytes32 name;
        string fileUri; // evidence URI (NeoFS/IPFS)
        bytes32 fileHash; // keccak256 hash of evidence
        bytes32 paymentProofHash; // optional x402 payment proof hash
        uint64 createdAt;
        bool revoked;
    }

    event FeedbackSubmitted(
        uint256 indexed agentId,
        address indexed client,
        uint64 feedbackIndex,
        uint8 score,
        int16 normalizedScore,
        string fileUri,
        bytes32 fileHash,
        bytes32 paymentProofHash
    );

    event FeedbackRevoked(uint256 indexed agentId, address indexed client, uint64 feedbackIndex);

    function submitFeedback(
        uint256 agentId,
        Feedback calldata feedback,
        bytes calldata authorization
    ) external;

    function revokeFeedback(uint256 agentId, uint64 feedbackIndex) external;

    function getFeedback(
        uint256 agentId,
        address client,
        uint64 index
    ) external view returns (Feedback memory);

    function getFeedbackCount(uint256 agentId, address client) external view returns (uint64);

    function aggregateScore(uint256 agentId) external view returns (int16 normalizedScore, uint64 samples);
}
