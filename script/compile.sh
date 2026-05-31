#!/usr/bin/env bash
set -euo pipefail

solc_bin="${SOLC_BIN:-solc}"
out_dir="${OUT_DIR:-build}"

mkdir -p "$out_dir"

"$solc_bin" --version
"$solc_bin" --bin --abi --optimize --optimize-runs 200 --overwrite -o "$out_dir" ManualPriceFeed.sol

ls -1 "$out_dir"
