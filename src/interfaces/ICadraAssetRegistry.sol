// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

interface ICadraAssetRegistry {
    struct AssetConfig {
        bool registered;
        bool setEligible;
        bool collateralEligible;
        uint8 decimals;
    }

    function assetConfig(address asset) external view returns (AssetConfig memory);
    function isSetAssetActive(address asset) external view returns (bool);
    function isCollateralActive(address asset) external view returns (bool);
}
