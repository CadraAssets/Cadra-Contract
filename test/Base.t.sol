// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { Test } from "forge-std/Test.sol";
import { CadraAssetRegistry } from "../src/CadraAssetRegistry.sol";
import { CadraFeeRouter } from "../src/CadraFeeRouter.sol";
import { CadraSetFactory } from "../src/CadraSetFactory.sol";
import { CadraSplitFactory } from "../src/CadraSplitFactory.sol";
import { MockERC20 } from "./mocks/MockERC20.sol";

abstract contract BaseTest is Test {
    address internal admin = makeAddr("admin");
    address internal guardian = makeAddr("guardian");
    address internal manager = makeAddr("manager");
    address internal user = makeAddr("user");
    address internal treasury = makeAddr("treasury");
    address internal depth = makeAddr("depth");
    address internal rewards = makeAddr("rewards");

    CadraAssetRegistry internal registry;
    CadraFeeRouter internal feeRouter;
    CadraSetFactory internal setFactory;
    CadraSplitFactory internal splitFactory;
    MockERC20 internal token6;
    MockERC20 internal token18;

    function setUp() public virtual {
        registry = new CadraAssetRegistry(1 days, admin, manager, guardian);
        feeRouter = new CadraFeeRouter(
            1 days,
            admin,
            guardian,
            CadraFeeRouter.Route({
                protocolTreasury: treasury,
                depthTreasury: depth,
                rewardsTreasury: rewards,
                protocolBps: 5000,
                depthBps: 3000,
                rewardsBps: 2000
            })
        );
        setFactory = new CadraSetFactory(1 days, admin, manager, guardian, address(registry), address(feeRouter));
        splitFactory = new CadraSplitFactory(1 days, admin, manager, guardian, address(registry), address(feeRouter));
        token6 = new MockERC20("USD Coin", "USDC", 6);
        token18 = new MockERC20("Wrapped Ether", "WETH", 18);
        vm.startPrank(manager);
        registry.configureAsset(address(token6), true, true);
        registry.configureAsset(address(token18), true, true);
        vm.stopPrank();
    }

    function _sortedComponents() internal view returns (address[] memory components, uint256[] memory units) {
        components = new address[](2);
        units = new uint256[](2);
        if (address(token6) < address(token18)) {
            components[0] = address(token6);
            components[1] = address(token18);
            units[0] = 1000e6;
            units[1] = 1e18;
        } else {
            components[0] = address(token18);
            components[1] = address(token6);
            units[0] = 1e18;
            units[1] = 1000e6;
        }
    }
}
