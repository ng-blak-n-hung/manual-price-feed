# deploy checklist

1. pick `decimals` for the pair: 8 for USD quotes, 18 for wei-denominated values
2. set `minPrice` and `maxPrice` wide enough for normal volatility but tight
   enough to catch fat fingers
3. pick `deviationBps`; 100 is a 1 percent band, 500 is 5 percent
4. set `maxAge` to the longest gap you expect between reporter runs
5. deploy with the first reporter, then call `setReporter` for the rest
6. hand `owner` to a multisig with `transferOwnership` once the feed is live

## smoke test after deploy

- `latest()` reverts with `NoPriceYet` until the first push
- `push` from a non-reporter reverts with `NotReporter`
- a price outside the bounds reverts with `PriceOutOfBounds`
- `pointAt(0)` returns the first push and `historyLength` matches
- `isStale()` flips after `maxAge` seconds without a push

## keep an eye on

- `deviationBreaches` climbing without a matching price move means the band is
  too tight
- an unchanged `historyLength` after a reported push usually means a reverted
  transaction
