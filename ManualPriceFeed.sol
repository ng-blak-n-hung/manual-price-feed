// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @title ManualPriceFeed
/// @notice Single-reporter price feed. An authorised address pushes values on
///         chain, readers pull the newest one and can check its age.
/// @dev Self-contained: no imports, no inheritance, solc 0.8.20 or later.
contract ManualPriceFeed {
    /// @notice One stored observation.
    /// @param price Value scaled by `decimals`.
    /// @param timestamp Block timestamp recorded at push time.
    /// @param reporter Address that submitted the value.
    struct PricePoint {
        uint256 price;
        uint256 timestamp;
        address reporter;
    }

    /// @notice Emitted whenever a price is accepted.
    event PricePushed(uint256 indexed price, uint256 timestamp, address indexed reporter, int256 deviationBps);

    /// @notice Emitted when a push lands outside the configured deviation band.
    event DeviationBreached(uint256 previousPrice, uint256 nextPrice, int256 deviationBps);

    /// @notice Emitted when the owner moves the deviation threshold.
    event DeviationUpdated(uint256 previousBps, uint256 nextBps);

    /// @notice Emitted when the owner moves the accepted price range.
    event BoundsUpdated(uint256 minPrice, uint256 maxPrice);

    /// @notice Emitted when the owner changes the staleness window.
    event MaxAgeUpdated(uint256 previousAge, uint256 nextAge);

    /// @notice Emitted when a reporter is granted or revoked.
    event ReporterUpdated(address indexed reporter, bool allowed);

    /// @notice Emitted when ownership is handed over.
    event OwnershipTransferred(address indexed previousOwner, address indexed nextOwner);

    error NotOwner(address caller);
    error NotReporter(address caller);
    error ZeroAddress();
    error ZeroPrice();
    error PriceOutOfBounds(uint256 price, uint256 minPrice, uint256 maxPrice);
    error InvalidBounds(uint256 minPrice, uint256 maxPrice);
    error InvalidDecimals(uint256 decimals);
    error DeviationTooHigh(uint256 bps);
    error NoPriceYet();
    error EmptyBatch();
    error IndexOutOfRange(uint256 index, uint256 length);
    error SameOwner();

    /// @notice Basis point denominator used for deviation math.
    uint256 public constant BPS_DENOMINATOR = 10_000;

    /// @notice Hard ceiling for the deviation band, 50 percent.
    uint256 public constant MAX_DEVIATION_BPS = 5_000;

    /// @notice Address allowed to administer the feed.
    address public owner;

    /// @notice Exponent used to scale prices, fixed at deployment.
    uint256 public immutable decimals;

    /// @notice Lower bound accepted by `push`.
    uint256 public minPrice;

    /// @notice Upper bound accepted by `push`.
    uint256 public maxPrice;

    /// @notice Deviation band in basis points.
    uint256 public deviationBps;

    /// @notice Age in seconds after which a price is considered stale.
    uint256 public maxAge;

    /// @notice Addresses allowed to push prices.
    mapping(address => bool) public isReporter;

    mapping(uint256 => PricePoint) private _history;

    /// @notice Number of accepted pushes.
    uint256 public historyLength;

    /// @notice Number of pushes that crossed the deviation band.
    uint256 public deviationBreaches;

    PricePoint private _latest;
    bool private _hasPrice;

    modifier onlyOwner() {
        if (msg.sender != owner) revert NotOwner(msg.sender);
        _;
    }

    modifier onlyReporter() {
        if (!isReporter[msg.sender]) revert NotReporter(msg.sender);
        _;
    }

    /// @param decimals_ Scaling exponent, 0 to 18.
    /// @param minPrice_ Lower accepted price bound, must be non zero.
    /// @param maxPrice_ Upper accepted price bound, above `minPrice_`.
    /// @param deviationBps_ Informational band in basis points.
    /// @param maxAge_ Staleness window in seconds.
    /// @param reporter_ First address allowed to push.
    constructor(
        uint256 decimals_,
        uint256 minPrice_,
        uint256 maxPrice_,
        uint256 deviationBps_,
        uint256 maxAge_,
        address reporter_
    ) {
        if (reporter_ == address(0)) revert ZeroAddress();
        if (decimals_ > 18) revert InvalidDecimals(decimals_);
        if (minPrice_ == 0 || maxPrice_ <= minPrice_) revert InvalidBounds(minPrice_, maxPrice_);
        if (deviationBps_ > MAX_DEVIATION_BPS) revert DeviationTooHigh(deviationBps_);

        owner = msg.sender;
        decimals = decimals_;
        minPrice = minPrice_;
        maxPrice = maxPrice_;
        deviationBps = deviationBps_;
        maxAge = maxAge_;

        isReporter[reporter_] = true;

        emit OwnershipTransferred(address(0), msg.sender);
        emit ReporterUpdated(reporter_, true);
    }

    /// @notice Push a single price.
    /// @param price Value scaled by `decimals`.
    /// @return deviation Signed distance from the previous price in basis points.
    function push(uint256 price) external onlyReporter returns (int256 deviation) {
        deviation = _store(price);
    }

    /// @notice Push several prices in one transaction, oldest first.
    /// @param prices Values scaled by `decimals`.
    /// @return deviations Signed distances from the previous price, one per entry.
    function pushBatch(uint256[] calldata prices) external onlyReporter returns (int256[] memory deviations) {
        uint256 count = prices.length;
        if (count == 0) revert EmptyBatch();

        deviations = new int256[](count);
        for (uint256 i = 0; i < count; ++i) {
            deviations[i] = _store(prices[i]);
        }
    }

    /// @notice Newest price and the timestamp it was recorded at.
    function latest() external view returns (uint256 price, uint256 timestamp) {
        if (!_hasPrice) revert NoPriceYet();
        return (_latest.price, _latest.timestamp);
    }

    /// @notice Newest price with reporter metadata.
    function latestPoint() external view returns (PricePoint memory) {
        if (!_hasPrice) revert NoPriceYet();
        return _latest;
    }

    /// @notice Historical point by index, zero being the first accepted push.
    /// @param index Position in the append-only history.
    function pointAt(uint256 index) external view returns (PricePoint memory) {
        if (index >= historyLength) revert IndexOutOfRange(index, historyLength);
        return _history[index];
    }

    /// @notice True when no price exists or the newest one is older than `maxAge`.
    function isStale() external view returns (bool) {
        if (!_hasPrice) return true;
        return block.timestamp - _latest.timestamp > maxAge;
    }

    /// @notice Deviation a candidate price would produce, in basis points.
    /// @param price Value scaled by `decimals`.
    function previewDeviation(uint256 price) public view returns (int256) {
        if (!_hasPrice) return 0;
        return _deviation(_latest.price, price);
    }

    /// @notice Replace the deviation band.
    /// @param nextBps New band in basis points, capped at `MAX_DEVIATION_BPS`.
    function setDeviation(uint256 nextBps) external onlyOwner {
        if (nextBps > MAX_DEVIATION_BPS) revert DeviationTooHigh(nextBps);
        emit DeviationUpdated(deviationBps, nextBps);
        deviationBps = nextBps;
    }

    /// @notice Replace the accepted price range.
    /// @param nextMin New lower bound, non zero.
    /// @param nextMax New upper bound, above `nextMin`.
    function setBounds(uint256 nextMin, uint256 nextMax) external onlyOwner {
        if (nextMin == 0 || nextMax <= nextMin) revert InvalidBounds(nextMin, nextMax);
        minPrice = nextMin;
        maxPrice = nextMax;
        emit BoundsUpdated(nextMin, nextMax);
    }

    /// @notice Replace the staleness window.
    /// @param nextAge New window in seconds.
    function setMaxAge(uint256 nextAge) external onlyOwner {
        emit MaxAgeUpdated(maxAge, nextAge);
        maxAge = nextAge;
    }

    /// @notice Grant or revoke push rights.
    /// @param reporter Address to update.
    /// @param allowed Whether the address may push.
    function setReporter(address reporter, bool allowed) external onlyOwner {
        if (reporter == address(0)) revert ZeroAddress();
        isReporter[reporter] = allowed;
        emit ReporterUpdated(reporter, allowed);
    }

    /// @notice Hand administration to another address.
    /// @param nextOwner Address that becomes owner.
    function transferOwnership(address nextOwner) external onlyOwner {
        if (nextOwner == address(0)) revert ZeroAddress();
        if (nextOwner == owner) revert SameOwner();
        emit OwnershipTransferred(owner, nextOwner);
        owner = nextOwner;
    }

    function _store(uint256 price) private returns (int256 deviation) {
        if (price == 0) revert ZeroPrice();
        if (price < minPrice || price > maxPrice) revert PriceOutOfBounds(price, minPrice, maxPrice);

        deviation = previewDeviation(price);
        if (_exceedsBand(deviation)) {
            unchecked {
                deviationBreaches += 1;
            }
            emit DeviationBreached(_latest.price, price, deviation);
        }

        _latest = PricePoint({price: price, timestamp: block.timestamp, reporter: msg.sender});
        _hasPrice = true;
        _history[historyLength] = _latest;
        historyLength += 1;

        emit PricePushed(price, block.timestamp, msg.sender, deviation);
    }

    function _exceedsBand(int256 deviation) private view returns (bool) {
        if (deviation < 0) return uint256(-deviation) > deviationBps;
        return uint256(deviation) > deviationBps;
    }

    function _deviation(uint256 previous, uint256 next) private pure returns (int256) {
        if (previous == next) return 0;
        int256 delta = int256(next) - int256(previous);
        return (delta * int256(BPS_DENOMINATOR)) / int256(previous);
    }
}
