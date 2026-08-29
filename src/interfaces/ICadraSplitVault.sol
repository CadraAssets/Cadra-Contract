// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

interface ICadraSplitVault {
    function setPaused(bool status) external;
    function rescueExcess(address token, address receiver, uint256 amount) external;
}
