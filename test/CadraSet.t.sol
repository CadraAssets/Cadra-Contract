// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { BaseTest } from "./Base.t.sol";
import { CadraSet } from "../src/CadraSet.sol";
import { CadraErrors } from "../src/libraries/CadraErrors.sol";
import { MockFeeOnTransferERC20 } from "./mocks/MockFeeOnTransferERC20.sol";

contract CadraSetTest is BaseTest {
    CadraSet internal set;

    function setUp() public override {
        super.setUp();
        (address[] memory components, uint256[] memory units) = _sortedComponents();
        vm.prank(manager);
        set = CadraSet(setFactory.createSet("Cadra Core", "cCORE", components, units, 25, 30));
    }

    function test_MintRedeemPreservesBackingAndRoutesFees() public {
        token6.mint(user, 2000e6);
        token18.mint(user, 2e18);
        vm.startPrank(user);
        token6.approve(address(set), type(uint256).max);
        token18.approve(address(set), type(uint256).max);
        (,, uint256[] memory inputs) = set.previewMint(1e18);
        set.mint(1e18, user, inputs);
        assertEq(set.balanceOf(user), 1e18);
        assertGt(token6.balanceOf(address(feeRouter)) + token18.balanceOf(address(feeRouter)), 0);

        uint256[] memory mins = new uint256[](2);
        set.redeem(4e17, user, mins);
        vm.stopPrank();

        (, uint256[] memory balances, uint256[] memory required) = set.reserveState();
        assertGe(balances[0], required[0]);
        assertGe(balances[1], required[1]);
        assertEq(set.totalSupply(), 6e17);
    }

    function test_DisabledAssetBlocksMintButNeverExit() public {
        token6.mint(user, 2000e6);
        token18.mint(user, 2e18);
        vm.startPrank(user);
        token6.approve(address(set), type(uint256).max);
        token18.approve(address(set), type(uint256).max);
        (,, uint256[] memory inputs) = set.previewMint(1e18);
        set.mint(1e18, user, inputs);
        vm.stopPrank();

        vm.prank(guardian);
        registry.emergencyDisable(address(token6));
        vm.prank(user);
        vm.expectRevert(abi.encodeWithSelector(CadraErrors.UnsupportedAsset.selector, address(token6)));
        set.mint(1e18, user, inputs);

        uint256[] memory mins = new uint256[](2);
        vm.prank(user);
        set.redeem(1e18, user, mins);
        assertEq(set.totalSupply(), 0);
    }

    function testFuzz_MintAndRedeem(uint96 rawShares, uint96 rawRedeem) public {
        uint256 shares = bound(uint256(rawShares), 1e12, 100e18);
        uint256 redeemShares = bound(uint256(rawRedeem), 1, shares);
        (,, uint256[] memory inputs) = set.previewMint(shares);
        token6.mint(user, 200_000e6);
        token18.mint(user, 200e18);
        vm.startPrank(user);
        token6.approve(address(set), type(uint256).max);
        token18.approve(address(set), type(uint256).max);
        set.mint(shares, user, inputs);
        set.redeem(redeemShares, user, new uint256[](2));
        vm.stopPrank();
        (, uint256[] memory balances, uint256[] memory required) = set.reserveState();
        assertGe(balances[0], required[0]);
        assertGe(balances[1], required[1]);
    }

    function test_RejectsFeeOnTransferComponent() public {
        MockFeeOnTransferERC20 taxed = new MockFeeOnTransferERC20(treasury);
        vm.prank(manager);
        registry.configureAsset(address(taxed), true, false);
        address[] memory components = new address[](1);
        components[0] = address(taxed);
        uint256[] memory units = new uint256[](1);
        units[0] = 1e18;
        vm.prank(manager);
        CadraSet taxedSet = CadraSet(setFactory.createSet("Taxed", "TAXSET", components, units, 0, 0));
        taxed.mint(user, 2e18);
        vm.startPrank(user);
        taxed.approve(address(taxedSet), type(uint256).max);
        uint256[] memory maxInputs = new uint256[](1);
        maxInputs[0] = 1e18;
        vm.expectRevert();
        taxedSet.mint(1e18, user, maxInputs);
        vm.stopPrank();
    }
}
