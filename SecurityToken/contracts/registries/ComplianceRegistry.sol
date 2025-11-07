// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "../interfaces/IComplianceRegistry.sol";
import "../interfaces/IIdentityRegistry.sol";

/**
 * @title ComplianceRegistry
 * @dev Implementation of compliance rules and validation engine (Upgradeable)
 */
contract ComplianceRegistry is 
    Initializable, 
    IComplianceRegistry, 
    AccessControlUpgradeable, 
    UUPSUpgradeable 
{
    
    bytes32 public constant COMPLIANCE_ROLE = keccak256("COMPLIANCE_ROLE");
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");
    
    // Storage
    mapping(bytes32 => ComplianceRule) private complianceRules;
    mapping(bytes32 => bool) private allowedJurisdictions;
    mapping(address => bytes32) private userJurisdictions;
    mapping(address => bool) private accreditedInvestors;
    mapping(address => uint256) private investorTypes;
    mapping(address => uint256) private lastTransferTime;
    
    bytes32[] private allRuleIds;
    
    uint256 public maxTransferAmount;
    uint256 public minHoldingPeriod;
    
    IIdentityRegistry public identityRegistry;
    
    // Investor types
    uint256 public constant RETAIL_INVESTOR = 1;
    uint256 public constant ACCREDITED_INVESTOR = 2;
    uint256 public constant INSTITUTIONAL_INVESTOR = 3;
    
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(address _admin, address _identityRegistry) public initializer {
        require(_admin != address(0), "Invalid admin address");
        require(_identityRegistry != address(0), "Invalid identity registry");
        
        __AccessControl_init();
        __UUPSUpgradeable_init();
        
        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(COMPLIANCE_ROLE, _admin);
        _grantRole(UPGRADER_ROLE, _admin);
        
        identityRegistry = IIdentityRegistry(_identityRegistry);
        
        // Initialize default values
        maxTransferAmount = type(uint256).max; // No limit by default
        minHoldingPeriod = 0; // No holding period by default
        
        // Initialize default jurisdictions
        allowedJurisdictions[keccak256("US")] = true;
        allowedJurisdictions[keccak256("EU")] = true;
        allowedJurisdictions[keccak256("GLOBAL")] = true;
        
        // Add default compliance rules
        _initializeDefaultRules();
    }
    
    /**
     * @dev Required by UUPSUpgradeable
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyRole(UPGRADER_ROLE) {}
    
    /**
     * @dev Check if transfer is compliant
     */
    function canTransfer(address _from, address _to, uint256 _value) 
        external 
        view 
        returns (bool, string memory) 
    {
        // Check identity verification
        if (!identityRegistry.isVerified(_from)) {
            return (false, "Sender not verified");
        }
        
        if (!identityRegistry.isVerified(_to)) {
            return (false, "Recipient not verified");
        }
        
        // Check transfer amount limits
        if (_value > maxTransferAmount) {
            return (false, "Transfer amount exceeds maximum limit");
        }
        
        // Check holding period
        if (minHoldingPeriod > 0 && lastTransferTime[_from] > 0) {
            if (block.timestamp - lastTransferTime[_from] < minHoldingPeriod) {
                return (false, "Minimum holding period not met");
            }
        }
        
        // Check jurisdiction restrictions
        bytes32 fromJurisdiction = userJurisdictions[_from];
        bytes32 toJurisdiction = userJurisdictions[_to];
        
        if (fromJurisdiction != bytes32(0) && !allowedJurisdictions[fromJurisdiction]) {
            return (false, "Sender jurisdiction not allowed");
        }
        
        if (toJurisdiction != bytes32(0) && !allowedJurisdictions[toJurisdiction]) {
            return (false, "Recipient jurisdiction not allowed");
        }
        
        // Check investor type restrictions
        if (!_checkInvestorTypeCompliance(_from, _to, _value)) {
            return (false, "Investor type restrictions not met");
        }
        
        return (true, "");
    }
    
    /**
     * @dev Called after successful transfer
     */
    function transferred(address _from, address _to, uint256 _value) external {
        lastTransferTime[_from] = block.timestamp;
        emit TransferComplianceChecked(_from, _to, _value, true);
    }
    
    /**
     * @dev Called after token creation
     */
    function created(address _to, uint256 _value) external {
        emit TransferComplianceChecked(address(0), _to, _value, true);
    }
    
    /**
     * @dev Called after token destruction
     */
    function destroyed(address _from, uint256 _value) external {
        emit TransferComplianceChecked(_from, address(0), _value, true);
    }
    
    /**
     * @dev Add compliance rule
     */
    function addComplianceRule(bytes32 _ruleId, string calldata _description) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        require(_ruleId != bytes32(0), "Invalid rule ID");
        require(bytes(_description).length > 0, "Description cannot be empty");
        require(!complianceRules[_ruleId].isActive, "Rule already exists");
        
        complianceRules[_ruleId] = ComplianceRule({
            ruleId: _ruleId,
            description: _description,
            isActive: true,
            createdAt: block.timestamp,
            updatedAt: block.timestamp
        });
        
        allRuleIds.push(_ruleId);
        
        emit ComplianceRuleAdded(_ruleId, _description);
    }
    
    /**
     * @dev Update compliance rule
     */
    function updateComplianceRule(bytes32 _ruleId, string calldata _description) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        require(complianceRules[_ruleId].isActive, "Rule does not exist");
        require(bytes(_description).length > 0, "Description cannot be empty");
        
        complianceRules[_ruleId].description = _description;
        complianceRules[_ruleId].updatedAt = block.timestamp;
        
        emit ComplianceRuleUpdated(_ruleId, _description);
    }
    
    /**
     * @dev Remove compliance rule
     */
    function removeComplianceRule(bytes32 _ruleId) external onlyRole(COMPLIANCE_ROLE) {
        require(complianceRules[_ruleId].isActive, "Rule does not exist");
        
        complianceRules[_ruleId].isActive = false;
        
        // Remove from allRuleIds
        for (uint i = 0; i < allRuleIds.length; i++) {
            if (allRuleIds[i] == _ruleId) {
                allRuleIds[i] = allRuleIds[allRuleIds.length - 1];
                allRuleIds.pop();
                break;
            }
        }
        
        emit ComplianceRuleRemoved(_ruleId);
    }
    
    /**
     * @dev Check if rule is active
     */
    function isRuleActive(bytes32 _ruleId) external view returns (bool) {
        return complianceRules[_ruleId].isActive;
    }
    
    /**
     * @dev Set jurisdiction allowed status
     */
    function setJurisdictionAllowed(bytes32 _jurisdiction, bool _allowed) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        allowedJurisdictions[_jurisdiction] = _allowed;
    }
    
    /**
     * @dev Check if jurisdiction is allowed
     */
    function isJurisdictionAllowed(bytes32 _jurisdiction) external view returns (bool) {
        return allowedJurisdictions[_jurisdiction];
    }
    
    /**
     * @dev Set user jurisdiction
     */
    function setUserJurisdiction(address _user, bytes32 _jurisdiction) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        userJurisdictions[_user] = _jurisdiction;
    }
    
    /**
     * @dev Get user jurisdiction
     */
    function getUserJurisdiction(address _user) external view returns (bytes32) {
        return userJurisdictions[_user];
    }
    
    /**
     * @dev Set maximum transfer amount
     */
    function setMaxTransferAmount(uint256 _amount) external onlyRole(COMPLIANCE_ROLE) {
        maxTransferAmount = _amount;
    }
    
    /**
     * @dev Get maximum transfer amount
     */
    function getMaxTransferAmount() external view returns (uint256) {
        return maxTransferAmount;
    }
    
    /**
     * @dev Set minimum holding period
     */
    function setMinHoldingPeriod(uint256 _period) external onlyRole(COMPLIANCE_ROLE) {
        minHoldingPeriod = _period;
    }
    
    /**
     * @dev Get minimum holding period
     */
    function getMinHoldingPeriod() external view returns (uint256) {
        return minHoldingPeriod;
    }
    
    /**
     * @dev Set accredited investor status
     */
    function setAccreditedInvestor(address _investor, bool _accredited) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        accreditedInvestors[_investor] = _accredited;
        if (_accredited) {
            investorTypes[_investor] = ACCREDITED_INVESTOR;
        } else if (investorTypes[_investor] == ACCREDITED_INVESTOR) {
            investorTypes[_investor] = RETAIL_INVESTOR;
        }
    }
    
    /**
     * @dev Check if investor is accredited
     */
    function isAccreditedInvestor(address _investor) external view returns (bool) {
        return accreditedInvestors[_investor];
    }
    
    /**
     * @dev Set investor type
     */
    function setInvestorType(address _investor, uint256 _type) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
    {
        require(_type >= RETAIL_INVESTOR && _type <= INSTITUTIONAL_INVESTOR, "Invalid investor type");
        investorTypes[_investor] = _type;
        
        if (_type == ACCREDITED_INVESTOR || _type == INSTITUTIONAL_INVESTOR) {
            accreditedInvestors[_investor] = true;
        } else {
            accreditedInvestors[_investor] = false;
        }
    }
    
    /**
     * @dev Get investor type
     */
    function getInvestorType(address _investor) external view returns (uint256) {
        return investorTypes[_investor] == 0 ? RETAIL_INVESTOR : investorTypes[_investor];
    }
    
    /**
     * @dev Check investor type compliance
     */
    function _checkInvestorTypeCompliance(address /* _from */, address /* _to */, uint256 /* _value */) 
        internal 
        pure 
        returns (bool) 
    {
        // For now, all investor types can transfer to each other
        // This can be extended with specific rules based on investor types
        return true;
    }
    
    /**
     * @dev Initialize default compliance rules
     */
    function _initializeDefaultRules() internal {
        bytes32 identityRule = keccak256("IDENTITY_VERIFICATION_REQUIRED");
        complianceRules[identityRule] = ComplianceRule({
            ruleId: identityRule,
            description: "All users must have verified identity",
            isActive: true,
            createdAt: block.timestamp,
            updatedAt: block.timestamp
        });
        allRuleIds.push(identityRule);
        
        bytes32 jurisdictionRule = keccak256("JURISDICTION_RESTRICTIONS");
        complianceRules[jurisdictionRule] = ComplianceRule({
            ruleId: jurisdictionRule,
            description: "Users from restricted jurisdictions cannot transfer",
            isActive: true,
            createdAt: block.timestamp,
            updatedAt: block.timestamp
        });
        allRuleIds.push(jurisdictionRule);
        
        bytes32 transferLimitRule = keccak256("TRANSFER_AMOUNT_LIMITS");
        complianceRules[transferLimitRule] = ComplianceRule({
            ruleId: transferLimitRule,
            description: "Transfer amounts must not exceed maximum limit",
            isActive: true,
            createdAt: block.timestamp,
            updatedAt: block.timestamp
        });
        allRuleIds.push(transferLimitRule);
    }
} 