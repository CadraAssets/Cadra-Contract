// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {
    AccessControlDefaultAdminRules
} from "@openzeppelin/contracts/access/extensions/AccessControlDefaultAdminRules.sol";
import { Pausable } from "@openzeppelin/contracts/utils/Pausable.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraDepthTreasury
/// @notice Protocol-owned liquidity treasury restricted to governance-approved assets and execution adapters.
/// @dev Production admin and executor roles must be assigned to independently secured Safe/timelock accounts.
/// @custom:security-contact security@cadra.xyz
contract CadraDepthTreasury is AccessControlDefaultAdminRules, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant DEPTH_EXECUTOR_ROLE = keccak256("DEPTH_EXECUTOR_ROLE");
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");

    mapping(address asset => bool allowed) public allowedAsset;
    mapping(address adapter => bool allowed) public allowedAdapter;

    event AssetPermissionChanged(address indexed asset, bool indexed allowed);
    event AdapterPermissionChanged(address indexed adapter, bool indexed allowed);
    event AdapterExecuted(address indexed adapter, uint256 value, bytes32 indexed dataHash, bytes result);
    event EmergencyWithdrawal(address indexed asset, address indexed receiver, uint256 amount);

    constructor(uint48 adminDelay, address admin, address executor, address guardian)
        AccessControlDefaultAdminRules(adminDelay, admin)
    {
        if (admin == address(0) || executor == address(0) || guardian == address(0)) {
            revert CadraErrors.ZeroAddress();
        }
        _grantRole(DEPTH_EXECUTOR_ROLE, executor);
        _grantRole(GUARDIAN_ROLE, guardian);
    }

    receive() external payable { }

    function setAssetPermission(address asset, bool allowed) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (asset == address(0) || asset.code.length == 0) revert CadraErrors.UnsupportedAsset(asset);
        allowedAsset[asset] = allowed;
        emit AssetPermissionChanged(asset, allowed);
    }

    function setAdapterPermission(address adapter, bool allowed) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (adapter == address(0) || adapter.code.length == 0) revert CadraErrors.InvalidConfiguration();
        allowedAdapter[adapter] = allowed;
        emit AdapterPermissionChanged(adapter, allowed);
    }

    function executeAdapter(address adapter, uint256 value, bytes calldata data)
        external
        onlyRole(DEPTH_EXECUTOR_ROLE)
        whenNotPaused
        nonReentrant
        returns (bytes memory result)
    {
        if (!allowedAdapter[adapter]) revert CadraErrors.InvalidConfiguration();
        return _callAdapter(adapter, value, data);
    }

    /// @notice Grants a one-transaction token allowance, executes the adapter, then always clears the allowance.
    function executeAdapterWithApproval(
        address asset,
        address adapter,
        uint256 amount,
        uint256 value,
        bytes calldata data
    ) external onlyRole(DEPTH_EXECUTOR_ROLE) whenNotPaused nonReentrant returns (bytes memory result) {
        if (!allowedAsset[asset]) revert CadraErrors.UnsupportedAsset(asset);
        if (!allowedAdapter[adapter]) revert CadraErrors.InvalidConfiguration();
        IERC20 token = IERC20(asset);
        token.forceApprove(adapter, amount);
        result = _callAdapter(adapter, value, data);
        token.forceApprove(adapter, 0);
    }

    function _callAdapter(address adapter, uint256 value, bytes calldata data) private returns (bytes memory result) {
        (bool success, bytes memory returnData) = adapter.call{ value: value }(data);
        if (!success) {
            assembly ("memory-safe") {
                revert(add(returnData, 32), mload(returnData))
            }
        }
        emit AdapterExecuted(adapter, value, keccak256(data), returnData);
        return returnData;
    }

    /// @notice Emergency recovery is available only while operations are paused.
    function emergencyWithdraw(address asset, address receiver, uint256 amount)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
        whenPaused
        nonReentrant
    {
        if (receiver == address(0)) revert CadraErrors.ZeroAddress();
        if (asset == address(0)) {
            (bool success,) = receiver.call{ value: amount }("");
            if (!success) revert CadraErrors.InvalidConfiguration();
        } else {
            IERC20(asset).safeTransfer(receiver, amount);
        }
        emit EmergencyWithdrawal(asset, receiver, amount);
    }

    function pause() external onlyRole(GUARDIAN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }
}
