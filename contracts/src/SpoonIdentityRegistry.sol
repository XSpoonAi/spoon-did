// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {Counters} from "@openzeppelin/contracts/utils/Counters.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";

import {ISpoonIdentityRegistry} from "./interfaces/ISpoonIdentityRegistry.sol";

contract SpoonIdentityRegistry is ERC721URIStorage, ReentrancyGuard, AccessControl, ISpoonIdentityRegistry {
    using Counters for Counters.Counter;

    bytes32 public constant REGISTRAR_ROLE = keccak256("REGISTRAR_ROLE");

    Counters.Counter private _agentIdCounter;

    mapping(uint256 => mapping(string => bytes)) private _metadata;
    mapping(uint256 => StoragePointers) private _storagePointers;
    mapping(uint256 => string) private _chainNamespace;
    mapping(uint256 => uint256) private _chainId;

    constructor(address admin) ERC721("Spoon Trustless Agent", "SPOON-AGENT") {
        _setupRole(DEFAULT_ADMIN_ROLE, admin);
        _setupRole(REGISTRAR_ROLE, admin);
        _agentIdCounter.increment();
    }

    modifier onlyRegistrar() {
        require(hasRole(REGISTRAR_ROLE, msg.sender), "SpoonIdentityRegistry: not registrar");
        _;
    }

    function register(string calldata tokenURI_, MetadataEntry[] calldata metadata)
        external
        onlyRegistrar
        returns (uint256 agentId)
    {
        agentId = _register(msg.sender, tokenURI_);
        _setMetadataBatch(agentId, metadata);
    }

    function register(string calldata tokenURI_) external onlyRegistrar returns (uint256 agentId) {
        agentId = _register(msg.sender, tokenURI_);
    }

    function register() external onlyRegistrar returns (uint256 agentId) {
        agentId = _register(msg.sender, "");
    }

    function setMetadata(uint256 agentId, string calldata key, bytes calldata value) external onlyRegistrar {
        _setMetadata(agentId, key, value);
    }

    function getMetadata(uint256 agentId, string calldata key) external view returns (bytes memory value) {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        return _metadata[agentId][key];
    }

    function setStoragePointers(uint256 agentId, StoragePointers calldata pointers) external onlyRegistrar {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        _storagePointers[agentId] = pointers;
        emit StorageUpdated(agentId, pointers.primaryStorage, pointers.backupStorage);
    }

    function getStoragePointers(uint256 agentId) external view returns (StoragePointers memory) {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        return _storagePointers[agentId];
    }

    function setChainMetadata(uint256 agentId, string calldata namespace_, uint256 chainId_) external onlyRegistrar {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        _chainNamespace[agentId] = namespace_;
        _chainId[agentId] = chainId_;
        emit ChainMetadataSet(agentId, namespace_, chainId_);
    }

    function getChainMetadata(uint256 agentId) external view returns (string memory namespace_, uint256 chainId_) {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        return (_chainNamespace[agentId], _chainId[agentId]);
    }

    function supportsInterface(bytes4 interfaceId)
        public
        view
        override(ERC721URIStorage, AccessControl, IERC165)
        returns (bool)
    {
        return super.supportsInterface(interfaceId);
    }

    function totalAgents() external view returns (uint256 count) {
        return _agentIdCounter.current() - 1;
    }

    function agentExists(uint256 agentId) external view returns (bool exists) {
        return _exists(agentId);
    }

    function _register(address owner, string memory tokenURI_) internal nonReentrant returns (uint256 agentId) {
        agentId = _agentIdCounter.current();
        _agentIdCounter.increment();

        _safeMint(owner, agentId);
        if (bytes(tokenURI_).length > 0) {
            _setTokenURI(agentId, tokenURI_);
        }

        emit Registered(agentId, tokenURI_, owner);
    }

    function _setMetadataBatch(uint256 agentId, MetadataEntry[] calldata metadata) internal {
        for (uint256 i = 0; i < metadata.length; i++) {
            _setMetadata(agentId, metadata[i].key, metadata[i].value);
        }
    }

    function _setMetadata(uint256 agentId, string memory key, bytes memory value) internal {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        _metadata[agentId][key] = value;
        emit MetadataSet(agentId, key, key, value);
    }
}
