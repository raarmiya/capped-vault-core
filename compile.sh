#!/usr/bin/env bash
set -euo pipefail

mkdir -p build
solc --bin --abi --overwrite -o build CappedVault.sol
echo artifacts written to build
