// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

interface ISpoonValidationRegistry {
    struct Request {
        address validator;
        uint256 agentId;
        string requestUri;
        bytes32 requestHash;
        string stage;
        uint256 timestamp;
    }

    struct Response {
        address validator;
        uint256 agentId;
        uint8 response;
        bytes32 tag;
        string stage;
        string responseUri;
        bytes32 responseHash;
        bytes32 paymentProof;
        uint256 lastUpdate;
    }

    event ValidationRequested(
        address indexed validator,
        uint256 indexed agentId,
        bytes32 indexed requestHash,
        string requestUri,
        string stage
    );

    event ValidationProgressed(
        address indexed validator,
        uint256 indexed agentId,
        bytes32 indexed requestHash,
        uint8 response,
        bytes32 tag,
        string stage,
        string responseUri,
        bytes32 responseHash,
        bytes32 paymentProof
    );

    function validationRequest(
        address validator,
        uint256 agentId,
        string calldata requestUri,
        bytes32 requestHash,
        string calldata stage
    ) external;

    function validationResponse(
        bytes32 requestHash,
        uint8 response,
        string calldata stage,
        string calldata responseUri,
        bytes32 responseHash,
        bytes32 tag,
        bytes32 paymentProof
    ) external;

    function getRequest(bytes32 requestHash) external view returns (Request memory);
    function getResponse(bytes32 requestHash) external view returns (Response memory);
    function getAgentValidations(uint256 agentId) external view returns (bytes32[] memory);
    function getValidatorRequests(address validator) external view returns (bytes32[] memory);
}
