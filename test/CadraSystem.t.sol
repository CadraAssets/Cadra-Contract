// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { BaseTest } from "./Base.t.sol";
import { CadraDepthTreasury } from "../src/CadraDepthTreasury.sol";
import { CadraFeeRouter } from "../src/CadraFeeRouter.sol";
import { CadraRewardsDistributor } from "../src/CadraRewardsDistributor.sol";
import { CadraProtocolLens } from "../src/CadraProtocolLens.sol";
import { CadraSet } from "../src/CadraSet.sol";
import { CadraErrors } from "../src/libraries/CadraErrors.sol";
import { MockAdapter } from "./mocks/MockAdapter.sol";

contract CadraSystemTest is BaseTest {
    CadraDepthTreasury internal depthTreasury;
    CadraRewardsDistributor internal distributor;

    function setUp() public override {
        super.setUp();
        depthTreasury = new CadraDepthTreasury(1 days, admin, manager, guardian);
        distributor = new CadraRewardsDistributor(1 days, admin, manager, guardian, address(registry));
    }

    function test_FeeRouterDistributesEntireBalanceWithoutDust() public {
        token6.mint(address(feeRouter), 101);
        (uint256 protocolAmount, uint256 depthAmount, uint256 rewardsAmount) = feeRouter.distribute(address(token6));
        assertEq(protocolAmount, 51);
        assertEq(depthAmount, 30);
        assertEq(rewardsAmount, 20);
        assertEq(token6.balanceOf(address(feeRouter)), 0);
    }

    function test_RouteChangeRequiresTimelock() public {
        CadraFeeRouter.Route memory replacement = CadraFeeRouter.Route({
            protocolTreasury: treasury,
            depthTreasury: depth,
            rewardsTreasury: rewards,
            protocolBps: 6000,
            depthBps: 2000,
            rewardsBps: 2000
        });
        vm.prank(admin);
        feeRouter.scheduleRoute(replacement);
        vm.expectRevert();
        feeRouter.activateRoute();
        vm.warp(block.timestamp + 2 days);
        feeRouter.activateRoute();
        (,,,, uint16 depthBps,) = feeRouter.route();
        assertEq(depthBps, 2000);
    }

    function test_RewardsCanOnlyAllocateReceivedAssetsAndClaimOnce() public {
        uint256 amount = 75e6;
        bytes32 leaf = keccak256(bytes.concat(keccak256(abi.encode(uint256(0), user, amount))));
        token6.mint(address(distributor), 100e6);
        vm.prank(manager);
        uint256 campaignId =
            distributor.createCampaign(address(token6), leaf, 100e6, uint48(block.timestamp + 7 days), treasury);
        distributor.claim(campaignId, 0, user, amount, new bytes32[](0));
        assertEq(token6.balanceOf(user), amount);
        assertTrue(distributor.isClaimed(campaignId, 0));
        vm.expectRevert(abi.encodeWithSelector(CadraErrors.AlreadyClaimed.selector, campaignId, 0));
        distributor.claim(campaignId, 0, user, amount, new bytes32[](0));

        vm.warp(block.timestamp + 8 days);
        distributor.clawback(campaignId);
        assertEq(token6.balanceOf(treasury), 25e6);
        assertEq(distributor.reservedByToken(address(token6)), 0);
    }

    function test_RewardsRejectUnfundedCampaign() public {
        vm.prank(manager);
        vm.expectRevert();
        distributor.createCampaign(address(token6), bytes32(uint256(1)), 1, uint48(block.timestamp + 1 days), treasury);
    }

    function test_DepthAdapterIsDenyByDefaultAndGovernanceAllowlisted() public {
        MockAdapter adapter = new MockAdapter();
        token6.mint(address(depthTreasury), 100e6);
        vm.prank(manager);
        vm.expectRevert();
        depthTreasury.executeAdapterWithApproval(address(token6), address(adapter), 10e6, 0, "");

        vm.startPrank(admin);
        depthTreasury.setAssetPermission(address(token6), true);
        depthTreasury.setAdapterPermission(address(adapter), true);
        vm.stopPrank();
        vm.prank(manager);
        depthTreasury.executeAdapterWithApproval(
            address(token6),
            address(adapter),
            10e6,
            0,
            abi.encodeCall(MockAdapter.pull, (address(token6), address(depthTreasury), 10e6))
        );
        assertEq(token6.balanceOf(address(adapter)), 10e6);
        assertEq(token6.allowance(address(depthTreasury), address(adapter)), 0);
    }

    function test_LensReturnsCanonicalUserSetState() public {
        (address[] memory components, uint256[] memory units) = _sortedComponents();
        vm.prank(manager);
        address setAddress = setFactory.createSet("Cadra Core", "cCORE", components, units, 0, 0);
        CadraSet set = CadraSet(setAddress);
        token6.mint(user, 1000e6);
        token18.mint(user, 1e18);
        vm.startPrank(user);
        token6.approve(setAddress, type(uint256).max);
        token18.approve(setAddress, type(uint256).max);
        (,, uint256[] memory inputs) = set.previewMint(1e18);
        set.mint(1e18, user, inputs);
        vm.stopPrank();

        CadraProtocolLens lens = new CadraProtocolLens(address(setFactory), address(splitFactory));
        CadraProtocolLens.SetSummary[] memory summaries = lens.setSummaries(0, 10, user);
        assertEq(summaries.length, 1);
        assertEq(summaries[0].set, setAddress);
        assertEq(summaries[0].userBalance, 1e18);
    }
}
