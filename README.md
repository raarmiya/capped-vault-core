# capped-vault-core

A single-file Solidity vault that enforces a global deposit cap and a per-user deposit ceiling while emitting events for indexing. The contract keeps accounting in storage, rejects direct transfers, and exposes view helpers for remaining headroom and position inspection.

Compile with a local solc 0.8.20+ installation:

```sh
./compile.sh
```

Artifacts are written to `build/`.
