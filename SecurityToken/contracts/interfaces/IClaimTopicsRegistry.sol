// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title IClaimTopicsRegistry
 * @dev Interface for managing claim topics and verification requirements
 */
interface IClaimTopicsRegistry {
    
    struct ClaimTopic {
        uint256 topicId;
        string name;
        string description;
        bool isRequired;
        bool isActive;
        uint256 validityPeriod; // in seconds
    }
    
    // Events
    event ClaimTopicAdded(uint256 indexed topicId, string name);
    event ClaimTopicUpdated(uint256 indexed topicId, string name);
    event ClaimTopicRemoved(uint256 indexed topicId);
    event ClaimTopicRequirementSet(uint256 indexed topicId, bool required);
    
    // Topic management
    function addClaimTopic(uint256 _topicId, string calldata _name, string calldata _description, uint256 _validityPeriod) external;
    function updateClaimTopic(uint256 _topicId, string calldata _name, string calldata _description, uint256 _validityPeriod) external;
    function removeClaimTopic(uint256 _topicId) external;
    function setClaimTopicActive(uint256 _topicId, bool _active) external;
    
    // Requirement management
    function setClaimTopicRequired(uint256 _topicId, bool _required) external;
    function isClaimTopicRequired(uint256 _topicId) external view returns (bool);
    function getRequiredClaimTopics() external view returns (uint256[] memory);
    
    // Topic validation
    function isClaimTopicActive(uint256 _topicId) external view returns (bool);
    function getClaimTopic(uint256 _topicId) external view returns (ClaimTopic memory);
    function getAllClaimTopics() external view returns (ClaimTopic[] memory);
    function isValidClaimTopic(uint256 _topicId) external view returns (bool);
    
    // User topic validation
    function hasRequiredTopics(address _user) external view returns (bool);
    function getMissingTopics(address _user) external view returns (uint256[] memory);
    function isTopicExpired(address _user, uint256 _topicId) external view returns (bool);
    
    // Batch operations
    function setMultipleTopicsRequired(uint256[] calldata _topicIds, bool _required) external;
    function validateMultipleTopics(address _user, uint256[] calldata _topicIds) external view returns (bool);
} 