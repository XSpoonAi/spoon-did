// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {IERC721Metadata} from "@openzeppelin/contracts/token/ERC721/extensions/IERC721Metadata.sol";

interface ISpoonIdentityRegistry is IERC721, IERC721Metadata {
    struct MetadataEntry {
        string key;
        bytes value;
    }

    struct StoragePointers {
        string primaryStorage; // NeoFS
        string backupStorage;  // IPFS or other
    }

    event Registered(uint256 indexed agentId, string tokenURI, address indexed owner);
    event MetadataSet(uint256 indexed agentId, string indexed indexedKey, string key, bytes value);
    event StorageUpdated(uint256 indexed agentId, string primaryStorage, string backupStorage);
    event ChainMetadataSet(uint256 indexed agentId, string namespace, uint256 chainId);

    function register(string calldata tokenURI_, MetadataEntry[] calldata metadata) external returns (uint256 agentId);
    function register(string calldata tokenURI_) external returns (uint256 agentId);
    function register() external returns (uint256 agentId);

    function setMetadata(uint256 agentId, string calldata key, bytes calldata value) external;
    function getMetadata(uint256 agentId, string calldata key) external view returns (bytes memory value);

    function setStoragePointers(uint256 agentId, StoragePointers calldata pointers) external;
    function getStoragePointers(uint256 agentId) external view returns (StoragePointers memory);

    function setChainMetadata(uint256 agentId, string calldata namespace_, uint256 chainId) external;
    function getChainMetadata(uint256 agentId) external view returns (string memory namespace_, uint256 chainId);

    function totalAgents() external view returns (uint256 count);
    function agentExists(uint256 agentId) external view returns (bool exists);
}
