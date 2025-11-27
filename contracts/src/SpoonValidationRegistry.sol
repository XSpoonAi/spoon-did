// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/security/ReentrancyGuard.sol";

import {ISpoonIdentityRegistry} from "./interfaces/ISpoonIdentityRegistry.sol";
import {ISpoonValidationRegistry} from "./interfaces/ISpoonValidationRegistry.sol";

contract SpoonValidationRegistry is AccessControl, ReentrancyGuard, ISpoonValidationRegistry {
    bytes32 public constant REQUESTER_ROLE = keccak256("REQUESTER_ROLE");

    ISpoonIdentityRegistry public immutable identityRegistry;

    mapping(bytes32 => Request) private _requests;
    mapping(bytes32 => Response) private _responses;
    mapping(uint256 => bytes32[]) private _agentValidations;
    mapping(address => bytes32[]) private _validatorRequests;
    mapping(bytes32 => bool) private _requestExists;

    constructor(ISpoonIdentityRegistry identityRegistry_, address admin) {
        identityRegistry = identityRegistry_;
        _setupRole(DEFAULT_ADMIN_ROLE, admin);
        _setupRole(REQUESTER_ROLE, admin);
    }

    function validationRequest(
        address validator,
        uint256 agentId,
        string calldata requestUri,
        bytes32 requestHash,
        string calldata stage
    ) external nonReentrant {
        require(hasRole(REQUESTER_ROLE, msg.sender), "SpoonValidationRegistry: not requester");
        require(identityRegistry.agentExists(agentId), "SpoonValidationRegistry: agent not registered");
        require(validator != address(0), "SpoonValidationRegistry: invalid validator");
        require(bytes(requestUri).length > 0, "SpoonValidationRegistry: empty uri");

        bytes32 key = requestHash;
        if (key == bytes32(0)) {
            key = keccak256(abi.encodePacked(validator, agentId, requestUri, stage));
        }

        require(!_requestExists[key], "SpoonValidationRegistry: request exists");

        Request memory request = Request({
            validator: validator,
            agentId: agentId,
            requestUri: requestUri,
            requestHash: key,
            stage: stage,
            timestamp: block.timestamp
        });

        _requests[key] = request;
        _agentValidations[agentId].push(key);
        _validatorRequests[validator].push(key);
        _requestExists[key] = true;

        emit ValidationRequested(validator, agentId, key, requestUri, stage);
    }

    function validationResponse(
        bytes32 requestHash,
        uint8 response,
        string calldata stage,
        string calldata responseUri,
        bytes32 responseHash,
        bytes32 tag,
        bytes32 paymentProof
    ) external nonReentrant {
        Request memory request = _requests[requestHash];
        require(request.validator != address(0), "SpoonValidationRegistry: request not found");
        require(msg.sender == request.validator, "SpoonValidationRegistry: not validator");
        require(response <= 100, "SpoonValidationRegistry: response > 100");

        _responses[requestHash] = Response({
            validator: msg.sender,
            agentId: request.agentId,
            response: response,
            tag: tag,
            stage: stage,
            responseUri: responseUri,
            responseHash: responseHash,
            paymentProof: paymentProof,
            lastUpdate: block.timestamp
        });

        emit ValidationProgressed(
            msg.sender,
            request.agentId,
            requestHash,
            response,
            tag,
            stage,
            responseUri,
            responseHash,
            paymentProof
        );
    }

    function getRequest(bytes32 requestHash) external view returns (Request memory) {
        return _requests[requestHash];
    }

    function getResponse(bytes32 requestHash) external view returns (Response memory) {
        return _responses[requestHash];
    }

    function getAgentValidations(uint256 agentId) external view returns (bytes32[] memory) {
        return _agentValidations[agentId];
    }

    function getValidatorRequests(address validator) external view returns (bytes32[] memory) {
        return _validatorRequests[validator];
    }
}
