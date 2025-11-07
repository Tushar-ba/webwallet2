// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title IComplianceRegistry
 * @dev Interface for managing compliance rules and validations
 */
interface IComplianceRegistry {
    
    struct ComplianceRule {
        bytes32 ruleId;
        string description;
        bool isActive;
        uint256 createdAt;
        uint256 updatedAt;
    }
    
    // Events
    event ComplianceRuleAdded(bytes32 indexed ruleId, string description);
    event ComplianceRuleUpdated(bytes32 indexed ruleId, string description);
    event ComplianceRuleRemoved(bytes32 indexed ruleId);
    event TransferComplianceChecked(address indexed from, address indexed to, uint256 value, bool approved);
    event ComplianceViolation(address indexed from, address indexed to, string reason);
    
    // Core compliance functions
    function canTransfer(address _from, address _to, uint256 _value) external view returns (bool, string memory);
    function transferred(address _from, address _to, uint256 _value) external;
    function created(address _to, uint256 _value) external;
    function destroyed(address _from, uint256 _value) external;
    
    // Rule management
    function addComplianceRule(bytes32 _ruleId, string calldata _description) external;
    function updateComplianceRule(bytes32 _ruleId, string calldata _description) external;
    function removeComplianceRule(bytes32 _ruleId) external;
    function isRuleActive(bytes32 _ruleId) external view returns (bool);
    
    // Geographic restrictions
    function setJurisdictionAllowed(bytes32 _jurisdiction, bool _allowed) external;
    function isJurisdictionAllowed(bytes32 _jurisdiction) external view returns (bool);
    function setUserJurisdiction(address _user, bytes32 _jurisdiction) external;
    function getUserJurisdiction(address _user) external view returns (bytes32);
    
    // Transfer limits
    function setMaxTransferAmount(uint256 _amount) external;
    function getMaxTransferAmount() external view returns (uint256);
    function setMinHoldingPeriod(uint256 _period) external;
    function getMinHoldingPeriod() external view returns (uint256);
    
    // Investor restrictions
    function setAccreditedInvestor(address _investor, bool _accredited) external;
    function isAccreditedInvestor(address _investor) external view returns (bool);
    function setInvestorType(address _investor, uint256 _type) external;
    function getInvestorType(address _investor) external view returns (uint256);
} 