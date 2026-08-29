// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { Test } from "forge-std/Test.sol";
import { ChainlinkDataStreamsOracle } from "../src/oracles/ChainlinkDataStreamsOracle.sol";
import { CadraErrors } from "../src/libraries/CadraErrors.sol";
import { MockVerifierProxy } from "./mocks/MockVerifierProxy.sol";

contract ChainlinkDataStreamsOracleTest is Test {
    bytes32 internal constant FEED_ID = keccak256("ETH/USD");
    MockVerifierProxy internal verifier;
    ChainlinkDataStreamsOracle internal oracle;

    function setUp() public {
        verifier = new MockVerifierProxy();
        oracle = new ChainlinkDataStreamsOracle(address(verifier), FEED_ID, 8, 3);
    }

    function test_VerifiesV3ReportContainingMaturity() public {
        verifier.setResponse(
            abi.encode(
                ChainlinkDataStreamsOracle.ReportV3({
                    feedId: FEED_ID,
                    validFromTimestamp: 999,
                    observationsTimestamp: 1001,
                    nativeFee: 0,
                    linkFee: 0,
                    expiresAt: 1100,
                    price: 2500e8,
                    bid: 2499e8,
                    ask: 2501e8
                })
            )
        );
        (uint256 price, uint48 observedAt) = oracle.settlementPrice(1000, "signed report");
        assertEq(price, 2500e18);
        assertEq(observedAt, 1001);
    }

    function test_RejectsDifferentFeed() public {
        verifier.setResponse(
            abi.encode(
                ChainlinkDataStreamsOracle.ReportV3({
                    feedId: keccak256("BTC/USD"),
                    validFromTimestamp: 999,
                    observationsTimestamp: 1001,
                    nativeFee: 0,
                    linkFee: 0,
                    expiresAt: 1100,
                    price: 2500e8,
                    bid: 0,
                    ask: 0
                })
            )
        );
        vm.expectRevert(CadraErrors.InvalidOracleObservation.selector);
        oracle.settlementPrice(1000, "signed report");
    }

    function test_RejectsReportWhoseValidityStartsAfterMaturity() public {
        verifier.setResponse(
            abi.encode(
                ChainlinkDataStreamsOracle.ReportV3({
                    feedId: FEED_ID,
                    validFromTimestamp: 1001,
                    observationsTimestamp: 1002,
                    nativeFee: 0,
                    linkFee: 0,
                    expiresAt: 1100,
                    price: 2500e8,
                    bid: 0,
                    ask: 0
                })
            )
        );
        vm.expectRevert(CadraErrors.InvalidOracleObservation.selector);
        oracle.settlementPrice(1000, "signed report");
    }
}
