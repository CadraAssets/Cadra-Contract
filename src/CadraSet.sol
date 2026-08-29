// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { ERC20 } from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import { ERC20Permit } from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { Math } from "@openzeppelin/contracts/utils/math/Math.sol";
import { ICadraAssetRegistry } from "./interfaces/ICadraAssetRegistry.sol";
import { ICadraSet } from "./interfaces/ICadraSet.sol";
import { CadraConstants } from "./libraries/CadraConstants.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraSet
/// @notice Fixed-composition ERC-20 position with deterministic, directly inspectable reserves.
/// @dev Composition, unit quantities, and fee terms are immutable. Fee-on-transfer and rebasing assets are unsupported.
/// @custom:security-contact security@cadra.xyz
contract CadraSet is ICadraSet, ERC20, ERC20Permit, ReentrancyGuard {
    using SafeERC20 for IERC20;

    address public immutable factory;
    ICadraAssetRegistry public immutable assetRegistry;
    address public immutable feeRouter;
    uint16 public immutable issuanceFeeBps;
    uint16 public immutable redemptionFeeBps;
    bool public paused;

    address[] private _components;
    uint256[] private _units;
    mapping(address component => uint256 unit) public unitOf;

    event SetMinted(
        address indexed caller, address indexed receiver, uint256 shares, uint256[] reserveAmounts, uint256[] feeAmounts
    );
    event SetRedeemed(
        address indexed caller, address indexed receiver, uint256 shares, uint256[] outputAmounts, uint256[] feeAmounts
    );
    event PauseStatusChanged(bool indexed paused);
    event ExcessRescued(address indexed token, address indexed receiver, uint256 amount);

    modifier onlyFactory() {
        if (msg.sender != factory) revert CadraErrors.NotFactory();
        _;
    }

    constructor(
        string memory name_,
        string memory symbol_,
        address registry_,
        address feeRouter_,
        address[] memory components_,
        uint256[] memory units_,
        uint16 issuanceFeeBps_,
        uint16 redemptionFeeBps_
    ) ERC20(name_, symbol_) ERC20Permit(name_) {
        if (registry_ == address(0) || feeRouter_ == address(0)) {
            revert CadraErrors.ZeroAddress();
        }
        uint256 length = components_.length;
        if (length == 0 || length > CadraConstants.MAX_SET_COMPONENTS || length != units_.length) {
            revert CadraErrors.InvalidArrayLength();
        }
        if (
            issuanceFeeBps_ > CadraConstants.MAX_PROTOCOL_FEE_BPS
                || redemptionFeeBps_ > CadraConstants.MAX_PROTOCOL_FEE_BPS
        ) revert CadraErrors.InvalidFee();

        factory = msg.sender;
        assetRegistry = ICadraAssetRegistry(registry_);
        feeRouter = feeRouter_;
        issuanceFeeBps = issuanceFeeBps_;
        redemptionFeeBps = redemptionFeeBps_;

        address previous = address(0);
        for (uint256 i; i < length; ++i) {
            address component = components_[i];
            uint256 unit = units_[i];
            if (component == address(0) || unit == 0) revert CadraErrors.InvalidConfiguration();
            if (component <= previous) revert CadraErrors.InvalidComponentOrder();
            previous = component;
            _components.push(component);
            _units.push(unit);
            unitOf[component] = unit;
        }
    }

    function components() external view override returns (address[] memory assets, uint256[] memory units) {
        return (_components, _units);
    }

    function previewMint(uint256 shares)
        public
        view
        returns (uint256[] memory reserveAmounts, uint256[] memory feeAmounts, uint256[] memory totalInputs)
    {
        if (shares == 0) revert CadraErrors.ZeroAmount();
        uint256 length = _components.length;
        reserveAmounts = new uint256[](length);
        feeAmounts = new uint256[](length);
        totalInputs = new uint256[](length);
        for (uint256 i; i < length; ++i) {
            uint256 reserveAmount = Math.mulDiv(shares, _units[i], CadraConstants.SHARE_SCALE, Math.Rounding.Ceil);
            uint256 feeAmount =
                Math.mulDiv(reserveAmount, issuanceFeeBps, CadraConstants.BPS_DENOMINATOR, Math.Rounding.Ceil);
            reserveAmounts[i] = reserveAmount;
            feeAmounts[i] = feeAmount;
            totalInputs[i] = reserveAmount + feeAmount;
        }
    }

    function previewRedeem(uint256 shares)
        public
        view
        returns (uint256[] memory grossAmounts, uint256[] memory feeAmounts, uint256[] memory netOutputs)
    {
        if (shares == 0) revert CadraErrors.ZeroAmount();
        uint256 length = _components.length;
        grossAmounts = new uint256[](length);
        feeAmounts = new uint256[](length);
        netOutputs = new uint256[](length);
        for (uint256 i; i < length; ++i) {
            uint256 grossAmount = Math.mulDiv(shares, _units[i], CadraConstants.SHARE_SCALE);
            uint256 feeAmount = (grossAmount * redemptionFeeBps) / CadraConstants.BPS_DENOMINATOR;
            grossAmounts[i] = grossAmount;
            feeAmounts[i] = feeAmount;
            netOutputs[i] = grossAmount - feeAmount;
        }
    }

    function mint(uint256 shares, address receiver, uint256[] calldata maxInputs)
        external
        override
        nonReentrant
        returns (uint256[] memory inputs)
    {
        if (paused) revert CadraErrors.ProtocolPaused();
        if (receiver == address(0)) revert CadraErrors.ZeroAddress();
        uint256 length = _components.length;
        if (maxInputs.length != length) revert CadraErrors.InvalidArrayLength();

        (uint256[] memory reserveAmounts, uint256[] memory feeAmounts, uint256[] memory totalInputs) =
            previewMint(shares);
        for (uint256 i; i < length; ++i) {
            address component = _components[i];
            if (!assetRegistry.isSetAssetActive(component)) revert CadraErrors.UnsupportedAsset(component);
            if (totalInputs[i] > maxInputs[i]) {
                revert CadraErrors.SlippageExceeded(i, maxInputs[i], totalInputs[i]);
            }
        }

        for (uint256 i; i < length; ++i) {
            IERC20 component = IERC20(_components[i]);
            _safeTransferFromExact(component, msg.sender, address(this), reserveAmounts[i]);
            if (feeAmounts[i] != 0) _safeTransferFromExact(component, msg.sender, feeRouter, feeAmounts[i]);
        }

        _mint(receiver, shares);
        _assertBacking();
        emit SetMinted(msg.sender, receiver, shares, reserveAmounts, feeAmounts);
        return totalInputs;
    }

    function redeem(uint256 shares, address receiver, uint256[] calldata minOutputs)
        external
        override
        nonReentrant
        returns (uint256[] memory outputs)
    {
        if (receiver == address(0)) revert CadraErrors.ZeroAddress();
        uint256 length = _components.length;
        if (minOutputs.length != length) revert CadraErrors.InvalidArrayLength();

        (, uint256[] memory feeAmounts, uint256[] memory netOutputs) = previewRedeem(shares);
        for (uint256 i; i < length; ++i) {
            if (netOutputs[i] < minOutputs[i]) {
                revert CadraErrors.SlippageExceeded(i, minOutputs[i], netOutputs[i]);
            }
        }

        _burn(msg.sender, shares);
        for (uint256 i; i < length; ++i) {
            IERC20 component = IERC20(_components[i]);
            if (feeAmounts[i] != 0) component.safeTransfer(feeRouter, feeAmounts[i]);
            if (netOutputs[i] != 0) component.safeTransfer(receiver, netOutputs[i]);
        }
        _assertBacking();
        emit SetRedeemed(msg.sender, receiver, shares, netOutputs, feeAmounts);
        return netOutputs;
    }

    function reserveState()
        external
        view
        override
        returns (address[] memory assets, uint256[] memory balances, uint256[] memory required)
    {
        uint256 length = _components.length;
        assets = _components;
        balances = new uint256[](length);
        required = new uint256[](length);
        for (uint256 i; i < length; ++i) {
            balances[i] = IERC20(assets[i]).balanceOf(address(this));
            required[i] = _requiredReserve(i, totalSupply());
        }
    }

    function setPaused(bool status) external override onlyFactory {
        paused = status;
        emit PauseStatusChanged(status);
    }

    function rescueExcess(address token, address receiver, uint256 amount) external override onlyFactory nonReentrant {
        if (receiver == address(0)) revert CadraErrors.ZeroAddress();
        uint256 balance = IERC20(token).balanceOf(address(this));
        uint256 reserved = 0;
        uint256 unit = unitOf[token];
        if (unit != 0) {
            reserved = Math.mulDiv(totalSupply(), unit, CadraConstants.SHARE_SCALE, Math.Rounding.Ceil);
        }
        if (balance < reserved || amount > balance - reserved) {
            revert CadraErrors.InsufficientReserve(token, reserved + amount, balance);
        }
        IERC20(token).safeTransfer(receiver, amount);
        emit ExcessRescued(token, receiver, amount);
    }

    function _requiredReserve(uint256 index, uint256 supply) private view returns (uint256) {
        return Math.mulDiv(supply, _units[index], CadraConstants.SHARE_SCALE, Math.Rounding.Ceil);
    }

    function _assertBacking() private view {
        uint256 supply = totalSupply();
        uint256 length = _components.length;
        for (uint256 i; i < length; ++i) {
            address component = _components[i];
            uint256 required = _requiredReserve(i, supply);
            uint256 balance = IERC20(component).balanceOf(address(this));
            if (balance < required) revert CadraErrors.InsufficientReserve(component, required, balance);
        }
    }

    function _safeTransferFromExact(IERC20 token, address from, address to, uint256 amount) private {
        if (amount == 0) return;
        uint256 beforeBalance = token.balanceOf(to);
        token.safeTransferFrom(from, to, amount);
        uint256 received = token.balanceOf(to) - beforeBalance;
        if (received != amount) revert CadraErrors.TransferAmountMismatch(address(token), amount, received);
    }
}
