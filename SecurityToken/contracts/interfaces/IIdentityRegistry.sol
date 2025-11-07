// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title IIdentityRegistry
 * @dev Interface for managing user identities and KYC data
 */
interface IIdentityRegistry {
    
    struct Identity {
        uint256[] topics;           // KYC verification topics
        address[] issuers;          // Who verified the KYC
        bytes32[] claims;           // Hashed KYC data
        uint256 issuanceDate;       // When KYC was verified
        uint256 expiryDate;         // When KYC expires
        bool isActive;              // Identity status
    }
    
    // Events
    event IdentityRegistered(address indexed user, address indexed issuer);
    event IdentityUpdated(address indexed user, address indexed issuer);
    event IdentityRevoked(address indexed user, address indexed issuer);
    event ClaimTopicSet(address indexed user, uint256 indexed topic);
    event ClaimTopicRemoved(address indexed user, uint256 indexed topic);
    
    // Core functions
    function registerIdentity(address _user, Identity calldata _identity) external;
    function updateIdentity(address _user, Identity calldata _identity) external;
    function revokeIdentity(address _user) external;
    
    // Verification functions
    function isVerified(address _user) external view returns (bool);
    function hasClaimTopic(address _user, uint256 _topic) external view returns (bool);
    function getIdentity(address _user) external view returns (Identity memory);
    function isIdentityExpired(address _user) external view returns (bool);
    
    // Claim topic management
    function setClaimTopic(address _user, uint256 _topic) external;
    function removeClaimTopic(address _user, uint256 _topic) external;
    function getClaimTopics(address _user) external view returns (uint256[] memory);
} 