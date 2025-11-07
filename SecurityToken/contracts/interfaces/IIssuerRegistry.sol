// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title IIssuerRegistry
 * @dev Interface for managing multiple issuers and their permissions
 */
interface IIssuerRegistry {
    
    struct Issuer {
        address issuerAddress;
        string name;
        string country;
        bool isActive;
        bool canIssueTokens;
        bool canVerifyIdentities;
        bool canSetCompliance;
        uint256 registrationDate;
        bytes32[] allowedTopics; // Claim topics this issuer can verify
    }
    
    // Events
    event IssuerRegistered(address indexed issuer, string name);
    event IssuerUpdated(address indexed issuer, string name);
    event IssuerRevoked(address indexed issuer);
    event IssuerPermissionSet(address indexed issuer, string permission, bool granted);
    event IssuerTopicAdded(address indexed issuer, bytes32 indexed topic);
    event IssuerTopicRemoved(address indexed issuer, bytes32 indexed topic);
    
    // Issuer management
    function registerIssuer(
        address _issuer,
        string calldata _name,
        string calldata _country,
        bool _canIssueTokens,
        bool _canVerifyIdentities,
        bool _canSetCompliance
    ) external;
    
    function updateIssuer(
        address _issuer,
        string calldata _name,
        string calldata _country
    ) external;
    
    function revokeIssuer(address _issuer) external;
    function setIssuerActive(address _issuer, bool _active) external;
    
    // Permission management
    function setIssuerPermission(address _issuer, string calldata _permission, bool _granted) external;
    function canIssueTokens(address _issuer) external view returns (bool);
    function canVerifyIdentities(address _issuer) external view returns (bool);
    function canSetCompliance(address _issuer) external view returns (bool);
    
    // Topic management for issuers
    function addIssuerTopic(address _issuer, bytes32 _topic) external;
    function removeIssuerTopic(address _issuer, bytes32 _topic) external;
    function canIssuerVerifyTopic(address _issuer, bytes32 _topic) external view returns (bool);
    function getIssuerTopics(address _issuer) external view returns (bytes32[] memory);
    
    // Validation functions
    function isValidIssuer(address _issuer) external view returns (bool);
    function isActiveIssuer(address _issuer) external view returns (bool);
    function getIssuer(address _issuer) external view returns (Issuer memory);
    function getAllIssuers() external view returns (Issuer[] memory);
    function getActiveIssuers() external view returns (address[] memory);
    
    // Batch operations
    function setMultipleIssuerPermissions(
        address _issuer,
        string[] calldata _permissions,
        bool[] calldata _granted
    ) external;
    
    function addMultipleIssuerTopics(address _issuer, bytes32[] calldata _topics) external;
} 