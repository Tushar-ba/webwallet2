// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";
import "./interfaces/IIdentityRegistry.sol";
import "./interfaces/IComplianceRegistry.sol";
import "./interfaces/ITransferManagerRegistry.sol";
import "./interfaces/IClaimTopicsRegistry.sol";
import "./interfaces/IIssuerRegistry.sol";

/**
 * @title ERC3643Token
 * @dev Full ERC-3643 compliant security token with modular architecture (Upgradeable)
 */
contract ERC3643Token is 
    Initializable, 
    ERC20Upgradeable, 
    AccessControlUpgradeable, 
    PausableUpgradeable, 
    ReentrancyGuardUpgradeable,
    UUPSUpgradeable 
{
    
    // Role definitions
    bytes32 public constant ISSUER_ROLE = keccak256("ISSUER_ROLE");
    bytes32 public constant COMPLIANCE_ROLE = keccak256("COMPLIANCE_ROLE");
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");
    
    // Token configuration
    uint256 public constant MAX_SUPPLY = 1000000 * 10**18; // 1 million tokens
    uint256 public totalMinted;
    
    // Module contracts
    IIdentityRegistry public identityRegistry;
    IComplianceRegistry public complianceRegistry;
    ITransferManagerRegistry public transferManagerRegistry;
    IClaimTopicsRegistry public claimTopicsRegistry;
    IIssuerRegistry public issuerRegistry;
    address public offeringManager;
    
    // Events - ERC3643 Standard Events
    event TokenMinted(address indexed to, uint256 amount, address indexed issuer);
    event TokenBurned(address indexed from, uint256 amount, address indexed issuer);
    event TokenTransferred(address indexed from, address indexed to, uint256 amount);
    event TokenRevoked(address indexed from, uint256 amount, address indexed issuer);
    event TokenLocked(address indexed user, uint256 amount, uint256 unlockDate);
    
    // Module update events
    event IdentityRegistryUpdated(address indexed newRegistry);
    event ComplianceRegistryUpdated(address indexed newRegistry);
    event TransferManagerRegistryUpdated(address indexed newRegistry);
    event ClaimTopicsRegistryUpdated(address indexed newRegistry);
    event IssuerRegistryUpdated(address indexed newRegistry);
    event OfferingManagerUpdated(address indexed newManager);
    
    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }
    
    function initialize(
        string memory _name,
        string memory _symbol,
        address _admin,
        address _identityRegistry,
        address _complianceRegistry,
        address _transferManagerRegistry,
        address _claimTopicsRegistry,
        address _issuerRegistry
    ) public initializer {
        require(_admin != address(0), "Invalid admin address");
        require(_identityRegistry != address(0), "Invalid identity registry");
        require(_complianceRegistry != address(0), "Invalid compliance registry");
        require(_transferManagerRegistry != address(0), "Invalid transfer manager registry");
        require(_claimTopicsRegistry != address(0), "Invalid claim topics registry");
        require(_issuerRegistry != address(0), "Invalid issuer registry");
        
        __ERC20_init(_name, _symbol);
        __AccessControl_init();
        __Pausable_init();
        __ReentrancyGuard_init();
        __UUPSUpgradeable_init();
        
        // Set up roles
        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(ISSUER_ROLE, _admin);
        _grantRole(COMPLIANCE_ROLE, _admin);
        _grantRole(UPGRADER_ROLE, _admin);
        
        // Initialize module contracts
        identityRegistry = IIdentityRegistry(_identityRegistry);
        complianceRegistry = IComplianceRegistry(_complianceRegistry);
        transferManagerRegistry = ITransferManagerRegistry(_transferManagerRegistry);
        claimTopicsRegistry = IClaimTopicsRegistry(_claimTopicsRegistry);
        issuerRegistry = IIssuerRegistry(_issuerRegistry);
        
        totalMinted = 0;
        offeringManager = address(0);
    }
    
    /**
     * @dev Required by UUPSUpgradeable
     */
    function _authorizeUpgrade(address newImplementation) internal override onlyRole(UPGRADER_ROLE) {}
    
    /**
     * @dev Mint tokens to verified users
     */
    function mint(address _to, uint256 _amount) 
        external 
        onlyRole(ISSUER_ROLE) 
        whenNotPaused 
        nonReentrant 
    {
        require(_to != address(0), "Invalid recipient address");
        require(_amount > 0, "Amount must be greater than 0");
        require(totalMinted + _amount <= MAX_SUPPLY, "Exceeds maximum supply");
        require(issuerRegistry.canIssueTokens(msg.sender), "Issuer not authorized to mint");
        
        // Check identity verification
        require(identityRegistry.isVerified(_to), "Recipient not verified");
        
        // Check compliance for token creation
        complianceRegistry.created(_to, _amount);
        
        // Mint tokens
        totalMinted += _amount;
        _mint(_to, _amount);
        
        emit TokenMinted(_to, _amount, msg.sender);
    }
    
    /**
     * @dev Burn tokens from users
     */
    function burn(address _from, uint256 _amount) 
        external 
        onlyRole(ISSUER_ROLE) 
        whenNotPaused 
        nonReentrant 
    {
        require(_from != address(0), "Invalid address");
        require(_amount > 0, "Amount must be greater than 0");
        require(balanceOf(_from) >= _amount, "Insufficient balance");
        require(issuerRegistry.canIssueTokens(msg.sender), "Issuer not authorized to burn");
        
        // Check compliance for token destruction
        complianceRegistry.destroyed(_from, _amount);
        
        // Burn tokens
        totalMinted -= _amount;
        _burn(_from, _amount);
        
        emit TokenBurned(_from, _amount, msg.sender);
    }
    
    /**
     * @dev Revoke tokens from users (emergency function)
     */
    function revokeTokens(address _from, uint256 _amount) 
        external 
        onlyRole(COMPLIANCE_ROLE) 
        whenNotPaused 
        nonReentrant 
    {
        require(_from != address(0), "Invalid address");
        require(_amount > 0, "Amount must be greater than 0");
        require(balanceOf(_from) >= _amount, "Insufficient balance");
        
        // Burn revoked tokens
        totalMinted -= _amount;
        _burn(_from, _amount);
        
        emit TokenRevoked(_from, _amount, msg.sender);
    }
    
    /**
     * @dev Override transfer function with full ERC-3643 compliance
     */
    function transfer(address _to, uint256 _amount) 
        public 
        virtual 
        override 
        whenNotPaused 
        returns (bool) 
    {
        address from = msg.sender;
        require(_validateTransfer(from, _to, _amount), "Transfer not compliant");
        
        bool success = super.transfer(_to, _amount);
        
        if (success) {
            _postTransferActions(from, _to, _amount);
        }
        
        return success;
    }
    
    /**
     * @dev Override transferFrom function with full ERC-3643 compliance
     */
    function transferFrom(address _from, address _to, uint256 _amount) 
        public 
        virtual 
        override 
        whenNotPaused 
        returns (bool) 
    {
        require(_validateTransfer(_from, _to, _amount), "Transfer not compliant");
        
        bool success = super.transferFrom(_from, _to, _amount);
        
        if (success) {
            _postTransferActions(_from, _to, _amount);
        }
        
        return success;
    }
    
    /**
     * @dev Validate transfer against all compliance modules
     */
    function _validateTransfer(address _from, address _to, uint256 _amount) 
        internal 
        view 
        returns (bool) 
    {
        // Check identity verification
        if (!identityRegistry.isVerified(_from) || !identityRegistry.isVerified(_to)) {
            return false;
        }
        
        // Check compliance rules
        (bool compliant, ) = complianceRegistry.canTransfer(_from, _to, _amount);
        if (!compliant) {
            return false;
        }
        
        // Check transfer managers
        (bool transferAllowed, ) = transferManagerRegistry.canTransfer(_from, _to, _amount);
        if (!transferAllowed) {
            return false;
        }
        
        return true;
    }
    
    /**
     * @dev Post-transfer actions to update compliance state
     */
    function _postTransferActions(address _from, address _to, uint256 _amount) internal {
        // Notify compliance registry
        complianceRegistry.transferred(_from, _to, _amount);
        
        // Notify transfer manager registry
        transferManagerRegistry.transferred(_from, _to, _amount);
        
        emit TokenTransferred(_from, _to, _amount);
    }
    
    /**
     * @dev Check if transfer is valid without executing
     */
    function canTransfer(address _from, address _to, uint256 _amount) 
        external 
        view 
        returns (bool, string memory) 
    {
        if (paused()) {
            return (false, "Contract is paused");
        }
        
        if (!identityRegistry.isVerified(_from)) {
            return (false, "Sender not verified");
        }
        
        if (!identityRegistry.isVerified(_to)) {
            return (false, "Recipient not verified");
        }
        
        (bool compliant, string memory complianceReason) = complianceRegistry.canTransfer(_from, _to, _amount);
        if (!compliant) {
            return (false, complianceReason);
        }
        
        (bool transferAllowed, string memory transferReason) = transferManagerRegistry.canTransfer(_from, _to, _amount);
        if (!transferAllowed) {
            return (false, transferReason);
        }
        
        return (true, "");
    }

    function setOfferingManager(address _offeringManager) external onlyRole(DEFAULT_ADMIN_ROLE) {
        offeringManager = _offeringManager;
        emit OfferingManagerUpdated(_offeringManager);
    }

    function mintFromOffering(address issuer, address _to, uint256 _amount)
        external
        whenNotPaused
        nonReentrant
    {
        require(msg.sender == offeringManager, "Caller not offering manager");
        require(issuer != address(0), "Invalid issuer");
        require(_to != address(0), "Invalid recipient address");
        require(_amount > 0, "Amount must be greater than 0");
        require(hasRole(ISSUER_ROLE, issuer), "Issuer role missing");
        require(issuerRegistry.canIssueTokens(issuer), "Issuer not authorized");
        require(totalMinted + _amount <= MAX_SUPPLY, "Exceeds maximum supply");
        require(identityRegistry.isVerified(_to), "Recipient not verified");

        complianceRegistry.created(_to, _amount);

        totalMinted += _amount;
        _mint(_to, _amount);

        emit TokenMinted(_to, _amount, issuer);
    }
    
    /**
     * @dev Get comprehensive token information
     */
    function getTokenInfo() external view returns (
        uint256 maxSupply,
        uint256 currentSupply,
        uint256 mintedSupply,
        bool isPaused,
        address identityReg,
        address complianceReg,
        address transferManagerReg,
        address claimTopicsReg,
        address issuerReg
    ) {
        return (
            MAX_SUPPLY,
            totalSupply(),
            totalMinted,
            paused(),
            address(identityRegistry),
            address(complianceRegistry),
            address(transferManagerRegistry),
            address(claimTopicsRegistry),
            address(issuerRegistry)
        );
    }
    
    /**
     * @dev Emergency pause function
     */
    function emergencyPause() external onlyRole(COMPLIANCE_ROLE) {
        _pause();
    }
    
    /**
     * @dev Unpause function
     */
    function unpause() external onlyRole(COMPLIANCE_ROLE) {
        _unpause();
    }
    
    // Module update functions (only admin)
    function updateIdentityRegistry(address _newRegistry) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(_newRegistry != address(0), "Invalid registry address");
        identityRegistry = IIdentityRegistry(_newRegistry);
        emit IdentityRegistryUpdated(_newRegistry);
    }
    
    function updateComplianceRegistry(address _newRegistry) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(_newRegistry != address(0), "Invalid registry address");
        complianceRegistry = IComplianceRegistry(_newRegistry);
        emit ComplianceRegistryUpdated(_newRegistry);
    }
    
    function updateTransferManagerRegistry(address _newRegistry) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(_newRegistry != address(0), "Invalid registry address");
        transferManagerRegistry = ITransferManagerRegistry(_newRegistry);
        emit TransferManagerRegistryUpdated(_newRegistry);
    }
    
    function updateClaimTopicsRegistry(address _newRegistry) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(_newRegistry != address(0), "Invalid registry address");
        claimTopicsRegistry = IClaimTopicsRegistry(_newRegistry);
        emit ClaimTopicsRegistryUpdated(_newRegistry);
    }
    
    function updateIssuerRegistry(address _newRegistry) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(_newRegistry != address(0), "Invalid registry address");
        issuerRegistry = IIssuerRegistry(_newRegistry);
        emit IssuerRegistryUpdated(_newRegistry);
    }
} 