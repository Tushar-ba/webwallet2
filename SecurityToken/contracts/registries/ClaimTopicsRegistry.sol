// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "../interfaces/IClaimTopicsRegistry.sol";
import "../interfaces/IIdentityRegistry.sol";

/**
 * @title ClaimTopicsRegistry
 * @dev Implementation of claim topics and verification requirements management (Upgradeable)
 */
contract ClaimTopicsRegistry is 
    Initializable, 
    IClaimTopicsRegistry, 
    AccessControlUpgradeable,
    UUPSUpgradeable 
{
    
    bytes32 public constant COMPLIANCE_ROLE = keccak256("COMPLIANCE_ROLE");
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");
    
    // Standard claim topic constants
    uint256 public constant IDENTITY_TOPIC = 1;
    uint256 public constant ACCREDITATION_TOPIC = 2;
    uint256 public constant RESIDENCE_TOPIC = 3;
    uint256 public constant NATIONALITY_TOPIC = 4;
    uint256 public constant AML_TOPIC = 5;
    uint256 public constant KYC_TOPIC = 6;
    
    // Storage
    mapping(uint256 => ClaimTopic) private claimTopics;
    mapping(uint256 => bool) private requiredTopics;
    uint256[] private allTopicIds;
    uint256[] private requiredTopicIds;
    
    IIdentityRegistry public identityRegistry;
    
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address _admin) public initializer {
        require(_admin != address(0), "Invalid admin address");
        
        __AccessControl_init();
        __UUPSUpgradeable_init();
        
        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(COMPLIANCE_ROLE, _admin);
        _grantRole(UPGRADER_ROLE, _admin);
        
        // Initialize standard claim topics
        _initializeStandardTopics();
    }
    
    /**
     * @dev Required by UUPSUpgradeable
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyRole(UPGRADER_ROLE) {}
    
    /**
     * @dev Add a new claim topic
     */
    function addClaimTopic(
        uint256 _topicId, 
        string calldata _name, 
        string calldata _description, 
        uint256 _validityPeriod
    ) external onlyRole(COMPLIANCE_ROLE) {
        require(_topicId > 0, "Invalid topic ID");
        require(bytes(_name).length > 0, "Name cannot be empty");
        require(!claimTopics[_topicId].isActive, "Topic already exists");
        
        claimTopics[_topicId] = ClaimTopic({
            topicId: _topicId,
            name: _name,
            description: _description,
            isRequired: false,
            isActive: true,
            validityPeriod: _validityPeriod
        });
        
        allTopicIds.push(_topicId);
        
        emit ClaimTopicAdded(_topicId, _name);
    }
    
    /**
     * @dev Update existing claim topic
     */
    function updateClaimTopic(
        uint256 _topicId, 
        string calldata _name, 
        string calldata _description, 
        uint256 _validityPeriod
    ) external onlyRole(COMPLIANCE_ROLE) {
        require(claimTopics[_topicId].isActive, "Topic does not exist");
        require(bytes(_name).length > 0, "Name cannot be empty");
        
        claimTopics[_topicId].name = _name;
        claimTopics[_topicId].description = _description;
        claimTopics[_topicId].validityPeriod = _validityPeriod;
        
        emit ClaimTopicUpdated(_topicId, _name);
    }
    
    /**
     * @dev Remove claim topic
     */
    function removeClaimTopic(uint256 _topicId) external onlyRole(COMPLIANCE_ROLE) {
        require(claimTopics[_topicId].isActive, "Topic does not exist");
        require(!claimTopics[_topicId].isRequired, "Cannot remove required topic");
        
        claimTopics[_topicId].isActive = false;
        
        // Remove from allTopicIds
        for (uint i = 0; i < allTopicIds.length; i++) {
            if (allTopicIds[i] == _topicId) {
                allTopicIds[i] = allTopicIds[allTopicIds.length - 1];
                allTopicIds.pop();
                break;
            }
        }
        
        emit ClaimTopicRemoved(_topicId);
    }
    
    /**
     * @dev Set claim topic active status
     */
    function setClaimTopicActive(uint256 _topicId, bool _active) external onlyRole(COMPLIANCE_ROLE) {
        require(claimTopics[_topicId].topicId == _topicId, "Topic does not exist");
        
        claimTopics[_topicId].isActive = _active;
        
        if (!_active && claimTopics[_topicId].isRequired) {
            claimTopics[_topicId].isRequired = false;
            _removeFromRequiredTopics(_topicId);
        }
    }
    
    /**
     * @dev Set claim topic as required
     */
    function setClaimTopicRequired(uint256 _topicId, bool _required) external onlyRole(COMPLIANCE_ROLE) {
        require(claimTopics[_topicId].isActive, "Topic does not exist");
        
        if (_required && !claimTopics[_topicId].isRequired) {
            claimTopics[_topicId].isRequired = true;
            requiredTopics[_topicId] = true;
            requiredTopicIds.push(_topicId);
        } else if (!_required && claimTopics[_topicId].isRequired) {
            claimTopics[_topicId].isRequired = false;
            requiredTopics[_topicId] = false;
            _removeFromRequiredTopics(_topicId);
        }
        
        emit ClaimTopicRequirementSet(_topicId, _required);
    }
    
    /**
     * @dev Check if claim topic is required
     */
    function isClaimTopicRequired(uint256 _topicId) external view returns (bool) {
        return claimTopics[_topicId].isRequired;
    }
    
    /**
     * @dev Get all required claim topics
     */
    function getRequiredClaimTopics() external view returns (uint256[] memory) {
        return requiredTopicIds;
    }
    
    /**
     * @dev Check if claim topic is active
     */
    function isClaimTopicActive(uint256 _topicId) external view returns (bool) {
        return claimTopics[_topicId].isActive;
    }
    
    /**
     * @dev Get claim topic details
     */
    function getClaimTopic(uint256 _topicId) external view returns (ClaimTopic memory) {
        return claimTopics[_topicId];
    }
    
    /**
     * @dev Get all claim topics
     */
    function getAllClaimTopics() external view returns (ClaimTopic[] memory) {
        ClaimTopic[] memory topics = new ClaimTopic[](allTopicIds.length);
        for (uint i = 0; i < allTopicIds.length; i++) {
            topics[i] = claimTopics[allTopicIds[i]];
        }
        return topics;
    }
    
    /**
     * @dev Check if topic ID is valid
     */
    function isValidClaimTopic(uint256 _topicId) external view returns (bool) {
        return claimTopics[_topicId].isActive;
    }
    
    /**
     * @dev Check if user has all required topics
     */
    function hasRequiredTopics(address _user) external view returns (bool) {
        if (address(identityRegistry) == address(0)) return false;
        
        for (uint i = 0; i < requiredTopicIds.length; i++) {
            if (!identityRegistry.hasClaimTopic(_user, requiredTopicIds[i])) {
                return false;
            }
        }
        return true;
    }
    
    /**
     * @dev Get missing required topics for user
     */
    function getMissingTopics(address _user) external view returns (uint256[] memory) {
        if (address(identityRegistry) == address(0)) {
            return requiredTopicIds;
        }
        
        uint256[] memory missing = new uint256[](requiredTopicIds.length);
        uint256 count = 0;
        
        for (uint i = 0; i < requiredTopicIds.length; i++) {
            if (!identityRegistry.hasClaimTopic(_user, requiredTopicIds[i])) {
                missing[count] = requiredTopicIds[i];
                count++;
            }
        }
        
        // Resize array to actual count
        uint256[] memory result = new uint256[](count);
        for (uint i = 0; i < count; i++) {
            result[i] = missing[i];
        }
        
        return result;
    }
    
    /**
     * @dev Check if topic is expired for user
     */
    function isTopicExpired(address _user, uint256 _topicId) external view returns (bool) {
        if (address(identityRegistry) == address(0)) return true;
        
        ClaimTopic memory topic = claimTopics[_topicId];
        if (topic.validityPeriod == 0) return false; // Never expires
        
        IIdentityRegistry.Identity memory identity = identityRegistry.getIdentity(_user);
        return (identity.issuanceDate + topic.validityPeriod) < block.timestamp;
    }
    
    /**
     * @dev Set multiple topics as required
     */
    function setMultipleTopicsRequired(uint256[] calldata _topicIds, bool _required) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        for (uint i = 0; i < _topicIds.length; i++) {
            this.setClaimTopicRequired(_topicIds[i], _required);
        }
    }
    
    /**
     * @dev Validate multiple topics for user
     */
    function validateMultipleTopics(address _user, uint256[] calldata _topicIds) 
        external 
        view 
        returns (bool) 
    {
        if (address(identityRegistry) == address(0)) return false;
        
        for (uint i = 0; i < _topicIds.length; i++) {
            if (!identityRegistry.hasClaimTopic(_user, _topicIds[i])) {
                return false;
            }
        }
        return true;
    }
    
    /**
     * @dev Set identity registry reference
     */
    function setIdentityRegistry(address _identityRegistry) 
        external 
        onlyRole(DEFAULT_ADMIN_ROLE) 
    {
        require(_identityRegistry != address(0), "Invalid registry address");
        identityRegistry = IIdentityRegistry(_identityRegistry);
    }
    
    /**
     * @dev Initialize standard claim topics
     */
    function _initializeStandardTopics() internal {
        // Identity verification topic
        claimTopics[IDENTITY_TOPIC] = ClaimTopic({
            topicId: IDENTITY_TOPIC,
            name: "Identity Verification",
            description: "Basic identity verification (passport, ID)",
            isRequired: true,
            isActive: true,
            validityPeriod: 365 days
        });
        allTopicIds.push(IDENTITY_TOPIC);
        requiredTopics[IDENTITY_TOPIC] = true;
        requiredTopicIds.push(IDENTITY_TOPIC);
        
        // KYC topic
        claimTopics[KYC_TOPIC] = ClaimTopic({
            topicId: KYC_TOPIC,
            name: "KYC Verification",
            description: "Know Your Customer verification",
            isRequired: true,
            isActive: true,
            validityPeriod: 365 days
        });
        allTopicIds.push(KYC_TOPIC);
        requiredTopics[KYC_TOPIC] = true;
        requiredTopicIds.push(KYC_TOPIC);
        
        // Other standard topics (not required by default)
        claimTopics[ACCREDITATION_TOPIC] = ClaimTopic({
            topicId: ACCREDITATION_TOPIC,
            name: "Accredited Investor",
            description: "Accredited investor status verification",
            isRequired: false,
            isActive: true,
            validityPeriod: 365 days
        });
        allTopicIds.push(ACCREDITATION_TOPIC);
        
        claimTopics[RESIDENCE_TOPIC] = ClaimTopic({
            topicId: RESIDENCE_TOPIC,
            name: "Residence Verification",
            description: "Country of residence verification",
            isRequired: false,
            isActive: true,
            validityPeriod: 365 days
        });
        allTopicIds.push(RESIDENCE_TOPIC);
        
        claimTopics[AML_TOPIC] = ClaimTopic({
            topicId: AML_TOPIC,
            name: "AML Verification",
            description: "Anti-Money Laundering verification",
            isRequired: false,
            isActive: true,
            validityPeriod: 365 days
        });
        allTopicIds.push(AML_TOPIC);
    }
    
    /**
     * @dev Remove topic from required topics array
     */
    function _removeFromRequiredTopics(uint256 _topicId) internal {
        for (uint i = 0; i < requiredTopicIds.length; i++) {
            if (requiredTopicIds[i] == _topicId) {
                requiredTopicIds[i] = requiredTopicIds[requiredTopicIds.length - 1];
                requiredTopicIds.pop();
                break;
            }
        }
    }
} 