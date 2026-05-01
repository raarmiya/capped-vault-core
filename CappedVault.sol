// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title CappedVault
/// @notice Deposit vault with a global cap and a per-user lifetime deposit limit.
/// @dev Accounting is internal; native currency is moved with deposit and withdraw.
library VaultMath {
    /// @notice Returns the smaller of two values.
    function min(uint256 a, uint256 b) internal pure returns (uint256) {
        return a < b ? a : b;
    }
}

contract CappedVault {
    struct UserPosition {
        uint256 balance;
        uint256 totalDeposited;
        uint256 lastDepositAt;
    }

    /// @notice Address allowed to change caps and pause deposits.
    address public admin;
    /// @notice Maximum total native currency held by the vault.
    uint256 public cap;
    /// @notice Maximum lifetime deposits for any single address.
    uint256 public perUserLimit;
    /// @notice Sum of all user balances currently held.
    uint256 public totalDeposits;
    /// @notice When true, deposits are rejected but withdrawals remain open.
    bool public paused;

    mapping(address => UserPosition) private _positions;

    event Deposit(address indexed user, uint256 amount, uint256 newBalance, uint256 totalDeposits);
    event Withdrawal(address indexed user, uint256 amount, uint256 newBalance, uint256 totalDeposits);
    event CapUpdated(uint256 previousCap, uint256 newCap);
    event PerUserLimitUpdated(uint256 previousLimit, uint256 newLimit);
    event AdminTransferred(address indexed previousAdmin, address indexed newAdmin);
    event Paused(address indexed account);
    event Unpaused(address indexed account);

    error ZeroAmount();
    error ZeroAddress();
    error DirectDepositDisabled();
    error MsgValueMismatch(uint256 expected, uint256 received);
    error DepositsPaused();
    error CapExceeded(uint256 capValue, uint256 attemptedTotal);
    error UserLimitExceeded(uint256 limit, uint256 attemptedTotal);
    error CapBelowTotal(uint256 requestedCap, uint256 currentTotal);
    error InvalidCap();
    error InvalidUserLimit();
    error InsufficientBalance(uint256 available, uint256 requested);
    error TransferFailed();
    error NotAdmin(address caller);

    modifier onlyAdmin() {
        if (msg.sender != admin) revert NotAdmin(msg.sender);
        _;
    }

    modifier whenNotPaused() {
        if (paused) revert DepositsPaused();
        _;
    }

    /// @notice Deploys the vault with an initial cap and per-user limit.
    /// @param initialCap Global deposit cap in wei.
    /// @param initialUserLimit Lifetime per-user deposit limit in wei.
    constructor(uint256 initialCap, uint256 initialUserLimit) {
        if (initialCap == 0) revert InvalidCap();
        if (initialUserLimit == 0) revert InvalidUserLimit();
        admin = msg.sender;
        cap = initialCap;
        perUserLimit = initialUserLimit;
        emit AdminTransferred(address(0), msg.sender);
        emit CapUpdated(0, initialCap);
        emit PerUserLimitUpdated(0, initialUserLimit);
    }

    /// @notice Rejects plain native transfers; use deposit instead.
    receive() external payable {
        revert DirectDepositDisabled();
    }

    /// @notice Deposits native currency for the caller.
    /// @param amount Amount in wei; must equal msg.value.
    /// @return newBalance Caller balance after the deposit.
    function deposit(uint256 amount) external payable whenNotPaused returns (uint256 newBalance) {
        if (amount == 0) revert ZeroAmount();
        if (msg.value != amount) revert MsgValueMismatch(amount, msg.value);

        uint256 attemptedTotal = totalDeposits + amount;
        if (attemptedTotal > cap) revert CapExceeded(cap, attemptedTotal);

        UserPosition storage position = _positions[msg.sender];
        uint256 attemptedUserTotal = position.totalDeposited + amount;
        if (attemptedUserTotal > perUserLimit) {
            revert UserLimitExceeded(perUserLimit, attemptedUserTotal);
        }

        position.balance += amount;
        position.totalDeposited = attemptedUserTotal;
        position.lastDepositAt = block.timestamp;
        totalDeposits = attemptedTotal;

        emit Deposit(msg.sender, amount, position.balance, totalDeposits);
        return position.balance;
    }

    /// @notice Withdraws native currency from the caller balance.
    /// @param amount Amount in wei.
    /// @return newBalance Caller balance after the withdrawal.
    function withdraw(uint256 amount) external returns (uint256 newBalance) {
        if (amount == 0) revert ZeroAmount();

        UserPosition storage position = _positions[msg.sender];
        if (position.balance < amount) revert InsufficientBalance(position.balance, amount);

        position.balance -= amount;
        totalDeposits -= amount;

        emit Withdrawal(msg.sender, amount, position.balance, totalDeposits);

        (bool ok, ) = msg.sender.call{value: amount}(new bytes(0));
        if (!ok) revert TransferFailed();

        return position.balance;
    }

    /// @notice Updates the global deposit cap.
    /// @dev The new cap cannot be below the current total deposits.
    function setCap(uint256 newCap) external onlyAdmin {
        if (newCap == 0) revert InvalidCap();
        if (newCap < totalDeposits) revert CapBelowTotal(newCap, totalDeposits);

        uint256 previous = cap;
        cap = newCap;
        emit CapUpdated(previous, newCap);
    }

    /// @notice Updates the lifetime per-user deposit limit.
    function setPerUserLimit(uint256 newLimit) external onlyAdmin {
        if (newLimit == 0) revert InvalidUserLimit();

        uint256 previous = perUserLimit;
        perUserLimit = newLimit;
        emit PerUserLimitUpdated(previous, newLimit);
    }

    /// @notice Pauses new deposits while leaving withdrawals enabled.
    function pause() external onlyAdmin {
        paused = true;
        emit Paused(msg.sender);
    }

    /// @notice Resumes new deposits.
    function unpause() external onlyAdmin {
        paused = false;
        emit Unpaused(msg.sender);
    }

    /// @notice Transfers admin control to a new address.
    function transferAdmin(address newAdmin) external onlyAdmin {
        if (newAdmin == address(0)) revert ZeroAddress();

        address previous = admin;
        admin = newAdmin;
        emit AdminTransferred(previous, newAdmin);
    }

    /// @notice Returns the remaining global deposit capacity.
    function remainingCap() public view returns (uint256) {
        if (totalDeposits >= cap) return 0;
        return cap - totalDeposits;
    }

    /// @notice Returns the remaining lifetime deposit room for a user.
    function remainingFor(address user) public view returns (uint256) {
        UserPosition storage position = _positions[user];
        if (position.totalDeposited >= perUserLimit) return 0;
        return perUserLimit - position.totalDeposited;
    }

    /// @notice Returns the maximum additional deposit currently accepted for a user.
    function headroom(address user) public view returns (uint256) {
        return VaultMath.min(remainingCap(), remainingFor(user));
    }

    /// @notice Checks whether a deposit would currently be accepted.
    /// @return allowed True when amount is within cap, user limit, and pause state.
    /// @return maxAdditional Maximum amount currently accepted.
    function isDepositAllowed(address user, uint256 amount) external view returns (bool allowed, uint256 maxAdditional) {
        maxAdditional = headroom(user);
        allowed = !paused && amount > 0 && amount <= maxAdditional;
    }

    /// @notice Returns the stored position for one user.
    function positionOf(address user) external view returns (UserPosition memory) {
        return _positions[user];
    }

    /// @notice Returns positions for a batch of users.
    function positionsOf(address[] calldata users) external view returns (UserPosition[] memory result) {
        result = new UserPosition[](users.length);
        for (uint256 i = 0; i < users.length; i++) {
            result[i] = _positions[users[i]];
        }
    }
}
