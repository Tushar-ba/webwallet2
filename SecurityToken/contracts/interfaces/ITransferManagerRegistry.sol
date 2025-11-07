// SPDX-License-Identifier: MIT
pragma solidity ^0.8.28;

/**
 * @title ITransferManagerRegistry
 * @dev Interface for managing different transfer scenarios
 */
interface ITransferManagerRegistry {
    
    struct TransferManager {
        address managerAddress;
        string name;
        bool isActive;
        uint256 priority;
    }
    
    struct LockInfo {
        uint256 lockDate;
        uint256 unlockDate;
        uint256 lockedAmount;
        string reason;
    }
    
    // Events
    event TransferManagerAdded(address indexed manager, string name);
    event TransferManagerRemoved(address indexed manager);
    event TransferManagerUpdated(address indexed manager, bool active);
    event TokensLocked(address indexed user, uint256 amount, uint256 unlockDate);
    event TokensUnlocked(address indexed user, uint256 amount);
    event VestingScheduleSet(address indexed user, uint256 totalAmount, uint256 vestingPeriod);
    
    // Core transfer validation
    function canTransfer(address _from, address _to, uint256 _value) external view returns (bool, string memory);
    function transferred(address _from, address _to, uint256 _value) external;
    
    // Transfer manager management
    function addTransferManager(address _manager, string calldata _name, uint256 _priority) external;
    function removeTransferManager(address _manager) external;
    function setTransferManagerActive(address _manager, bool _active) external;
    function getTransferManagers() external view returns (TransferManager[] memory);
    
    // Lock management
    function lockTokens(address _user, uint256 _amount, uint256 _unlockDate, string calldata _reason) external;
    function unlockTokens(address _user, uint256 _amount) external;
    function getLockedAmount(address _user) external view returns (uint256);
    function getLockInfo(address _user) external view returns (LockInfo memory);
    
    // Vesting management
    function setVestingSchedule(address _user, uint256 _totalAmount, uint256 _vestingPeriod, uint256 _cliffPeriod) external;
    function getVestedAmount(address _user) external view returns (uint256);
    function getVestingInfo(address _user) external view returns (uint256 total, uint256 vested, uint256 remaining);
    
    // Percentage restrictions
    function setMaxTransferPercentage(address _user, uint256 _percentage) external;
    function getMaxTransferPercentage(address _user) external view returns (uint256);
    
    // Count restrictions
    function setMaxDailyTransfers(address _user, uint256 _count) external;
    function getDailyTransferCount(address _user) external view returns (uint256);
    function getMaxDailyTransfers(address _user) external view returns (uint256);
} 