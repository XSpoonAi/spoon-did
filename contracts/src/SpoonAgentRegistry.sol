// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {EIP712} from "@openzeppelin/contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "@openzeppelin/contracts/utils/cryptography/ECDSA.sol";

/// @notice Minimal on-chain agent registry keyed by DID hash.
/// @dev Matches the ABI expected by spoon_ai.identity.erc8004_abi.AGENT_REGISTRY_ABI.
contract SpoonAgentRegistry is EIP712 {
    // EIP-712 domain: name="SpoonAgentRegistry", version="1"
    // Must match the Python client typed-data configuration.
    bytes32 private constant _AGENT_REGISTRATION_TYPEHASH =
        keccak256("AgentRegistration(bytes32 didHash,string agentCardURI,string didDocURI)");

    struct AgentRecord {
        address[] controllers;
        string agentCardURI;
        string didDocURI;
        string[] capabilities;
        uint256 registeredAt;
        bool exists;
    }

    mapping(bytes32 => AgentRecord) private _agents;

    constructor() EIP712("SpoonAgentRegistry", "1") {}

    function registerAgent(
        bytes32 didHash,
        string calldata agentCardURI,
        string calldata didDocURI,
        bytes calldata signature
    ) external returns (bool) {
        address signer = _recoverRegistrar(didHash, agentCardURI, didDocURI, signature);
        require(signer != address(0), "SpoonAgentRegistry: bad signature");

        AgentRecord storage rec = _agents[didHash];
        if (!rec.exists) {
            rec.exists = true;
            rec.registeredAt = block.timestamp;
            rec.controllers.push(signer);
        } else {
            require(_isController(rec, signer), "SpoonAgentRegistry: not controller");
        }

        rec.agentCardURI = agentCardURI;
        rec.didDocURI = didDocURI;
        return true;
    }

    function resolveAgent(bytes32 didHash)
        external
        view
        returns (
            address[] memory controllers,
            string memory agentCardURI,
            string memory didDocURI,
            string[] memory capabilities,
            uint256 registeredAt,
            bool exists
        )
    {
        AgentRecord storage rec = _agents[didHash];
        return (rec.controllers, rec.agentCardURI, rec.didDocURI, rec.capabilities, rec.registeredAt, rec.exists);
    }

    function updateCapabilities(bytes32 didHash, string[] calldata capabilities) external returns (bool) {
        AgentRecord storage rec = _agents[didHash];
        require(rec.exists, "SpoonAgentRegistry: not registered");
        require(_isController(rec, msg.sender), "SpoonAgentRegistry: not controller");

        delete rec.capabilities;
        for (uint256 i = 0; i < capabilities.length; i++) {
            rec.capabilities.push(capabilities[i]);
        }
        return true;
    }

    function _recoverRegistrar(
        bytes32 didHash,
        string calldata agentCardURI,
        string calldata didDocURI,
        bytes calldata signature
    ) internal view returns (address) {
        bytes32 structHash = keccak256(
            abi.encode(
                _AGENT_REGISTRATION_TYPEHASH,
                didHash,
                keccak256(bytes(agentCardURI)),
                keccak256(bytes(didDocURI))
            )
        );
        bytes32 digest = _hashTypedDataV4(structHash);
        return ECDSA.recover(digest, signature);
    }

    function _isController(AgentRecord storage rec, address account) internal view returns (bool) {
        for (uint256 i = 0; i < rec.controllers.length; i++) {
            if (rec.controllers[i] == account) {
                return true;
            }
        }
        return false;
    }
}

