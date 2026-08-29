// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { Script, console2 } from "forge-std/Script.sol";
import { CadraAssetRegistry } from "../src/CadraAssetRegistry.sol";
import { CadraDepthTreasury } from "../src/CadraDepthTreasury.sol";
import { CadraRewardsDistributor } from "../src/CadraRewardsDistributor.sol";
import { CadraFeeRouter } from "../src/CadraFeeRouter.sol";
import { CadraSetFactory } from "../src/CadraSetFactory.sol";
import { CadraSplitFactory } from "../src/CadraSplitFactory.sol";
import { CadraSet } from "../src/CadraSet.sol";
import { CadraSplitVault } from "../src/CadraSplitVault.sol";
import { MockERC20 } from "../test/mocks/MockERC20.sol";
import { MockSettlementOracle } from "../test/mocks/MockSettlementOracle.sol";

/// @notice End-to-end local simulation on a Robinhood Chain mainnet fork.
/// @dev Do not pass `--broadcast`; this script intentionally needs no key and persists no state.
contract DryRunRobinhood is Script {
    uint256 internal constant ROBINHOOD_CHAIN_ID = 4663;

    function run() external {
        require(block.chainid == ROBINHOOD_CHAIN_ID, "Cadra: fork Robinhood Chain mainnet");
        address operator = vm.addr(uint256(keccak256("CADRA_LOCAL_DRY_RUN_OPERATOR")));
        vm.startPrank(operator);

        CadraAssetRegistry registry = new CadraAssetRegistry(1 days, operator, operator, operator);
        CadraDepthTreasury depthTreasury = new CadraDepthTreasury(1 days, operator, operator, operator);
        CadraRewardsDistributor rewards =
            new CadraRewardsDistributor(1 days, operator, operator, operator, address(registry));
        CadraFeeRouter router = new CadraFeeRouter(
            1 days,
            operator,
            operator,
            CadraFeeRouter.Route({
                protocolTreasury: operator,
                depthTreasury: address(depthTreasury),
                rewardsTreasury: address(rewards),
                protocolBps: 5000,
                depthBps: 3000,
                rewardsBps: 2000
            })
        );
        CadraSetFactory setFactory =
            new CadraSetFactory(1 days, operator, operator, operator, address(registry), address(router));
        CadraSplitFactory splitFactory =
            new CadraSplitFactory(1 days, operator, operator, operator, address(registry), address(router));

        MockERC20 usdc = new MockERC20("Dry Run USDC", "drUSDC", 6);
        MockERC20 weth = new MockERC20("Dry Run WETH", "drWETH", 18);
        registry.configureAsset(address(usdc), true, true);
        registry.configureAsset(address(weth), true, true);

        _exerciseSet(setFactory, router, usdc, weth, operator);
        _exerciseSplit(splitFactory, router, weth, operator);
        vm.stopPrank();
        console2.log("Cadra Robinhood Chain fork dry-run: PASS");
    }

    function _exerciseSet(
        CadraSetFactory factory,
        CadraFeeRouter router,
        MockERC20 usdc,
        MockERC20 weth,
        address operator
    ) private {
        address[] memory components = new address[](2);
        uint256[] memory units = new uint256[](2);
        if (address(usdc) < address(weth)) {
            (components[0], components[1]) = (address(usdc), address(weth));
            (units[0], units[1]) = (1000e6, 1e18);
        } else {
            (components[0], components[1]) = (address(weth), address(usdc));
            (units[0], units[1]) = (1e18, 1000e6);
        }
        CadraSet set = CadraSet(factory.createSet("Cadra Dry Set", "drSET", components, units, 20, 25));
        usdc.mint(operator, 2000e6);
        weth.mint(operator, 2e18);
        usdc.approve(address(set), type(uint256).max);
        weth.approve(address(set), type(uint256).max);
        (,, uint256[] memory inputs) = set.previewMint(1e18);
        set.mint(1e18, operator, inputs);
        set.redeem(4e17, operator, new uint256[](2));
        router.distribute(address(usdc));
        router.distribute(address(weth));
        (, uint256[] memory balances, uint256[] memory required) = set.reserveState();
        require(balances[0] >= required[0] && balances[1] >= required[1], "set undercollateralized");
    }

    function _exerciseSplit(CadraSplitFactory factory, CadraFeeRouter router, MockERC20 weth, address operator)
        private
    {
        MockSettlementOracle oracle = new MockSettlementOracle();
        uint48 maturity = uint48(block.timestamp + 30 days);
        CadraSplitFactory.SplitConfig memory config = CadraSplitFactory.SplitConfig({
            seniorName: "Cadra Dry Senior",
            seniorSymbol: "drSEN",
            juniorName: "Cadra Dry Junior",
            juniorSymbol: "drJUN",
            collateral: address(weth),
            settlementOracle: address(oracle),
            seniorNotionalUsdE18: 2000e18,
            depositClose: uint48(block.timestamp + 10 days),
            maturity: maturity,
            maxSettlementDelay: 2 days,
            depositFeeBps: 20,
            recombineFeeBps: 15,
            redemptionFeeBps: 25
        });
        CadraSplitVault split = CadraSplitVault(factory.createSplit(config));
        weth.mint(operator, 20e18);
        weth.approve(address(split), type(uint256).max);
        (,,, uint256 totalInput) = split.previewDeposit(10e18);
        split.deposit(10e18, operator, 20_000e18, totalInput);
        split.recombine(2e18, operator, 4000e18, 0);
        vm.warp(maturity);
        oracle.setObservation(2500e18, maturity);
        split.settle("");
        split.redeemSenior(split.seniorToken().balanceOf(operator), operator, 0);
        split.redeemJunior(split.juniorToken().balanceOf(operator), operator, 0);
        router.distribute(address(weth));
        (, uint256 reserved,, bool settled) = split.reserveState();
        require(settled && reserved == 0, "split not fully redeemed");
    }
}
