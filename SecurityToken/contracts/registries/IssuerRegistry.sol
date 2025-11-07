// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "../interfaces/IIssuerRegistry.sol";

/**
 * @title IssuerRegistry
 * @dev Production-grade implementation of issuer management and permissions (Upgradeable)
 */
contract IssuerRegistry is 
    Initializable, 
    IIssuerRegistry, 
    AccessControlUpgradeable, 
    ReentrancyGuardUpgradeable,
    UUPSUpgradeable 
{
    
    bytes32 public constant ISSUER_ADMIN_ROLE = keccak256("ISSUER_ADMIN_ROLE");
    bytes32 public constant ISSUER_MANAGER_ROLE = keccak256("ISSUER_MANAGER_ROLE");
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");
    
    // Storage
    mapping(address => Issuer) private issuers;
    mapping(address => bool) private activeIssuers;
    mapping(address => mapping(bytes32 => bool)) private issuerTopicPermissions;
    mapping(address => mapping(string => bool)) private issuerPermissions;
    
    address[] private issuerAddresses;
    bytes32[] private globalAllowedTopics;
    
    // Enhanced issuer tracking
    mapping(address => uint256) private issuerRegistrationIndex;
    mapping(bytes32 => address[]) private topicIssuers; // Track which issuers can verify each topic
    mapping(string => uint256) private countryIssuerCount; // Track issuers per country
    
    // Events for enhanced functionality
    event IssuerCountryUpdated(address indexed issuer, string oldCountry, string newCountry);
    event GlobalTopicAdded(bytes32 indexed topic);
    event GlobalTopicRemoved(bytes32 indexed topic);
    event IssuerAuditEvent(address indexed issuer, string action, address indexed actor);
    
    // Constants for permissions
    string public constant PERMISSION_ISSUE_TOKENS = "ISSUE_TOKENS";
    string public constant PERMISSION_VERIFY_IDENTITIES = "VERIFY_IDENTITIES";
    string public constant PERMISSION_SET_COMPLIANCE = "SET_COMPLIANCE";
    string public constant PERMISSION_MANAGE_TRANSFERS = "MANAGE_TRANSFERS";
    string public constant PERMISSION_REVOKE_TOKENS = "REVOKE_TOKENS";
    
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address _admin) public initializer {
        require(_admin != address(0), "Invalid admin address");
        
        __AccessControl_init();
        __ReentrancyGuard_init();
        __UUPSUpgradeable_init();
        
        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(ISSUER_ADMIN_ROLE, _admin);
        _grantRole(ISSUER_MANAGER_ROLE, _admin);
        _grantRole(UPGRADER_ROLE, _admin);
        
        // Initialize global allowed topics
        _initializeGlobalTopics();
        
        // Register admin as default issuer with full permissions
        _registerDefaultIssuer(_admin);
    }
    
    /**
     * @dev Required by UUPSUpgradeable
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyRole(UPGRADER_ROLE) {}
    
    /**
     * @dev Register a new issuer with comprehensive setup
     */
    function registerIssuer(
        address _issuer,
        string calldata _name,
        string calldata _country,
        bool _canIssueTokens,
        bool _canVerifyIdentities,
        bool _canSetCompliance
    ) external onlyRole(ISSUER_ADMIN_ROLE) nonReentrant {
        require(_issuer != address(0), "Invalid issuer address");
        require(bytes(_name).length > 0, "Name cannot be empty");
        require(bytes(_country).length > 0, "Country cannot be empty");
        require(!issuers[_issuer].isActive, "Issuer already exists");
        
        // Create default topics array
        bytes32[] memory defaultTopics = new bytes32[](2);
        defaultTopics[0] = keccak256("IDENTITY");
        defaultTopics[1] = keccak256("KYC");
        
        issuers[_issuer] = Issuer({
            issuerAddress: _issuer,
            name: _name,
            country: _country,
            isActive: true,
            canIssueTokens: _canIssueTokens,
            canVerifyIdentities: _canVerifyIdentities,
            canSetCompliance: _canSetCompliance,
            registrationDate: block.timestamp,
            allowedTopics: defaultTopics
        });
        
        // Set up permissions
        issuerPermissions[_issuer][PERMISSION_ISSUE_TOKENS] = _canIssueTokens;
        issuerPermissions[_issuer][PERMISSION_VERIFY_IDENTITIES] = _canVerifyIdentities;
        issuerPermissions[_issuer][PERMISSION_SET_COMPLIANCE] = _canSetCompliance;
        
        // Update tracking
        activeIssuers[_issuer] = true;
        issuerRegistrationIndex[_issuer] = issuerAddresses.length;
        issuerAddresses.push(_issuer);
        countryIssuerCount[_country]++;
        
        // Set up topic permissions
        for (uint i = 0; i < defaultTopics.length; i++) {
            issuerTopicPermissions[_issuer][defaultTopics[i]] = true;
            topicIssuers[defaultTopics[i]].push(_issuer);
        }
        
        emit IssuerRegistered(_issuer, _name);
        emit IssuerAuditEvent(_issuer, "REGISTERED", msg.sender);
    }
    
    /**
     * @dev Update issuer information with enhanced tracking
     */
    function updateIssuer(
        address _issuer,
        string calldata _name,
        string calldata _country
    ) external onlyRole(ISSUER_ADMIN_ROLE) nonReentrant {
        require(issuers[_issuer].isActive, "Issuer does not exist");
        require(bytes(_name).length > 0, "Name cannot be empty");
        require(bytes(_country).length > 0, "Country cannot be empty");
        
        string memory oldCountry = issuers[_issuer].country;
        
        // Update country tracking if changed
        if (keccak256(bytes(oldCountry)) != keccak256(bytes(_country))) {
            countryIssuerCount[oldCountry]--;
            countryIssuerCount[_country]++;
            emit IssuerCountryUpdated(_issuer, oldCountry, _country);
        }
        
        issuers[_issuer].name = _name;
        issuers[_issuer].country = _country;
        
        emit IssuerUpdated(_issuer, _name);
        emit IssuerAuditEvent(_issuer, "UPDATED", msg.sender);
    }
    
    /**
     * @dev Revoke an issuer with cleanup
     */
    function revokeIssuer(address _issuer) external onlyRole(ISSUER_ADMIN_ROLE) nonReentrant {
        require(issuers[_issuer].isActive, "Issuer does not exist");
        
        // Deactivate issuer
        issuers[_issuer].isActive = false;
        activeIssuers[_issuer] = false;
        
        // Update country count
        countryIssuerCount[issuers[_issuer].country]--;
        
        // Clear all permissions
        _clearAllPermissions(_issuer);
        
        // Remove from topic issuers
        bytes32[] memory topics = issuers[_issuer].allowedTopics;
        for (uint i = 0; i < topics.length; i++) {
            _removeIssuerFromTopic(_issuer, topics[i]);
        }
        
        emit IssuerRevoked(_issuer);
        emit IssuerAuditEvent(_issuer, "REVOKED", msg.sender);
    }
    
    /**
     * @dev Set issuer active status
     */
    function setIssuerActive(address _issuer, bool _active) external onlyRole(ISSUER_ADMIN_ROLE) {
        require(issuers[_issuer].issuerAddress == _issuer, "Issuer does not exist");
        
        issuers[_issuer].isActive = _active;
        activeIssuers[_issuer] = _active;
        
        emit IssuerAuditEvent(_issuer, _active ? "ACTIVATED" : "DEACTIVATED", msg.sender);
    }
    
    /**
     * @dev Set specific issuer permission
     */
    function setIssuerPermission(address _issuer, string calldata _permission, bool _granted) 
        external 
        onlyRole(ISSUER_MANAGER_ROLE) 
    {
        require(issuers[_issuer].isActive, "Issuer does not exist");
        require(_isValidPermission(_permission), "Invalid permission");
        
        issuerPermissions[_issuer][_permission] = _granted;
        
        // Update legacy boolean fields for backward compatibility
        if (keccak256(bytes(_permission)) == keccak256(bytes(PERMISSION_ISSUE_TOKENS))) {
            issuers[_issuer].canIssueTokens = _granted;
        } else if (keccak256(bytes(_permission)) == keccak256(bytes(PERMISSION_VERIFY_IDENTITIES))) {
            issuers[_issuer].canVerifyIdentities = _granted;
        } else if (keccak256(bytes(_permission)) == keccak256(bytes(PERMISSION_SET_COMPLIANCE))) {
            issuers[_issuer].canSetCompliance = _granted;
        }
        
        emit IssuerPermissionSet(_issuer, _permission, _granted);
        emit IssuerAuditEvent(_issuer, string(abi.encodePacked("PERMISSION_", _permission)), msg.sender);
    }
    
    /**
     * @dev Set multiple permissions at once for efficiency
     */
    function setMultipleIssuerPermissions(
        address _issuer,
        string[] calldata _permissions,
        bool[] calldata _granted
    ) external onlyRole(ISSUER_MANAGER_ROLE) nonReentrant {
        require(_permissions.length == _granted.length, "Arrays length mismatch");
        require(issuers[_issuer].isActive, "Issuer does not exist");
        
        for (uint i = 0; i < _permissions.length; i++) {
            require(_isValidPermission(_permissions[i]), "Invalid permission");
            issuerPermissions[_issuer][_permissions[i]] = _granted[i];
            emit IssuerPermissionSet(_issuer, _permissions[i], _granted[i]);
        }
        
        emit IssuerAuditEvent(_issuer, "BULK_PERMISSIONS_UPDATE", msg.sender);
    }
    
    /**
     * @dev Add topic to issuer with global validation
     */
    function addIssuerTopic(address _issuer, bytes32 _topic) 
        external 
        onlyRole(ISSUER_MANAGER_ROLE) 
        nonReentrant 
    {
        require(issuers[_issuer].isActive, "Issuer does not exist");
        require(_isGloballyAllowedTopic(_topic), "Topic not globally allowed");
        require(!issuerTopicPermissions[_issuer][_topic], "Topic already assigned");
        
        issuerTopicPermissions[_issuer][_topic] = true;
        issuers[_issuer].allowedTopics.push(_topic);
        topicIssuers[_topic].push(_issuer);
        
        emit IssuerTopicAdded(_issuer, _topic);
        emit IssuerAuditEvent(_issuer, "TOPIC_ADDED", msg.sender);
    }
    
    /**
     * @dev Remove topic from issuer
     */
    function removeIssuerTopic(address _issuer, bytes32 _topic) 
        external 
        onlyRole(ISSUER_MANAGER_ROLE) 
        nonReentrant 
    {
        require(issuers[_issuer].isActive, "Issuer does not exist");
        require(issuerTopicPermissions[_issuer][_topic], "Topic not assigned");
        
        issuerTopicPermissions[_issuer][_topic] = false;
        
        // Remove from allowedTopics array
        bytes32[] storage topics = issuers[_issuer].allowedTopics;
        for (uint i = 0; i < topics.length; i++) {
            if (topics[i] == _topic) {
                topics[i] = topics[topics.length - 1];
                topics.pop();
                break;
            }
        }
        
        // Remove from topicIssuers
        _removeIssuerFromTopic(_issuer, _topic);
        
        emit IssuerTopicRemoved(_issuer, _topic);
        emit IssuerAuditEvent(_issuer, "TOPIC_REMOVED", msg.sender);
    }
    
    /**
     * @dev Add multiple topics to issuer efficiently
     */
    function addMultipleIssuerTopics(address _issuer, bytes32[] calldata _topics) 
        external 
        onlyRole(ISSUER_MANAGER_ROLE) 
        nonReentrant 
    {
        require(issuers[_issuer].isActive, "Issuer does not exist");
        
        for (uint i = 0; i < _topics.length; i++) {
            bytes32 topic = _topics[i];
            require(_isGloballyAllowedTopic(topic), "Topic not globally allowed");
            
            if (!issuerTopicPermissions[_issuer][topic]) {
                issuerTopicPermissions[_issuer][topic] = true;
                issuers[_issuer].allowedTopics.push(topic);
                topicIssuers[topic].push(_issuer);
                emit IssuerTopicAdded(_issuer, topic);
            }
        }
        
        emit IssuerAuditEvent(_issuer, "BULK_TOPICS_ADDED", msg.sender);
    }
    
    // View functions
    
    /**
     * @dev Check if issuer can issue tokens
     */
    function canIssueTokens(address _issuer) external view returns (bool) {
        return issuers[_issuer].isActive && 
               (issuers[_issuer].canIssueTokens || issuerPermissions[_issuer][PERMISSION_ISSUE_TOKENS]);
    }
    
    /**
     * @dev Check if issuer can verify identities
     */
    function canVerifyIdentities(address _issuer) external view returns (bool) {
        return issuers[_issuer].isActive && 
               (issuers[_issuer].canVerifyIdentities || issuerPermissions[_issuer][PERMISSION_VERIFY_IDENTITIES]);
    }
    
    /**
     * @dev Check if issuer can set compliance
     */
    function canSetCompliance(address _issuer) external view returns (bool) {
        return issuers[_issuer].isActive && 
               (issuers[_issuer].canSetCompliance || issuerPermissions[_issuer][PERMISSION_SET_COMPLIANCE]);
    }
    
    /**
     * @dev Check if issuer can verify specific topic
     */
    function canIssuerVerifyTopic(address _issuer, bytes32 _topic) external view returns (bool) {
        return issuers[_issuer].isActive && issuerTopicPermissions[_issuer][_topic];
    }
    
    /**
     * @dev Get issuer's allowed topics
     */
    function getIssuerTopics(address _issuer) external view returns (bytes32[] memory) {
        return issuers[_issuer].allowedTopics;
    }
    
    /**
     * @dev Check if issuer is valid (exists)
     */
    function isValidIssuer(address _issuer) external view returns (bool) {
        return issuers[_issuer].issuerAddress == _issuer;
    }
    
    /**
     * @dev Check if issuer is active
     */
    function isActiveIssuer(address _issuer) external view returns (bool) {
        return activeIssuers[_issuer];
    }
    
    /**
     * @dev Get issuer information
     */
    function getIssuer(address _issuer) external view returns (Issuer memory) {
        return issuers[_issuer];
    }
    
    /**
     * @dev Get all issuers
     */
    function getAllIssuers() external view returns (Issuer[] memory) {
        Issuer[] memory allIssuers = new Issuer[](issuerAddresses.length);
        for (uint i = 0; i < issuerAddresses.length; i++) {
            allIssuers[i] = issuers[issuerAddresses[i]];
        }
        return allIssuers;
    }
    
    /**
     * @dev Get active issuers only
     */
    function getActiveIssuers() external view returns (address[] memory) {
        uint256 activeCount = 0;
        for (uint i = 0; i < issuerAddresses.length; i++) {
            if (activeIssuers[issuerAddresses[i]]) {
                activeCount++;
            }
        }
        
        address[] memory activeIssuersList = new address[](activeCount);
        uint256 index = 0;
        for (uint i = 0; i < issuerAddresses.length; i++) {
            if (activeIssuers[issuerAddresses[i]]) {
                activeIssuersList[index] = issuerAddresses[i];
                index++;
            }
        }
        
        return activeIssuersList;
    }
    
    /**
     * @dev Get issuers by country
     */
    function getIssuersByCountry(string calldata _country) external view returns (address[] memory) {
        uint256 count = 0;
        for (uint i = 0; i < issuerAddresses.length; i++) {
            if (keccak256(bytes(issuers[issuerAddresses[i]].country)) == keccak256(bytes(_country)) 
                && activeIssuers[issuerAddresses[i]]) {
                count++;
            }
        }
        
        address[] memory countryIssuers = new address[](count);
        uint256 index = 0;
        for (uint i = 0; i < issuerAddresses.length; i++) {
            if (keccak256(bytes(issuers[issuerAddresses[i]].country)) == keccak256(bytes(_country)) 
                && activeIssuers[issuerAddresses[i]]) {
                countryIssuers[index] = issuerAddresses[i];
                index++;
            }
        }
        
        return countryIssuers;
    }
    
    /**
     * @dev Get issuers who can verify a specific topic
     */
    function getTopicIssuers(bytes32 _topic) external view returns (address[] memory) {
        return topicIssuers[_topic];
    }
    
    // Admin functions
    
    /**
     * @dev Add global allowed topic
     */
    function addGlobalTopic(bytes32 _topic) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(!_isGloballyAllowedTopic(_topic), "Topic already exists");
        globalAllowedTopics.push(_topic);
        emit GlobalTopicAdded(_topic);
    }
    
    /**
     * @dev Remove global allowed topic
     */
    function removeGlobalTopic(bytes32 _topic) external onlyRole(DEFAULT_ADMIN_ROLE) {
        for (uint i = 0; i < globalAllowedTopics.length; i++) {
            if (globalAllowedTopics[i] == _topic) {
                globalAllowedTopics[i] = globalAllowedTopics[globalAllowedTopics.length - 1];
                globalAllowedTopics.pop();
                emit GlobalTopicRemoved(_topic);
                return;
            }
        }
        revert("Topic not found");
    }
    
    /**
     * @dev Get all globally allowed topics
     */
    function getGlobalTopics() external view returns (bytes32[] memory) {
        return globalAllowedTopics;
    }
    
    // Internal functions
    
    /**
     * @dev Initialize global allowed topics
     */
    function _initializeGlobalTopics() internal {
        globalAllowedTopics.push(keccak256("IDENTITY"));
        globalAllowedTopics.push(keccak256("KYC"));
        globalAllowedTopics.push(keccak256("ACCREDITATION"));
        globalAllowedTopics.push(keccak256("RESIDENCE"));
        globalAllowedTopics.push(keccak256("NATIONALITY"));
        globalAllowedTopics.push(keccak256("AML"));
        globalAllowedTopics.push(keccak256("PROFESSIONAL_LICENSE"));
        globalAllowedTopics.push(keccak256("TAX_STATUS"));
    }
    
    /**
     * @dev Register default admin issuer
     */
    function _registerDefaultIssuer(address _admin) internal {
        bytes32[] memory allTopics = new bytes32[](8);
        allTopics[0] = keccak256("IDENTITY");
        allTopics[1] = keccak256("KYC");
        allTopics[2] = keccak256("ACCREDITATION");
        allTopics[3] = keccak256("RESIDENCE");
        allTopics[4] = keccak256("NATIONALITY");
        allTopics[5] = keccak256("AML");
        allTopics[6] = keccak256("PROFESSIONAL_LICENSE");
        allTopics[7] = keccak256("TAX_STATUS");
        
        issuers[_admin] = Issuer({
            issuerAddress: _admin,
            name: "Default Admin Issuer",
            country: "GLOBAL",
            isActive: true,
            canIssueTokens: true,
            canVerifyIdentities: true,
            canSetCompliance: true,
            registrationDate: block.timestamp,
            allowedTopics: allTopics
        });
        
        // Set all permissions
        issuerPermissions[_admin][PERMISSION_ISSUE_TOKENS] = true;
        issuerPermissions[_admin][PERMISSION_VERIFY_IDENTITIES] = true;
        issuerPermissions[_admin][PERMISSION_SET_COMPLIANCE] = true;
        issuerPermissions[_admin][PERMISSION_MANAGE_TRANSFERS] = true;
        issuerPermissions[_admin][PERMISSION_REVOKE_TOKENS] = true;
        
        activeIssuers[_admin] = true;
        issuerAddresses.push(_admin);
        countryIssuerCount["GLOBAL"]++;
        
        // Set topic permissions
        for (uint i = 0; i < allTopics.length; i++) {
            issuerTopicPermissions[_admin][allTopics[i]] = true;
            topicIssuers[allTopics[i]].push(_admin);
        }
        
        emit IssuerRegistered(_admin, "Default Admin Issuer");
    }
    
    /**
     * @dev Check if permission is valid
     */
    function _isValidPermission(string memory _permission) internal pure returns (bool) {
        return (keccak256(bytes(_permission)) == keccak256(bytes(PERMISSION_ISSUE_TOKENS)) ||
                keccak256(bytes(_permission)) == keccak256(bytes(PERMISSION_VERIFY_IDENTITIES)) ||
                keccak256(bytes(_permission)) == keccak256(bytes(PERMISSION_SET_COMPLIANCE)) ||
                keccak256(bytes(_permission)) == keccak256(bytes(PERMISSION_MANAGE_TRANSFERS)) ||
                keccak256(bytes(_permission)) == keccak256(bytes(PERMISSION_REVOKE_TOKENS)));
    }
    
    /**
     * @dev Check if topic is globally allowed
     */
    function _isGloballyAllowedTopic(bytes32 _topic) internal view returns (bool) {
        for (uint i = 0; i < globalAllowedTopics.length; i++) {
            if (globalAllowedTopics[i] == _topic) {
                return true;
            }
        }
        return false;
    }
    
    /**
     * @dev Remove issuer from topic issuers list
     */
    function _removeIssuerFromTopic(address _issuer, bytes32 _topic) internal {
        address[] storage issuersForTopic = topicIssuers[_topic];
        for (uint i = 0; i < issuersForTopic.length; i++) {
            if (issuersForTopic[i] == _issuer) {
                issuersForTopic[i] = issuersForTopic[issuersForTopic.length - 1];
                issuersForTopic.pop();
                break;
            }
        }
    }
    
    /**
     * @dev Clear all permissions for issuer
     */
    function _clearAllPermissions(address _issuer) internal {
        issuerPermissions[_issuer][PERMISSION_ISSUE_TOKENS] = false;
        issuerPermissions[_issuer][PERMISSION_VERIFY_IDENTITIES] = false;
        issuerPermissions[_issuer][PERMISSION_SET_COMPLIANCE] = false;
        issuerPermissions[_issuer][PERMISSION_MANAGE_TRANSFERS] = false;
        issuerPermissions[_issuer][PERMISSION_REVOKE_TOKENS] = false;
        
        issuers[_issuer].canIssueTokens = false;
        issuers[_issuer].canVerifyIdentities = false;
        issuers[_issuer].canSetCompliance = false;
    }
} 