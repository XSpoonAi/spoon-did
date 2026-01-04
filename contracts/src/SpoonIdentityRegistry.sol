// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {ERC721} from "@openzeppelin/contracts/token/ERC721/ERC721.sol";
import {ERC721URIStorage} from "@openzeppelin/contracts/token/ERC721/extensions/ERC721URIStorage.sol";
import {Counters} from "@openzeppelin/contracts/utils/Counters.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/security/ReentrancyGuard.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {Pausable} from "@openzeppelin/contracts/security/Pausable.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";

import {ISpoonIdentityRegistry} from "./interfaces/ISpoonIdentityRegistry.sol";

contract SpoonIdentityRegistry is ERC721URIStorage, ReentrancyGuard, AccessControl, Pausable, ISpoonIdentityRegistry {
    using Counters for Counters.Counter;

    bytes32 public constant REGISTRAR_ROLE = keccak256("REGISTRAR_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    Counters.Counter private _agentIdCounter;

    mapping(uint256 => mapping(string => bytes)) private _metadata;
    mapping(uint256 => StoragePointers) private _storagePointers;
    mapping(uint256 => string) private _chainNamespace;
    mapping(uint256 => uint256) private _chainId;

    // Admin-controlled suspensions
    mapping(address => bool) private _accountPaused;
    mapping(uint256 => bool) private _agentPaused;

    constructor(address admin) ERC721("Spoon Trustless Agent", "SPOON-AGENT") {
        _setupRole(DEFAULT_ADMIN_ROLE, admin);
        _setupRole(REGISTRAR_ROLE, admin);
        _setupRole(PAUSER_ROLE, admin);
        _agentIdCounter.increment();
    }

    modifier onlyRegistrar() {
        require(hasRole(REGISTRAR_ROLE, msg.sender), "SpoonIdentityRegistry: not registrar");
        _;
    }

    modifier onlyAgentManager(uint256 agentId) {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        address owner = ownerOf(agentId);
        bool isOwner = (owner == msg.sender);
        bool isAdmin = hasRole(DEFAULT_ADMIN_ROLE, msg.sender);
        bool isRegistrar = hasRole(REGISTRAR_ROLE, msg.sender);
        require(isOwner || isAdmin || isRegistrar, "SpoonIdentityRegistry: not authorized");
        _;
    }

    event TokenURIUpdated(uint256 indexed agentId, string tokenURI);
    event AccountPaused(address indexed account, bool paused);
    event AgentPaused(uint256 indexed agentId, bool paused);

    function pause() external onlyRole(PAUSER_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(PAUSER_ROLE) {
        _unpause();
    }

    function setAccountPaused(address account, bool paused_) external onlyRole(PAUSER_ROLE) {
        _accountPaused[account] = paused_;
        emit AccountPaused(account, paused_);
    }

    function isAccountPaused(address account) external view returns (bool) {
        return _accountPaused[account];
    }

    function setAgentPaused(uint256 agentId, bool paused_) external onlyRole(PAUSER_ROLE) {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        _agentPaused[agentId] = paused_;
        emit AgentPaused(agentId, paused_);
    }

    function isAgentPaused(uint256 agentId) external view returns (bool) {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        return _agentPaused[agentId];
    }

    function setRegistrarRole(address account, bool enabled) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (enabled) {
            _grantRole(REGISTRAR_ROLE, account);
        } else {
            _revokeRole(REGISTRAR_ROLE, account);
        }
    }

    function _isPauseBypass(address account) internal view returns (bool) {
        return hasRole(DEFAULT_ADMIN_ROLE, account)
            || hasRole(PAUSER_ROLE, account);
    }

    function _requireRegisterAllowed(address actor) internal view {
        if (_isPauseBypass(actor)) {
            return;
        }
        require(!paused(), "SpoonIdentityRegistry: paused");
        require(!_accountPaused[actor], "SpoonIdentityRegistry: account paused");
    }

    function _requireWriteAllowed(address actor, uint256 agentId) internal view {
        if (_isPauseBypass(actor)) {
            return;
        }
        require(!paused(), "SpoonIdentityRegistry: paused");
        require(!_accountPaused[actor], "SpoonIdentityRegistry: account paused");
        address owner = ownerOf(agentId);
        require(!_accountPaused[owner], "SpoonIdentityRegistry: owner account paused");
        require(!_agentPaused[agentId], "SpoonIdentityRegistry: agent paused");
    }

    function register(string calldata tokenURI_, MetadataEntry[] calldata metadata)
        external
        returns (uint256 agentId)
    {
        _requireRegisterAllowed(msg.sender);
        agentId = _register(msg.sender, tokenURI_);
        _setMetadataBatch(agentId, metadata);
    }

    function register(string calldata tokenURI_) external returns (uint256 agentId) {
        _requireRegisterAllowed(msg.sender);
        agentId = _register(msg.sender, tokenURI_);
    }

    function register() external returns (uint256 agentId) {
        _requireRegisterAllowed(msg.sender);
        agentId = _register(msg.sender, "");
    }

    function registerFor(address owner, string calldata tokenURI_) external onlyRegistrar returns (uint256 agentId) {
        _requireRegisterAllowed(msg.sender);
        require(!_accountPaused[owner], "SpoonIdentityRegistry: owner account paused");
        agentId = _register(owner, tokenURI_);
    }

    function setTokenURI(uint256 agentId, string calldata tokenURI_) external onlyAgentManager(agentId) {
        _requireWriteAllowed(msg.sender, agentId);
        _setTokenURI(agentId, tokenURI_);
        emit TokenURIUpdated(agentId, tokenURI_);
    }

    function setMetadata(uint256 agentId, string calldata key, bytes calldata value) external onlyAgentManager(agentId) {
        _requireWriteAllowed(msg.sender, agentId);
        _setMetadata(agentId, key, value);
    }

    function getMetadata(uint256 agentId, string calldata key) external view returns (bytes memory value) {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        return _metadata[agentId][key];
    }

    function setStoragePointers(uint256 agentId, StoragePointers calldata pointers) external onlyAgentManager(agentId) {
        _requireWriteAllowed(msg.sender, agentId);
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        _storagePointers[agentId] = pointers;
        emit StorageUpdated(agentId, pointers.primaryStorage, pointers.backupStorage);
    }

    function getStoragePointers(uint256 agentId) external view returns (StoragePointers memory) {
        require(_exists(agentId), "SpoonIdentityRegistry: agent not found");
        return _storagePointers[agentId];
    }

    function setChainMetadata(uint256 agentId, string calldata namespace_, uint256 chainId_) external onlyAgentManager(agentId) {
        _requireWriteAllowed(msg.sender, agentId);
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
