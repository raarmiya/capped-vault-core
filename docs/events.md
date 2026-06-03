# Event log notes

The contract emits a small set of events so off-chain indexers can reconstruct balances and admin changes without replaying every call.

## Deposit

`Deposit(address indexed user, uint256 amount, uint256 newBalance, uint256 totalDeposits)`

Emitted after the balance and global total are updated. `newBalance` is the user's active balance, while `totalDeposits` is the vault-wide active total.

## Withdrawal

`Withdrawal(address indexed user, uint256 amount, uint256 newBalance, uint256 totalDeposits)`

Emitted before the native transfer completes. If the transfer fails, the whole transaction reverts and the event is discarded.

## Admin events

- `CapUpdated(previousCap, newCap)`
- `PerUserLimitUpdated(previousLimit, newLimit)`
- `AdminTransferred(previousAdmin, newAdmin)`
- `Paused(account)`
- `Unpaused(account)`

## Indexing notes

Use `user` as the primary topic for deposit and withdrawal streams. The event order within a transaction is deterministic: state events are emitted before the outbound call in `withdraw`, and after state changes in `deposit`.
