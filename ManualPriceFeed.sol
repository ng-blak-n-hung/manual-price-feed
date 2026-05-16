// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

contract ManualPriceFeed {
    struct PricePoint {
        uint256 price;
        uint256 timestamp;
        address reporter;
    }

    event PricePushed(uint256 indexed price, uint256 timestamp, address indexed reporter);

    error NotReporter(address caller);
    error ZeroPrice();
    error PriceOutOfBounds(uint256 price, uint256 minPrice, uint256 maxPrice);
    error NoPriceYet();

    uint256 public constant BPS_DENOMINATOR = 10_000;

    address public owner;
    uint256 public immutable decimals;
    uint256 public minPrice;
    uint256 public maxPrice;

    mapping(address => bool) public isReporter;

    PricePoint private _latest;
    bool private _hasPrice;

    modifier onlyReporter() {
        if (!isReporter[msg.sender]) revert NotReporter(msg.sender);
        _;
    }

    constructor(uint256 decimals_, uint256 minPrice_, uint256 maxPrice_, address reporter_) {
        owner = msg.sender;
        decimals = decimals_;
        minPrice = minPrice_;
        maxPrice = maxPrice_;
        isReporter[reporter_] = true;
    }

    function push(uint256 price) external onlyReporter {
        if (price == 0) revert ZeroPrice();
        if (price < minPrice || price > maxPrice) revert PriceOutOfBounds(price, minPrice, maxPrice);

        _latest = PricePoint({price: price, timestamp: block.timestamp, reporter: msg.sender});
        _hasPrice = true;

        emit PricePushed(price, block.timestamp, msg.sender);
    }

    function latest() external view returns (uint256 price, uint256 timestamp) {
        if (!_hasPrice) revert NoPriceYet();
        return (_latest.price, _latest.timestamp);
    }
}
