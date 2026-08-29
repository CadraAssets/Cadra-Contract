// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

/// @notice Oracle adapters return an 18-decimal USD price and the timestamp represented by the observation.
interface ISettlementOracle {
    function settlementPrice(uint48 maturity, bytes calldata oracleData)
        external
        returns (uint256 priceE18, uint48 observedAt);
}
