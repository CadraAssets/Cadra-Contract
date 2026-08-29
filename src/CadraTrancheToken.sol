// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { ERC20 } from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import { ERC20Permit } from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraTrancheToken
/// @notice Transferable claim minted and burned exclusively by its Cadra Split vault.
contract CadraTrancheToken is ERC20, ERC20Permit {
    address public immutable vault;

    modifier onlyVault() {
        if (msg.sender != vault) revert CadraErrors.NotVault();
        _;
    }

    constructor(string memory name_, string memory symbol_) ERC20(name_, symbol_) ERC20Permit(name_) {
        vault = msg.sender;
    }

    function mint(address receiver, uint256 amount) external onlyVault {
        _mint(receiver, amount);
    }

    function burn(address account, uint256 amount) external onlyVault {
        _burn(account, amount);
    }
}
