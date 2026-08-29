// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { Test } from "forge-std/Test.sol";
import { StdInvariant } from "forge-std/StdInvariant.sol";
import { CadraAssetRegistry } from "../../src/CadraAssetRegistry.sol";
import { CadraFeeRouter } from "../../src/CadraFeeRouter.sol";
import { CadraSetFactory } from "../../src/CadraSetFactory.sol";
import { CadraSet } from "../../src/CadraSet.sol";
import { MockERC20 } from "../mocks/MockERC20.sol";

contract SetHandler is Test {
    CadraSet public immutable set;
    MockERC20 public immutable component;
    address internal actor = makeAddr("invariantActor");

    constructor(CadraSet set_, MockERC20 component_) {
        set = set_;
        component = component_;
        component.mint(actor, 1_000_000e18);
        vm.prank(actor);
        component.approve(address(set), type(uint256).max);
    }

    function mint(uint96 seed) external {
        uint256 shares = bound(uint256(seed), 1, 100e18);
        (,, uint256[] memory inputs) = set.previewMint(shares);
        vm.prank(actor);
        set.mint(shares, actor, inputs);
    }

    function redeem(uint96 seed) external {
        uint256 balance = set.balanceOf(actor);
        if (balance == 0) return;
        uint256 shares = bound(uint256(seed), 1, balance);
        vm.prank(actor);
        set.redeem(shares, actor, new uint256[](1));
    }
}

contract CadraSetInvariantTest is StdInvariant, Test {
    CadraSet internal set;
    MockERC20 internal component;

    function setUp() public {
        address admin = makeAddr("admin");
        CadraAssetRegistry registry = new CadraAssetRegistry(1 days, admin, address(this), address(this));
        component = new MockERC20("Asset", "AST", 18);
        registry.configureAsset(address(component), true, true);
        CadraFeeRouter router = new CadraFeeRouter(
            1 days,
            admin,
            address(this),
            CadraFeeRouter.Route({
                protocolTreasury: makeAddr("treasury"),
                depthTreasury: makeAddr("depth"),
                rewardsTreasury: makeAddr("rewards"),
                protocolBps: 5000,
                depthBps: 3000,
                rewardsBps: 2000
            })
        );
        CadraSetFactory factory =
            new CadraSetFactory(1 days, admin, address(this), address(this), address(registry), address(router));
        address[] memory components = new address[](1);
        components[0] = address(component);
        uint256[] memory units = new uint256[](1);
        units[0] = 2e18;
        set = CadraSet(factory.createSet("Invariant Set", "iSET", components, units, 0, 0));
        SetHandler handler = new SetHandler(set, component);
        targetContract(address(handler));
    }

    function invariant_SetIsAlwaysFullyBacked() public view {
        (, uint256[] memory balances, uint256[] memory required) = set.reserveState();
        assertGe(balances[0], required[0]);
    }
}
