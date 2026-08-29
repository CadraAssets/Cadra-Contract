// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {
    AccessControlDefaultAdminRules
} from "@openzeppelin/contracts/access/extensions/AccessControlDefaultAdminRules.sol";
import { Pausable } from "@openzeppelin/contracts/utils/Pausable.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import { CadraConstants } from "./libraries/CadraConstants.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraFeeRouter
/// @notice Permissionlessly routes realized protocol fees to treasury, protocol-owned depth, and rewards.
/// @custom:security-contact security@cadra.xyz
contract CadraFeeRouter is AccessControlDefaultAdminRules, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");
    uint48 public constant MIN_ROUTE_DELAY = 2 days;

    struct Route {
        address protocolTreasury;
        address depthTreasury;
        address rewardsTreasury;
        uint16 protocolBps;
        uint16 depthBps;
        uint16 rewardsBps;
    }

    Route public route;
    Route private _pendingRoute;
    uint48 public pendingRouteEta;

    event RouteScheduled(bytes32 indexed routeHash, uint48 eta);
    event RouteCancelled(bytes32 indexed routeHash);
    event RouteActivated(bytes32 indexed routeHash);
    event FeesDistributed(address indexed token, uint256 protocolAmount, uint256 depthAmount, uint256 rewardsAmount);

    constructor(uint48 adminDelay, address admin, address guardian, Route memory initialRoute)
        AccessControlDefaultAdminRules(adminDelay, admin)
    {
        if (admin == address(0) || guardian == address(0)) revert CadraErrors.ZeroAddress();
        _validateRoute(initialRoute);
        route = initialRoute;
        _grantRole(GUARDIAN_ROLE, guardian);
        emit RouteActivated(_hashRoute(initialRoute));
    }

    function scheduleRoute(Route calldata newRoute) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _validateRoute(newRoute);
        _pendingRoute = newRoute;
        pendingRouteEta = uint48(block.timestamp) + MIN_ROUTE_DELAY;
        emit RouteScheduled(_hashRoute(newRoute), pendingRouteEta);
    }

    function cancelRoute() external onlyRole(DEFAULT_ADMIN_ROLE) {
        bytes32 routeHash = _hashRoute(_pendingRoute);
        delete _pendingRoute;
        pendingRouteEta = 0;
        emit RouteCancelled(routeHash);
    }

    function activateRoute() external {
        uint48 eta = pendingRouteEta;
        // Timestamp is the intended source of truth for the governance delay; minor sequencer drift cannot bypass it.
        // forge-lint: disable-next-line(block-timestamp)
        if (eta == 0 || block.timestamp < eta) revert CadraErrors.TooEarly(eta);
        Route memory newRoute = _pendingRoute;
        route = newRoute;
        delete _pendingRoute;
        pendingRouteEta = 0;
        emit RouteActivated(_hashRoute(newRoute));
    }

    /// @notice Anyone may distribute the router's complete balance for a token.
    function distribute(address token)
        external
        whenNotPaused
        nonReentrant
        returns (uint256 protocolAmount, uint256 depthAmount, uint256 rewardsAmount)
    {
        if (token == address(0)) revert CadraErrors.ZeroAddress();
        uint256 balance = IERC20(token).balanceOf(address(this));
        if (balance == 0) return (0, 0, 0);

        Route memory activeRoute = route;
        depthAmount = (balance * activeRoute.depthBps) / CadraConstants.BPS_DENOMINATOR;
        rewardsAmount = (balance * activeRoute.rewardsBps) / CadraConstants.BPS_DENOMINATOR;
        protocolAmount = balance - depthAmount - rewardsAmount;

        if (depthAmount != 0) IERC20(token).safeTransfer(activeRoute.depthTreasury, depthAmount);
        if (rewardsAmount != 0) IERC20(token).safeTransfer(activeRoute.rewardsTreasury, rewardsAmount);
        if (protocolAmount != 0) IERC20(token).safeTransfer(activeRoute.protocolTreasury, protocolAmount);

        emit FeesDistributed(token, protocolAmount, depthAmount, rewardsAmount);
    }

    function pause() external onlyRole(GUARDIAN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    function pendingRoute() external view returns (Route memory) {
        return _pendingRoute;
    }

    function _validateRoute(Route memory candidate) private pure {
        if (
            candidate.protocolTreasury == address(0) || candidate.depthTreasury == address(0)
                || candidate.rewardsTreasury == address(0)
        ) revert CadraErrors.ZeroAddress();
        if (
            uint256(candidate.protocolBps) + uint256(candidate.depthBps) + uint256(candidate.rewardsBps)
                != CadraConstants.BPS_DENOMINATOR
        ) revert CadraErrors.InvalidConfiguration();
    }

    function _hashRoute(Route memory candidate) private pure returns (bytes32) {
        return keccak256(abi.encode(candidate));
    }
}
