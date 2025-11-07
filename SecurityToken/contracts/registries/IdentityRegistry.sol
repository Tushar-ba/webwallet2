// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "../interfaces/IIdentityRegistry.sol";
import "../interfaces/IClaimTopicsRegistry.sol";

/**
 * @title IdentityRegistry
 * @dev Implementation of identity management and KYC data storage (Upgradeable)
 */
contract IdentityRegistry is 
    Initializable, 
    IIdentityRegistry, 
    AccessControlUpgradeable, 
    ReentrancyGuardUpgradeable,
    UUPSUpgradeable 
{
    
    bytes32 public constant ISSUER_ROLE = keccak256("ISSUER_ROLE");
    bytes32 public constant COMPLIANCE_ROLE = keccak256("COMPLIANCE_ROLE");
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");
    
    // Storage
    mapping(address => Identity) private identities;
    mapping(address => mapping(uint256 => bool)) private userClaimTopics;
    mapping(address => uint256[]) private userTopicsList;
    mapping(address => uint256) private lastTransferTime;
    
    IClaimTopicsRegistry public claimTopicsRegistry;
    
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address _admin, address _claimTopicsRegistry) public initializer {
        require(_admin != address(0), "Invalid admin address");
        require(_claimTopicsRegistry != address(0), "Invalid claim topics registry");
        
        __AccessControl_init();
        __ReentrancyGuard_init();
        __UUPSUpgradeable_init();
        
        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(ISSUER_ROLE, _admin);
        _grantRole(COMPLIANCE_ROLE, _admin);
        _grantRole(UPGRADER_ROLE, _admin);
        
        claimTopicsRegistry = IClaimTopicsRegistry(_claimTopicsRegistry);
    }
    
    /**
     * @dev Required by UUPSUpgradeable
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyRole(UPGRADER_ROLE) {}
    
    /**
     * @dev Register a new identity
     */
    function registerIdentity(address _user, Identity calldata _identity) 
        external 
        onlyRole(ISSUER_ROLE) 
        nonReentrant 
    {
        require(_user != address(0), "Invalid user address");
        require(_identity.issuanceDate <= block.timestamp, "Invalid issuance date");
        require(_identity.expiryDate > block.timestamp, "Identity already expired");
        require(!identities[_user].isActive, "Identity already exists");
        
        // Store identity
        identities[_user] = _identity;
        
        // Set claim topics
        for (uint i = 0; i < _identity.topics.length; i++) {
            uint256 topic = _identity.topics[i];
            if (!userClaimTopics[_user][topic]) {
                userClaimTopics[_user][topic] = true;
                userTopicsList[_user].push(topic);
                emit ClaimTopicSet(_user, topic);
            }
        }
        
        emit IdentityRegistered(_user, msg.sender);
    }
    
    /**
     * @dev Update existing identity
     */
    function updateIdentity(address _user, Identity calldata _identity) 
        external 
        onlyRole(ISSUER_ROLE) 
        nonReentrant 
    {
        require(_user != address(0), "Invalid user address");
        require(identities[_user].isActive, "Identity does not exist");
        require(_identity.expiryDate > block.timestamp, "Identity already expired");
        
        // Update identity
        identities[_user] = _identity;
        
        // Clear existing topics
        _clearUserTopics(_user);
        
        // Set new claim topics
        for (uint i = 0; i < _identity.topics.length; i++) {
            uint256 topic = _identity.topics[i];
            userClaimTopics[_user][topic] = true;
            userTopicsList[_user].push(topic);
            emit ClaimTopicSet(_user, topic);
        }
        
        emit IdentityUpdated(_user, msg.sender);
    }
    
    /**
     * @dev Revoke an identity
     */
    function revokeIdentity(address _user) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        require(_user != address(0), "Invalid user address");
        require(identities[_user].isActive, "Identity does not exist");
        
        identities[_user].isActive = false;
        _clearUserTopics(_user);
        
        emit IdentityRevoked(_user, msg.sender);
    }
    
    /**
     * @dev Check if user is verified
     */
    function isVerified(address _user) external view returns (bool) {
        Identity memory identity = identities[_user];
        return identity.isActive && 
               identity.expiryDate > block.timestamp && 
               claimTopicsRegistry.hasRequiredTopics(_user);
    }
    
    /**
     * @dev Check if user has specific claim topic
     */
    function hasClaimTopic(address _user, uint256 _topic) external view returns (bool) {
        return userClaimTopics[_user][_topic] && !isIdentityExpired(_user);
    }
    
    /**
     * @dev Get user identity
     */
    function getIdentity(address _user) external view returns (Identity memory) {
        return identities[_user];
    }
    
    /**
     * @dev Check if identity is expired
     */
    function isIdentityExpired(address _user) public view returns (bool) {
        return identities[_user].expiryDate <= block.timestamp;
    }
    
    /**
     * @dev Set claim topic for user
     */
    function setClaimTopic(address _user, uint256 _topic) 
        external 
        onlyRole(ISSUER_ROLE) 
    {
        require(_user != address(0), "Invalid user address");
        require(identities[_user].isActive, "Identity does not exist");
        require(claimTopicsRegistry.isValidClaimTopic(_topic), "Invalid claim topic");
        
        if (!userClaimTopics[_user][_topic]) {
            userClaimTopics[_user][_topic] = true;
            userTopicsList[_user].push(_topic);
            
            // Add to identity topics array
            identities[_user].topics.push(_topic);
            
            emit ClaimTopicSet(_user, _topic);
        }
    }
    
    /**
     * @dev Remove claim topic from user
     */
    function removeClaimTopic(address _user, uint256 _topic) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        require(_user != address(0), "Invalid user address");
        require(userClaimTopics[_user][_topic], "Topic not found");
        
        userClaimTopics[_user][_topic] = false;
        
        // Remove from topics list
        uint256[] storage topics = userTopicsList[_user];
        for (uint i = 0; i < topics.length; i++) {
            if (topics[i] == _topic) {
                topics[i] = topics[topics.length - 1];
                topics.pop();
                break;
            }
        }
        
        // Remove from identity topics array
        uint256[] storage identityTopics = identities[_user].topics;
        for (uint i = 0; i < identityTopics.length; i++) {
            if (identityTopics[i] == _topic) {
                identityTopics[i] = identityTopics[identityTopics.length - 1];
                identityTopics.pop();
                break;
            }
        }
        
        emit ClaimTopicRemoved(_user, _topic);
    }
    
    /**
     * @dev Get user claim topics
     */
    function getClaimTopics(address _user) external view returns (uint256[] memory) {
        return userTopicsList[_user];
    }
    
    /**
     * @dev Internal function to clear user topics
     */
    function _clearUserTopics(address _user) internal {
        uint256[] memory topics = userTopicsList[_user];
        for (uint i = 0; i < topics.length; i++) {
            userClaimTopics[_user][topics[i]] = false;
            emit ClaimTopicRemoved(_user, topics[i]);
        }
        delete userTopicsList[_user];
    }
    
    /**
     * @dev Update claim topics registry
     */
    function updateClaimTopicsRegistry(address _newRegistry) 
        external 
        onlyRole(DEFAULT_ADMIN_ROLE) 
    {
        require(_newRegistry != address(0), "Invalid registry address");
        claimTopicsRegistry = IClaimTopicsRegistry(_newRegistry);
    }
} 