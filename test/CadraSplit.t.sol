// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { BaseTest } from "./Base.t.sol";
import { CadraSplitFactory } from "../src/CadraSplitFactory.sol";
import { CadraSplitVault } from "../src/CadraSplitVault.sol";
import { CadraTrancheToken } from "../src/CadraTrancheToken.sol";
import { CadraErrors } from "../src/libraries/CadraErrors.sol";
import { MockSettlementOracle } from "./mocks/MockSettlementOracle.sol";

contract CadraSplitTest is BaseTest {
    CadraSplitVault internal split;
    MockSettlementOracle internal oracle;
    uint48 internal close;
    uint48 internal maturity;

    function setUp() public override {
        super.setUp();
        oracle = new MockSettlementOracle();
        close = uint48(block.timestamp + 10 days);
        maturity = uint48(block.timestamp + 30 days);
        CadraSplitFactory.SplitConfig memory config = CadraSplitFactory.SplitConfig({
            seniorName: "Cadra ETH Senior 2000",
            seniorSymbol: "csETH2000",
            juniorName: "Cadra ETH Junior 2000",
            juniorSymbol: "cjETH2000",
            collateral: address(token18),
            settlementOracle: address(oracle),
            seniorNotionalUsdE18: 2000e18,
            depositClose: close,
            maturity: maturity,
            maxSettlementDelay: 2 days,
            depositFeeBps: 20,
            recombineFeeBps: 15,
            redemptionFeeBps: 25
        });
        vm.prank(manager);
        split = CadraSplitVault(splitFactory.createSplit(config));
        token18.mint(user, 100e18);
        vm.prank(user);
        token18.approve(address(split), type(uint256).max);
    }

    function test_DepositAndRecombineAreFullyBacked() public {
        (,,, uint256 totalInput) = split.previewDeposit(10e18);
        vm.prank(user);
        split.deposit(10e18, user, 20_000e18, totalInput);
        assertEq(split.seniorToken().balanceOf(user), 20_000e18);
        assertEq(split.juniorToken().balanceOf(user), 10e18);

        vm.prank(user);
        split.recombine(4e18, user, 8000e18, 0);
        (uint256 balance, uint256 reserved,,) = split.reserveState();
        assertGe(balance, reserved);
        assertEq(split.juniorToken().balanceOf(user), 6e18);
    }

    function test_SeniorFirstWaterfallWhenOverCollateralized() public {
        (,,, uint256 totalInput) = split.previewDeposit(10e18);
        vm.prank(user);
        split.deposit(10e18, user, 0, totalInput);
        vm.warp(maturity);
        oracle.setObservation(2500e18, maturity);
        split.settle("");
        assertEq(split.seniorCollateralRemaining(), 8e18);
        assertEq(split.juniorCollateralRemaining(), 2e18);

        uint256 before = token18.balanceOf(user);
        vm.startPrank(user);
        split.redeemSenior(20_000e18, user, 0);
        split.redeemJunior(10e18, user, 0);
        vm.stopPrank();
        assertGt(token18.balanceOf(user), before);
        assertEq(split.seniorCollateralRemaining(), 0);
        assertEq(split.juniorCollateralRemaining(), 0);
    }

    function test_SeniorAbsorbsLossBeforeJuniorReceivesValue() public {
        (,,, uint256 totalInput) = split.previewDeposit(10e18);
        vm.prank(user);
        split.deposit(10e18, user, 0, totalInput);
        vm.warp(maturity);
        oracle.setObservation(1000e18, maturity);
        split.settle("");
        assertEq(split.seniorCollateralRemaining(), 10e18);
        assertEq(split.juniorCollateralRemaining(), 0);
    }

    function test_PauseBlocksEntryButNotMaturitySettlementOrExit() public {
        (,,, uint256 totalInput) = split.previewDeposit(1e18);
        vm.prank(user);
        split.deposit(1e18, user, 0, totalInput);
        vm.prank(guardian);
        splitFactory.setPauseStatus(address(split), true);
        vm.prank(user);
        vm.expectRevert(CadraErrors.ProtocolPaused.selector);
        split.deposit(1e18, user, 0, totalInput);

        vm.warp(maturity);
        oracle.setObservation(2000e18, maturity);
        split.settle("");
        vm.prank(user);
        split.redeemSenior(2000e18, user, 0);
    }

    function testFuzz_DepositReserveInvariant(uint96 rawAmount) public {
        uint256 amount = bound(uint256(rawAmount), 1e12, 50e18);
        (,,, uint256 totalInput) = split.previewDeposit(amount);
        vm.prank(user);
        split.deposit(amount, user, 0, totalInput);
        (uint256 balance, uint256 reserved,,) = split.reserveState();
        assertGe(balance, reserved);
    }
}
