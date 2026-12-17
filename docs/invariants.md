# Vault invariants

These invariants are intended to hold after every successful transaction.

## Accounting

- `totalDeposits` equals the sum of all `UserPosition.balance` values.
- `totalDeposits <= cap`.
- `position.totalDeposited <= perUserLimit` for every user.
- `position.totalDeposited >= position.balance`.

## Cap changes

- `setCap` never sets `cap` below `totalDeposits`.
- `setCap` rejects zero.
- `setPerUserLimit` rejects zero.

## Withdrawals

- A withdrawal cannot exceed the caller balance.
- The balance and global total are reduced before the native transfer.
- A failed native transfer reverts the entire transaction.

## Pause state

- `paused` blocks only deposits.
- `withdraw` remains available while paused.
- Only the admin can change pause state.
