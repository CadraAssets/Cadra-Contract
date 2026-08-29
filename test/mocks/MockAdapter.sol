// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract MockAdapter {
    using SafeERC20 for IERC20;

    uint256 public calls;

    function pull(address token, address from, uint256 amount) external returns (bytes4) {
        ++calls;
        IERC20(token).safeTransferFrom(from, address(this), amount);
        return this.pull.selector;
    }
}
