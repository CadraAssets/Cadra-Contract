// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { Test } from "forge-std/Test.sol";
import { ChainlinkRoundOracle } from "../src/oracles/ChainlinkRoundOracle.sol";
import { CadraErrors } from "../src/libraries/CadraErrors.sol";
import { MockAggregatorV3 } from "./mocks/MockAggregatorV3.sol";

contract ChainlinkRoundOracleTest is Test {
    MockAggregatorV3 internal feed;
    ChainlinkRoundOracle internal oracle;

    function setUp() public {
        feed = new MockAggregatorV3(8);
        oracle = new ChainlinkRoundOracle(address(feed));
    }

    function test_UsesFirstConsecutiveRoundAtOrAfterMaturity() public {
        feed.setRound(100, 2499e8, 999, 100);
        feed.setRound(101, 2501e8, 1001, 101);
        (uint256 price, uint48 observedAt) = oracle.settlementPrice(1000, abi.encode(uint80(100), uint80(101)));
        assertEq(price, 2501e18);
        assertEq(observedAt, 1001);
    }

    function test_RejectsNonConsecutiveOrCherryPickedRound() public {
        feed.setRound(100, 2499e8, 999, 100);
        feed.setRound(102, 9999e8, 1001, 102);
        vm.expectRevert(CadraErrors.InvalidOracleObservation.selector);
        oracle.settlementPrice(1000, abi.encode(uint80(100), uint80(102)));
    }

    function test_RejectsRoundWithoutMaturityBoundary() public {
        feed.setRound(100, 2499e8, 1000, 100);
        feed.setRound(101, 2501e8, 1001, 101);
        vm.expectRevert(CadraErrors.InvalidOracleObservation.selector);
        oracle.settlementPrice(1000, abi.encode(uint80(100), uint80(101)));
    }
}
