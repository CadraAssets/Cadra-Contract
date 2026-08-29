// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

interface ICadraSet {
    function components() external view returns (address[] memory assets, uint256[] memory units);
    function reserveState()
        external
        view
        returns (address[] memory assets, uint256[] memory balances, uint256[] memory required);
    function mint(uint256 shares, address receiver, uint256[] calldata maxInputs)
        external
        returns (uint256[] memory inputs);
    function redeem(uint256 shares, address receiver, uint256[] calldata minOutputs)
        external
        returns (uint256[] memory outputs);
    function setPaused(bool status) external;
    function rescueExcess(address token, address receiver, uint256 amount) external;
}
