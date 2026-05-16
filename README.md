# manual-price-feed

Manual price feed in a single contract. A reporter pushes a price, the feed
keeps the newest point, readers call `latest()`.

```sh
solc --bin --abi ManualPriceFeed.sol
```
