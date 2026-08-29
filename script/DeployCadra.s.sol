// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { Script, console2 } from "forge-std/Script.sol";
import { CadraAssetRegistry } from "../src/CadraAssetRegistry.sol";
import { CadraDepthTreasury } from "../src/CadraDepthTreasury.sol";
import { CadraRewardsDistributor } from "../src/CadraRewardsDistributor.sol";
import { CadraFeeRouter } from "../src/CadraFeeRouter.sol";
import { CadraSetFactory } from "../src/CadraSetFactory.sol";
import { CadraSplitFactory } from "../src/CadraSplitFactory.sol";
import { CadraProtocolLens } from "../src/CadraProtocolLens.sol";

/// @notice Production deployment script. Running without `--broadcast` is simulation-only.
/// @dev Role addresses must be independently secured governance accounts; never use an EOA for every role.
contract DeployCadra is Script {
    uint256 internal constant ROBINHOOD_CHAIN_ID = 4663;

    struct Deployment {
        CadraAssetRegistry registry;
        CadraDepthTreasury depthTreasury;
        CadraRewardsDistributor rewardsDistributor;
        CadraFeeRouter feeRouter;
        CadraSetFactory setFactory;
        CadraSplitFactory splitFactory;
        CadraProtocolLens lens;
    }

    function run() external returns (Deployment memory deployment) {
        require(block.chainid == ROBINHOOD_CHAIN_ID, "Cadra: wrong chain");

        address deployer = vm.envAddress("DEPLOYER_ADDRESS");
        address admin = vm.envAddress("ADMIN");
        address guardian = vm.envAddress("GUARDIAN");
        address listingManager = vm.envAddress("LISTING_MANAGER");
        address marketCreator = vm.envAddress("MARKET_CREATOR");
        address depthExecutor = vm.envAddress("DEPTH_EXECUTOR");
        address rewardsManager = vm.envAddress("REWARDS_MANAGER");
        address protocolTreasury = vm.envAddress("PROTOCOL_TREASURY");
        uint48 adminDelay = uint48(vm.envUint("ADMIN_TRANSFER_DELAY"));
        uint16 protocolBps = uint16(vm.envUint("PROTOCOL_FEE_SHARE_BPS"));
        uint16 depthBps = uint16(vm.envUint("DEPTH_FEE_SHARE_BPS"));
        uint16 rewardsBps = uint16(vm.envUint("REWARDS_FEE_SHARE_BPS"));

        if (deployer == address(0)) revert("Cadra: zero deployer");
        _requireDistinctCriticalRoles(admin, guardian, protocolTreasury);

        // Transactions are signed externally by Forge (for example, a Ledger); no private key is read by the script.
        vm.startBroadcast(deployer);
        deployment.registry = new CadraAssetRegistry(adminDelay, admin, listingManager, guardian);
        deployment.depthTreasury = new CadraDepthTreasury(adminDelay, admin, depthExecutor, guardian);
        deployment.rewardsDistributor =
            new CadraRewardsDistributor(adminDelay, admin, rewardsManager, guardian, address(deployment.registry));
        deployment.feeRouter = new CadraFeeRouter(
            adminDelay,
            admin,
            guardian,
            CadraFeeRouter.Route({
                protocolTreasury: protocolTreasury,
                depthTreasury: address(deployment.depthTreasury),
                rewardsTreasury: address(deployment.rewardsDistributor),
                protocolBps: protocolBps,
                depthBps: depthBps,
                rewardsBps: rewardsBps
            })
        );
        deployment.setFactory = new CadraSetFactory(
            adminDelay, admin, marketCreator, guardian, address(deployment.registry), address(deployment.feeRouter)
        );
        deployment.splitFactory = new CadraSplitFactory(
            adminDelay, admin, marketCreator, guardian, address(deployment.registry), address(deployment.feeRouter)
        );
        deployment.lens = new CadraProtocolLens(address(deployment.setFactory), address(deployment.splitFactory));
        vm.stopBroadcast();

        _verifyWiring(deployment);
        _logDeployment(deployment);
    }

    function _verifyWiring(Deployment memory deployment) private view {
        require(address(deployment.setFactory.assetRegistry()) == address(deployment.registry), "set registry");
        require(deployment.setFactory.feeRouter() == address(deployment.feeRouter), "set router");
        require(address(deployment.splitFactory.assetRegistry()) == address(deployment.registry), "split registry");
        require(deployment.splitFactory.feeRouter() == address(deployment.feeRouter), "split router");
        require(address(deployment.lens.setFactory()) == address(deployment.setFactory), "lens set factory");
        require(address(deployment.lens.splitFactory()) == address(deployment.splitFactory), "lens split factory");
    }

    function _requireDistinctCriticalRoles(address admin, address guardian, address treasury) private pure {
        require(admin != address(0) && guardian != address(0) && treasury != address(0), "zero role");
        require(admin != guardian && admin != treasury && guardian != treasury, "critical roles must differ");
    }

    function _logDeployment(Deployment memory deployment) private pure {
        console2.log("CadraAssetRegistry", address(deployment.registry));
        console2.log("CadraDepthTreasury", address(deployment.depthTreasury));
        console2.log("CadraRewardsDistributor", address(deployment.rewardsDistributor));
        console2.log("CadraFeeRouter", address(deployment.feeRouter));
        console2.log("CadraSetFactory", address(deployment.setFactory));
        console2.log("CadraSplitFactory", address(deployment.splitFactory));
        console2.log("CadraProtocolLens", address(deployment.lens));
    }
}
