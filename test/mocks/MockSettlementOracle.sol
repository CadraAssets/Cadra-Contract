// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { ISettlementOracle } from "../../src/interfaces/ISettlementOracle.sol";

contract MockSettlementOracle is ISettlementOracle {
    uint256 public priceE18;
    uint48 public observedAt;

    function setObservation(uint256 priceE18_, uint48 observedAt_) external {
        priceE18 = priceE18_;
        observedAt = observedAt_;
    }

    function settlementPrice(uint48, bytes calldata) external view returns (uint256, uint48) {
        return (priceE18, observedAt);
    }
}
