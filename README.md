# manual-price-feed

Manual price feed. A reporter address pushes a price, the contract checks it
against the configured bounds and deviation band, then keeps it as the latest
point. Readers pull `latest()`; there is no oracle network and nothing to
install.

```sh
git clone https://github.com/ng-blak-n-hung/manual-price-feed
cd manual-price-feed
solc --bin --abi ManualPriceFeed.sol
```

From a console: `feed.push(2450_00000000)` then `feed.latest()`. Deviation is
in basis points and capped at 5000.
