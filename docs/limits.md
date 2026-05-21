# Cap and limit notes

The vault treats the global cap and the per-user limit as separate admission checks. A deposit must satisfy both before any storage is written.

## Global cap

The global cap bounds `totalDeposits`, which is the sum of all active user balances. The contract checks `totalDeposits + amount <= cap` before mutating state. Admin cap updates cannot move the cap below the current total; this keeps existing balances representable.

## Per-user limit

The per-user limit is a lifetime deposit ceiling, not a balance ceiling. Withdrawals reduce `balance` but do not reduce `totalDeposited`. A user who reaches the limit can withdraw and still cannot deposit again unless the admin raises the limit.

## Admission order

1. Reject zero amounts.
2. Reject mismatched `msg.value`.
3. Check the global cap.
4. Check the user limit.
5. Update balance, lifetime total, timestamp, and global total.
6. Emit `Deposit`.

## Edge cases

- A cap equal to the current total leaves no global headroom.
- A user limit below a user's lifetime total leaves no personal headroom.
- Pausing blocks deposits but leaves withdrawals open.
- Direct native transfers revert; deposits must use `deposit(amount)`.
