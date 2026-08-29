// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {
    AccessControlDefaultAdminRules
} from "@openzeppelin/contracts/access/extensions/AccessControlDefaultAdminRules.sol";
import { IERC20Metadata } from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import { ICadraAssetRegistry } from "./interfaces/ICadraAssetRegistry.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraAssetRegistry
/// @notice Governance-controlled allowlist for assets accepted by Cadra Sets and Cadra Split vaults.
/// @dev Disabling an asset blocks new deposits but never blocks user exits.
/// @custom:security-contact security@cadra.xyz
contract CadraAssetRegistry is ICadraAssetRegistry, AccessControlDefaultAdminRules {
    bytes32 public constant LISTING_MANAGER_ROLE = keccak256("LISTING_MANAGER_ROLE");
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");

    mapping(address asset => AssetConfig config) private _assetConfig;

    event AssetConfigured(
        address indexed asset, bool indexed setEligible, bool indexed collateralEligible, uint8 decimals
    );
    event AssetDisabled(address indexed asset, address indexed guardian);

    constructor(uint48 adminDelay, address admin, address listingManager, address guardian)
        AccessControlDefaultAdminRules(adminDelay, admin)
    {
        if (admin == address(0) || listingManager == address(0) || guardian == address(0)) {
            revert CadraErrors.ZeroAddress();
        }
        _grantRole(LISTING_MANAGER_ROLE, listingManager);
        _grantRole(GUARDIAN_ROLE, guardian);
    }

    function configureAsset(address asset, bool setEligible, bool collateralEligible)
        external
        onlyRole(LISTING_MANAGER_ROLE)
    {
        if (asset == address(0)) revert CadraErrors.ZeroAddress();
        if (asset.code.length == 0) revert CadraErrors.UnsupportedAsset(asset);

        uint8 assetDecimals = 0;
        try IERC20Metadata(asset).decimals() returns (uint8 value) {
            assetDecimals = value;
        } catch {
            revert CadraErrors.UnsupportedAsset(asset);
        }
        if (assetDecimals > 18) revert CadraErrors.UnsupportedDecimals(assetDecimals);

        AssetConfig memory current = _assetConfig[asset];
        if (current.registered && current.decimals != assetDecimals) revert CadraErrors.InvalidConfiguration();

        _assetConfig[asset] = AssetConfig({
            registered: true, setEligible: setEligible, collateralEligible: collateralEligible, decimals: assetDecimals
        });
        emit AssetConfigured(asset, setEligible, collateralEligible, assetDecimals);
    }

    /// @notice Emergency-only action. Re-enabling assets requires the listing manager.
    function emergencyDisable(address asset) external onlyRole(GUARDIAN_ROLE) {
        AssetConfig storage config = _assetConfig[asset];
        if (!config.registered) revert CadraErrors.UnsupportedAsset(asset);
        config.setEligible = false;
        config.collateralEligible = false;
        emit AssetDisabled(asset, msg.sender);
    }

    function assetConfig(address asset) external view returns (AssetConfig memory) {
        return _assetConfig[asset];
    }

    function isSetAssetActive(address asset) external view returns (bool) {
        AssetConfig memory config = _assetConfig[asset];
        return config.registered && config.setEligible;
    }

    function isCollateralActive(address asset) external view returns (bool) {
        AssetConfig memory config = _assetConfig[asset];
        return config.registered && config.collateralEligible;
    }
}
