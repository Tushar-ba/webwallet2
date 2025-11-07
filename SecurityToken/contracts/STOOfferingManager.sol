// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

import "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/PausableUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/utils/ReentrancyGuardUpgradeable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/Initializable.sol";
import "@openzeppelin/contracts-upgradeable/proxy/utils/UUPSUpgradeable.sol";

import "./ERC3643Token.sol";
import "./interfaces/IIdentityRegistry.sol";
import "./interfaces/IComplianceRegistry.sol";
import "./interfaces/IIssuerRegistry.sol";

contract STOOfferingManager is
    Initializable,
    AccessControlUpgradeable,
    PausableUpgradeable,
    ReentrancyGuardUpgradeable,
    UUPSUpgradeable
{
    bytes32 public constant OFFERING_ADMIN_ROLE = keccak256("OFFERING_ADMIN_ROLE");
    bytes32 public constant CUSTODIAN_ROLE = keccak256("CUSTODIAN_ROLE");
    bytes32 public constant UPGRADER_ROLE = keccak256("UPGRADER_ROLE");

    enum OfferingStatus {
        Draft,
        Active,
        Closed,
        Finalized,
        Cancelled
    }

    struct STOOffering {
        string name;
        string assetType;
        string metadataURI;
        uint256 pricePerToken;
        uint256 minInvestment;
        uint256 maxInvestment;
        uint256 hardCap;
        uint256 tokensReserved;
        uint256 tokensIssued;
        uint256 startTime;
        uint256 endTime;
        address creator;
        address custodian;
        OfferingStatus status;
    }

    struct STOSubscription {
        uint256 reservedAmount;
        uint256 issuedAmount;
        bool exists;
    }

    ERC3643Token public token;
    IIdentityRegistry public identityRegistry;
    IComplianceRegistry public complianceRegistry;
    IIssuerRegistry public issuerRegistry;

    address public defaultCustodian;
    uint256 public offeringCounter;

    mapping(uint256 => STOOffering) private offerings;
    mapping(uint256 => mapping(address => STOSubscription)) private subscriptions;

    event OfferingCreated(uint256 indexed offeringId, address indexed issuer, string name, uint256 hardCap);
    event OfferingUpdated(uint256 indexed offeringId, string name, uint256 hardCap, uint256 startTime, uint256 endTime);
    event OfferingStatusChanged(uint256 indexed offeringId, OfferingStatus previousStatus, OfferingStatus newStatus);
    event OfferingCustodianUpdated(uint256 indexed offeringId, address indexed custodian);
    event DefaultCustodianUpdated(address indexed custodian);
    event SubscriptionReserved(uint256 indexed offeringId, address indexed investor, uint256 amount);
    event SubscriptionCancelled(uint256 indexed offeringId, address indexed investor, uint256 amount);
    event SubscriptionConfirmed(uint256 indexed offeringId, address indexed investor, uint256 amount, address indexed operator);

    /// @custom:oz-upgrades-unsafe-allow constructor
    constructor() {
        _disableInitializers();
    }

    function initialize(
        address _admin,
        address _token,
        address _identityRegistry,
        address _complianceRegistry,
        address _issuerRegistry
    ) external initializer {
        require(_admin != address(0), "Invalid admin");
        require(_token != address(0), "Invalid token");
        require(_identityRegistry != address(0), "Invalid identity registry");
        require(_complianceRegistry != address(0), "Invalid compliance registry");
        require(_issuerRegistry != address(0), "Invalid issuer registry");

        __AccessControl_init();
        __Pausable_init();
        __ReentrancyGuard_init();
        __UUPSUpgradeable_init();

        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(OFFERING_ADMIN_ROLE, _admin);
        _grantRole(CUSTODIAN_ROLE, _admin);
        _grantRole(UPGRADER_ROLE, _admin);

        token = ERC3643Token(_token);
        identityRegistry = IIdentityRegistry(_identityRegistry);
        complianceRegistry = IComplianceRegistry(_complianceRegistry);
        issuerRegistry = IIssuerRegistry(_issuerRegistry);
    }

    function _authorizeUpgrade(address newImplementation) internal override onlyRole(UPGRADER_ROLE) {}

    function setDefaultCustodian(address _custodian) external onlyRole(OFFERING_ADMIN_ROLE) {
        require(_custodian != address(0), "Invalid custodian");
        require(hasRole(CUSTODIAN_ROLE, _custodian), "Custodian role missing");
        defaultCustodian = _custodian;
        emit DefaultCustodianUpdated(_custodian);
    }

    function pause() external onlyRole(OFFERING_ADMIN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(OFFERING_ADMIN_ROLE) {
        _unpause();
    }

    function createOffering(
        string calldata _name,
        string calldata _assetType,
        string calldata _metadataURI,
        uint256 _pricePerToken,
        uint256 _minInvestment,
        uint256 _maxInvestment,
        uint256 _hardCap,
        uint256 _startTime,
        uint256 _endTime,
        address _custodian
    ) external whenNotPaused nonReentrant returns (uint256) {
        require(bytes(_name).length > 0, "Name required");
        require(_hardCap > 0, "Hard cap required");
        require(_maxInvestment == 0 || _maxInvestment >= _minInvestment, "Invalid caps");
        require(issuerRegistry.canIssueTokens(msg.sender), "Issuer not authorized");

        if (_startTime != 0 && _endTime != 0) {
            require(_endTime > _startTime, "Invalid schedule");
        }
        if (_endTime != 0) {
            require(_endTime > block.timestamp, "End time elapsed");
        }

        address custodian = _custodian == address(0) ? defaultCustodian : _custodian;
        require(custodian != address(0), "Custodian required");
        require(hasRole(CUSTODIAN_ROLE, custodian), "Custodian role missing");

        offeringCounter += 1;
        uint256 offeringId = offeringCounter;

        STOOffering storage offering = offerings[offeringId];
        offering.name = _name;
        offering.assetType = _assetType;
        offering.metadataURI = _metadataURI;
        offering.pricePerToken = _pricePerToken;
        offering.minInvestment = _minInvestment;
        offering.maxInvestment = _maxInvestment;
        offering.hardCap = _hardCap;
        offering.startTime = _startTime;
        offering.endTime = _endTime;
        offering.creator = msg.sender;
        offering.custodian = custodian;
        offering.status = OfferingStatus.Draft;

        emit OfferingCreated(offeringId, msg.sender, _name, _hardCap);
        emit OfferingCustodianUpdated(offeringId, custodian);

        return offeringId;
    }

    function updateOffering(
        uint256 _offeringId,
        string calldata _name,
        string calldata _assetType,
        string calldata _metadataURI,
        uint256 _pricePerToken,
        uint256 _minInvestment,
        uint256 _maxInvestment,
        uint256 _hardCap,
        uint256 _startTime,
        uint256 _endTime
    ) external whenNotPaused {
        STOOffering storage offering = _requireOffering(_offeringId);
        require(_isOfferingOperator(offering, msg.sender), "Not authorized");
        require(offering.status == OfferingStatus.Draft || offering.status == OfferingStatus.Active, "Update locked");
        require(_hardCap >= offering.tokensIssued + offering.tokensReserved, "Hard cap too low");
        require(_maxInvestment == 0 || _maxInvestment >= _minInvestment, "Invalid caps");

        if (_startTime != 0 && _endTime != 0) {
            require(_endTime > _startTime, "Invalid schedule");
        }

        offering.name = _name;
        offering.assetType = _assetType;
        offering.metadataURI = _metadataURI;
        offering.pricePerToken = _pricePerToken;
        offering.minInvestment = _minInvestment;
        offering.maxInvestment = _maxInvestment;
        offering.hardCap = _hardCap;
        offering.startTime = _startTime;
        offering.endTime = _endTime;

        emit OfferingUpdated(_offeringId, _name, _hardCap, _startTime, _endTime);
    }

    function updateOfferingCustodian(uint256 _offeringId, address _custodian) external whenNotPaused {
        require(_custodian != address(0), "Invalid custodian");
        require(hasRole(CUSTODIAN_ROLE, _custodian), "Custodian role missing");

        STOOffering storage offering = _requireOffering(_offeringId);
        require(_isOfferingOperator(offering, msg.sender), "Not authorized");
        require(offering.status != OfferingStatus.Finalized, "Offering finalized");

        offering.custodian = _custodian;

        emit OfferingCustodianUpdated(_offeringId, _custodian);
    }

    function activateOffering(uint256 _offeringId) external whenNotPaused {
        STOOffering storage offering = _requireOffering(_offeringId);
        require(_isOfferingOperator(offering, msg.sender), "Not authorized");
        require(offering.status == OfferingStatus.Draft, "Not draft");
        if (offering.startTime != 0) {
            require(block.timestamp >= offering.startTime, "Not started");
        }
        _setOfferingStatus(_offeringId, offering, OfferingStatus.Active);
    }

    function closeOffering(uint256 _offeringId) external whenNotPaused {
        STOOffering storage offering = _requireOffering(_offeringId);
        require(_isOfferingOperator(offering, msg.sender), "Not authorized");
        require(offering.status == OfferingStatus.Active, "Not active");
        _setOfferingStatus(_offeringId, offering, OfferingStatus.Closed);
    }

    function cancelOffering(uint256 _offeringId) external whenNotPaused {
        STOOffering storage offering = _requireOffering(_offeringId);
        require(msg.sender == offering.creator || hasRole(OFFERING_ADMIN_ROLE, msg.sender), "Not authorized");
        require(offering.status != OfferingStatus.Finalized && offering.status != OfferingStatus.Cancelled, "Offering settled");

        _setOfferingStatus(_offeringId, offering, OfferingStatus.Cancelled);
    }

    function finalizeOffering(uint256 _offeringId) external whenNotPaused {
        STOOffering storage offering = _requireOffering(_offeringId);
        require(_isOfferingOperator(offering, msg.sender), "Not authorized");
        require(offering.status == OfferingStatus.Closed, "Not closed");
        require(offering.tokensReserved == 0, "Pending reservations");

        _setOfferingStatus(_offeringId, offering, OfferingStatus.Finalized);
    }

    function reserveSubscription(uint256 _offeringId, uint256 _amount) external whenNotPaused nonReentrant {
        STOOffering storage offering = _requireOffering(_offeringId);
        require(offering.status == OfferingStatus.Active, "Not active");
        require(_amount > 0, "Amount required");
        require(identityRegistry.isVerified(msg.sender), "Investor not verified");
        require(issuerRegistry.canIssueTokens(offering.creator), "Issuer not authorized");

        if (offering.startTime != 0) {
            require(block.timestamp >= offering.startTime, "Not started");
        }
        if (offering.endTime != 0) {
            require(block.timestamp <= offering.endTime, "Offering ended");
        }

        STOSubscription storage subscription = subscriptions[_offeringId][msg.sender];

        if (offering.minInvestment > 0 && subscription.reservedAmount == 0) {
            require(_amount >= offering.minInvestment, "Below minimum");
        }
        if (offering.maxInvestment > 0) {
            require(subscription.reservedAmount + subscription.issuedAmount + _amount <= offering.maxInvestment, "Exceeds maximum");
        }

        require(
            offering.tokensIssued + offering.tokensReserved + _amount <= offering.hardCap,
            "Exceeds hard cap"
        );

        subscription.reservedAmount += _amount;
        subscription.exists = true;
        offering.tokensReserved += _amount;

        emit SubscriptionReserved(_offeringId, msg.sender, _amount);
    }

    function cancelSubscription(uint256 _offeringId) external whenNotPaused nonReentrant {
        STOOffering storage offering = _requireOffering(_offeringId);
        require(
            offering.status == OfferingStatus.Active ||
                offering.status == OfferingStatus.Closed ||
                offering.status == OfferingStatus.Cancelled,
            "Offering locked"
        );

        STOSubscription storage subscription = subscriptions[_offeringId][msg.sender];
        uint256 reserved = subscription.reservedAmount;
        require(reserved > 0, "No reservation");

        subscription.reservedAmount = 0;
        offering.tokensReserved -= reserved;

        emit SubscriptionCancelled(_offeringId, msg.sender, reserved);
    }

    function confirmSubscription(uint256 _offeringId, address _investor) external whenNotPaused nonReentrant {
        require(_investor != address(0), "Invalid investor");
        STOOffering storage offering = _requireOffering(_offeringId);
        require(_isOfferingOperator(offering, msg.sender), "Not authorized");
        require(
            offering.status == OfferingStatus.Active || offering.status == OfferingStatus.Closed,
            "Offering not accepting"
        );

        STOSubscription storage subscription = subscriptions[_offeringId][_investor];
        uint256 amount = subscription.reservedAmount;
        require(amount > 0, "Nothing to confirm");
        require(identityRegistry.isVerified(_investor), "Investor not verified");

        subscription.reservedAmount = 0;
        subscription.issuedAmount += amount;
        offering.tokensReserved -= amount;
        offering.tokensIssued += amount;

        token.mintFromOffering(offering.creator, _investor, amount);

        emit SubscriptionConfirmed(_offeringId, _investor, amount, msg.sender);
    }

    function getOffering(uint256 _offeringId) external view returns (STOOffering memory) {
        return offerings[_offeringId];
    }

    function getSubscription(uint256 _offeringId, address _investor) external view returns (STOSubscription memory) {
        return subscriptions[_offeringId][_investor];
    }

    function _requireOffering(uint256 _offeringId) internal view returns (STOOffering storage offering) {
        offering = offerings[_offeringId];
        require(offering.creator != address(0), "Offering not found");
    }

    function _isOfferingOperator(STOOffering storage offering, address account) internal view returns (bool) {
        return (
            account == offering.creator ||
            account == offering.custodian ||
            hasRole(OFFERING_ADMIN_ROLE, account) ||
            hasRole(CUSTODIAN_ROLE, account)
        );
    }

    function _setOfferingStatus(
        uint256 _offeringId,
        STOOffering storage offering,
        OfferingStatus _newStatus
    ) internal {
        OfferingStatus previous = offering.status;
        offering.status = _newStatus;
        emit OfferingStatusChanged(_offeringId, previous, _newStatus);
    }
}

