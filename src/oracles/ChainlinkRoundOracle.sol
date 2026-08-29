// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { ISettlementOracle } from "../interfaces/ISettlementOracle.sol";
import { CadraErrors } from "../libraries/CadraErrors.sol";

interface IChainlinkAggregatorV3 {
    function decimals() external view returns (uint8);
    function getRoundData(uint80 roundId)
        external
        view
        returns (uint80 id, int256 answer, uint256 startedAt, uint256 updatedAt, uint80 answeredInRound);
}

/// @title ChainlinkRoundOracle
/// @notice Selects the first Chainlink round at or after maturity, preventing caller price cherry-picking.
/// @dev `oracleData` must encode two consecutive round IDs: the final pre-maturity round and first post-maturity round.
contract ChainlinkRoundOracle is ISettlementOracle {
    IChainlinkAggregatorV3 public immutable feed;
    uint8 public immutable feedDecimals;

    constructor(address feed_) {
        if (feed_ == address(0) || feed_.code.length == 0) revert CadraErrors.ZeroAddress();
        uint8 decimals_ = IChainlinkAggregatorV3(feed_).decimals();
        if (decimals_ > 18) revert CadraErrors.UnsupportedDecimals(decimals_);
        feed = IChainlinkAggregatorV3(feed_);
        feedDecimals = decimals_;
    }

    function settlementPrice(uint48 maturity, bytes calldata oracleData)
        external
        view
        returns (uint256 priceE18, uint48 observedAt)
    {
        (uint80 previousRoundId, uint80 settlementRoundId) = abi.decode(oracleData, (uint80, uint80));
        if (previousRoundId == 0 || settlementRoundId != previousRoundId + 1) {
            revert CadraErrors.InvalidOracleObservation();
        }

        (
            uint80 previousId,
            int256 previousAnswer,
            uint256 previousStartedAt,
            uint256 previousUpdatedAt,
            uint80 previousAnsweredInRound
        ) = feed.getRoundData(previousRoundId);
        (
            uint80 settlementId,
            int256 settlementAnswer,
            uint256 settlementStartedAt,
            uint256 settlementUpdatedAt,
            uint80 settlementAnsweredInRound
        ) = feed.getRoundData(settlementRoundId);

        if (
            previousId != previousRoundId || settlementId != settlementRoundId || previousAnswer <= 0
                || settlementAnswer <= 0 || previousUpdatedAt == 0 || settlementUpdatedAt == 0
                || previousStartedAt > previousUpdatedAt || settlementStartedAt > settlementUpdatedAt
                || previousAnsweredInRound < previousRoundId || settlementAnsweredInRound < settlementRoundId
                || previousUpdatedAt >= maturity || settlementUpdatedAt < maturity
                || settlementUpdatedAt > type(uint48).max
        ) revert CadraErrors.InvalidOracleObservation();

        // Positivity and the uint48 bound are checked above.
        // forge-lint: disable-next-line(unsafe-typecast)
        priceE18 = uint256(settlementAnswer) * (10 ** (18 - feedDecimals));
        // forge-lint: disable-next-line(unsafe-typecast)
        observedAt = uint48(settlementUpdatedAt);
    }
}
