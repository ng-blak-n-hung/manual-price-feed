# gas notes

Numbers from `solc 0.8.20`, optimizer on, 200 runs, measured on a local dev
chain with warm slots. Treat them as ballpark, not a spec.

## push

- first accepted push: around 118k gas, it writes `_latest` and the first
  history slot
- later pushes: around 52k gas, the same two slots get rewritten
- `PricePushed` adds roughly 1.9k gas, `DeviationBreached` another 1.6k when
  the band is crossed

## pushBatch

Ten prices in one call land near 400k gas against roughly 520k for ten
separate `push` transactions, mostly because the 21k transaction envelope is
paid once.

## storage

- `_latest` takes three slots: price, timestamp and reporter
- `_history` grows one struct per push and is never pruned
- `deviationBreaches` only costs a full SSTORE on the first breach

## reading

`latest()`, `latestPoint()` and `isStale()` are plain view calls, free off
chain and cheap in a contract.
