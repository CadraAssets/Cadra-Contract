// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { IERC20Metadata } from "@openzeppelin/contracts/token/ERC20/extensions/IERC20Metadata.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import { Initializable } from "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { Math } from "@openzeppelin/contracts/utils/math/Math.sol";
import { ICadraAssetRegistry } from "./interfaces/ICadraAssetRegistry.sol";
import { ICadraSplitVault } from "./interfaces/ICadraSplitVault.sol";
import { ISettlementOracle } from "./interfaces/ISettlementOracle.sol";
import { CadraTrancheToken } from "./CadraTrancheToken.sol";
import { CadraConstants } from "./libraries/CadraConstants.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraSplitVault
/// @notice Maturity-based collateral split into a USD-notional senior claim and residual collateral exposure.
/// @dev There are no price-triggered liquidations. At maturity the senior claim receives collateral first, capped by
///      the available collateral, and the junior claim receives the residual. The senior token is not guaranteed
/// stable. @custom:security-contact security@cadra.xyz
contract CadraSplitVault is ICadraSplitVault, Initializable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    address public factory;
    ICadraAssetRegistry public assetRegistry;
    address public feeRouter;
    IERC20 public collateral;
    uint8 public collateralDecimals;
    uint256 public collateralUnit;
    ISettlementOracle public settlementOracle;
    uint256 public seniorNotionalUsdE18;
    uint48 public depositClose;
    uint48 public maturity;
    uint48 public maxSettlementDelay;
    uint16 public depositFeeBps;
    uint16 public recombineFeeBps;
    uint16 public redemptionFeeBps;
    CadraTrancheToken public seniorToken;
    CadraTrancheToken public juniorToken;

    bool public paused;
    bool public settled;
    uint256 public settlementPriceE18;
    uint48 public settlementObservedAt;
    uint256 public seniorCollateralRemaining;
    uint256 public juniorCollateralRemaining;
    uint256 public seniorClaimsRemaining;
    uint256 public juniorClaimsRemaining;

    event SplitDeposited(
        address indexed caller,
        address indexed receiver,
        uint256 collateralAmount,
        uint256 seniorAmount,
        uint256 juniorAmount,
        uint256 feeAmount
    );
    event SplitRecombined(
        address indexed caller,
        address indexed receiver,
        uint256 seniorBurned,
        uint256 juniorBurned,
        uint256 collateralOutput,
        uint256 feeAmount
    );
    event SplitSettled(
        uint256 indexed priceE18, uint48 indexed observedAt, uint256 seniorCollateral, uint256 juniorCollateral
    );
    event TrancheRedeemed(
        bool indexed senior,
        address indexed caller,
        address indexed receiver,
        uint256 claimsBurned,
        uint256 collateralOutput,
        uint256 feeAmount
    );
    event PauseStatusChanged(bool indexed paused);
    event ExcessRescued(address indexed token, address indexed receiver, uint256 amount);

    modifier onlyFactory() {
        if (msg.sender != factory) revert CadraErrors.NotFactory();
        _;
    }

    constructor() {
        _disableInitializers();
    }

    function initialize(
        string memory seniorName,
        string memory seniorSymbol,
        string memory juniorName,
        string memory juniorSymbol,
        address registry,
        address feeRouter_,
        address collateral_,
        address oracle_,
        uint256 seniorNotionalUsdE18_,
        uint48 depositClose_,
        uint48 maturity_,
        uint48 maxSettlementDelay_,
        uint16 depositFeeBps_,
        uint16 recombineFeeBps_,
        uint16 redemptionFeeBps_
    ) external initializer {
        if (registry == address(0) || feeRouter_ == address(0) || collateral_ == address(0) || oracle_ == address(0)) revert CadraErrors.ZeroAddress();
        uint8 decimals_ = IERC20Metadata(collateral_).decimals();
        if (decimals_ > 18) revert CadraErrors.UnsupportedDecimals(decimals_);
        // Maturity markets are explicitly timestamp-based; parameters use day-scale buffers.
        // forge-lint: disable-next-line(block-timestamp)
        if (
            seniorNotionalUsdE18_ == 0 || seniorNotionalUsdE18_ % CadraConstants.SHARE_SCALE != 0
                // forge-lint: disable-next-line(block-timestamp)
                || depositClose_ >= maturity_ || maturity_ <= block.timestamp || maxSettlementDelay_ == 0
                || depositFeeBps_ > CadraConstants.MAX_PROTOCOL_FEE_BPS
                || recombineFeeBps_ > CadraConstants.MAX_PROTOCOL_FEE_BPS
                || redemptionFeeBps_ > CadraConstants.MAX_PROTOCOL_FEE_BPS
        ) revert CadraErrors.InvalidConfiguration();

        factory = msg.sender;
        assetRegistry = ICadraAssetRegistry(registry);
        feeRouter = feeRouter_;
        collateral = IERC20(collateral_);
        collateralDecimals = decimals_;
        collateralUnit = 10 ** decimals_;
        settlementOracle = ISettlementOracle(oracle_);
        seniorNotionalUsdE18 = seniorNotionalUsdE18_;
        depositClose = depositClose_;
        maturity = maturity_;
        maxSettlementDelay = maxSettlementDelay_;
        depositFeeBps = depositFeeBps_;
        recombineFeeBps = recombineFeeBps_;
        redemptionFeeBps = redemptionFeeBps_;
        seniorToken = new CadraTrancheToken(seniorName, seniorSymbol);
        juniorToken = new CadraTrancheToken(juniorName, juniorSymbol);
    }

    function previewDeposit(uint256 collateralAmount)
        public
        view
        returns (uint256 seniorAmount, uint256 juniorAmount, uint256 feeAmount, uint256 totalInput)
    {
        if (collateralAmount == 0) revert CadraErrors.ZeroAmount();
        juniorAmount = Math.mulDiv(collateralAmount, CadraConstants.SHARE_SCALE, collateralUnit);
        seniorAmount = Math.mulDiv(juniorAmount, seniorNotionalUsdE18, CadraConstants.SHARE_SCALE);
        feeAmount = Math.mulDiv(collateralAmount, depositFeeBps, CadraConstants.BPS_DENOMINATOR, Math.Rounding.Ceil);
        totalInput = collateralAmount + feeAmount;
    }

    function deposit(uint256 collateralAmount, address receiver, uint256 minSeniorOut, uint256 maxTotalInput)
        external
        nonReentrant
        returns (uint256 seniorAmount, uint256 juniorAmount)
    {
        if (paused) revert CadraErrors.ProtocolPaused();
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp >= depositClose) revert CadraErrors.TooLate(depositClose);
        if (receiver == address(0)) revert CadraErrors.ZeroAddress();
        if (!assetRegistry.isCollateralActive(address(collateral))) {
            revert CadraErrors.UnsupportedAsset(address(collateral));
        }

        uint256 feeAmount;
        uint256 totalInput;
        (seniorAmount, juniorAmount, feeAmount, totalInput) = previewDeposit(collateralAmount);
        if (seniorAmount < minSeniorOut) revert CadraErrors.SlippageExceeded(0, minSeniorOut, seniorAmount);
        if (totalInput > maxTotalInput) revert CadraErrors.SlippageExceeded(1, maxTotalInput, totalInput);

        _safeTransferFromExact(collateral, msg.sender, address(this), collateralAmount);
        if (feeAmount != 0) _safeTransferFromExact(collateral, msg.sender, feeRouter, feeAmount);
        seniorToken.mint(receiver, seniorAmount);
        juniorToken.mint(receiver, juniorAmount);
        _assertBacking();
        emit SplitDeposited(msg.sender, receiver, collateralAmount, seniorAmount, juniorAmount, feeAmount);
    }

    function previewRecombine(uint256 juniorAmount)
        public
        view
        returns (uint256 seniorAmount, uint256 grossCollateral, uint256 feeAmount, uint256 netCollateral)
    {
        if (juniorAmount == 0) revert CadraErrors.ZeroAmount();
        seniorAmount = Math.mulDiv(juniorAmount, seniorNotionalUsdE18, CadraConstants.SHARE_SCALE);
        grossCollateral = Math.mulDiv(juniorAmount, collateralUnit, CadraConstants.SHARE_SCALE);
        feeAmount = Math.mulDiv(grossCollateral, recombineFeeBps, CadraConstants.BPS_DENOMINATOR, Math.Rounding.Ceil);
        netCollateral = grossCollateral - feeAmount;
    }

    function recombine(uint256 juniorAmount, address receiver, uint256 maxSeniorBurn, uint256 minCollateralOut)
        external
        nonReentrant
        returns (uint256 collateralOut)
    {
        if (paused) revert CadraErrors.ProtocolPaused();
        // forge-lint: disable-next-line(block-timestamp)
        if (settled || block.timestamp >= maturity) revert CadraErrors.TooLate(maturity);
        if (receiver == address(0)) revert CadraErrors.ZeroAddress();

        (uint256 seniorAmount,, uint256 feeAmount, uint256 netCollateral) = previewRecombine(juniorAmount);
        if (seniorAmount > maxSeniorBurn) revert CadraErrors.SlippageExceeded(0, maxSeniorBurn, seniorAmount);
        if (netCollateral < minCollateralOut) {
            revert CadraErrors.SlippageExceeded(1, minCollateralOut, netCollateral);
        }

        seniorToken.burn(msg.sender, seniorAmount);
        juniorToken.burn(msg.sender, juniorAmount);
        if (feeAmount != 0) collateral.safeTransfer(feeRouter, feeAmount);
        if (netCollateral != 0) collateral.safeTransfer(receiver, netCollateral);
        _assertBacking();
        emit SplitRecombined(msg.sender, receiver, seniorAmount, juniorAmount, netCollateral, feeAmount);
        return netCollateral;
    }

    function settle(bytes calldata oracleData) external nonReentrant {
        if (settled) revert CadraErrors.AlreadySettled();
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp < maturity) revert CadraErrors.TooEarly(maturity);

        // Set before the external verifier call; a verifier failure rolls this write back atomically.
        settled = true;
        (uint256 priceE18, uint48 observedAt) = settlementOracle.settlementPrice(maturity, oracleData);
        if (
            priceE18 == 0 || observedAt < maturity
                || uint256(observedAt) > uint256(maturity) + uint256(maxSettlementDelay)
        ) revert CadraErrors.InvalidOracleObservation();

        uint256 collateralBalance = collateral.balanceOf(address(this));
        uint256 seniorSupply = seniorToken.totalSupply();
        uint256 juniorSupply = juniorToken.totalSupply();
        uint256 seniorAllocation = Math.mulDiv(seniorSupply, collateralUnit, priceE18);
        if (seniorAllocation > collateralBalance) seniorAllocation = collateralBalance;

        settlementPriceE18 = priceE18;
        settlementObservedAt = observedAt;
        seniorCollateralRemaining = seniorAllocation;
        juniorCollateralRemaining = collateralBalance - seniorAllocation;
        seniorClaimsRemaining = seniorSupply;
        juniorClaimsRemaining = juniorSupply;
        emit SplitSettled(priceE18, observedAt, seniorAllocation, collateralBalance - seniorAllocation);
    }

    function redeemSenior(uint256 claimAmount, address receiver, uint256 minCollateralOut)
        external
        nonReentrant
        returns (uint256 collateralOut)
    {
        return _redeemTranche(true, claimAmount, receiver, minCollateralOut);
    }

    function redeemJunior(uint256 claimAmount, address receiver, uint256 minCollateralOut)
        external
        nonReentrant
        returns (uint256 collateralOut)
    {
        return _redeemTranche(false, claimAmount, receiver, minCollateralOut);
    }

    function reserveState() external view returns (uint256 balance, uint256 reserved, uint256 excess, bool isSettled) {
        balance = collateral.balanceOf(address(this));
        reserved = _reservedCollateral();
        excess = balance > reserved ? balance - reserved : 0;
        isSettled = settled;
    }

    function setPaused(bool status) external override onlyFactory {
        paused = status;
        emit PauseStatusChanged(status);
    }

    function rescueExcess(address token, address receiver, uint256 amount) external override onlyFactory nonReentrant {
        if (receiver == address(0)) revert CadraErrors.ZeroAddress();
        uint256 balance = IERC20(token).balanceOf(address(this));
        uint256 reserved = token == address(collateral) ? _reservedCollateral() : 0;
        if (balance < reserved || amount > balance - reserved) {
            revert CadraErrors.InsufficientReserve(token, reserved + amount, balance);
        }
        IERC20(token).safeTransfer(receiver, amount);
        emit ExcessRescued(token, receiver, amount);
    }

    function _redeemTranche(bool senior, uint256 claimAmount, address receiver, uint256 minCollateralOut)
        private
        returns (uint256 collateralOut)
    {
        if (!settled) revert CadraErrors.NotSettled();
        if (claimAmount == 0) revert CadraErrors.ZeroAmount();
        if (receiver == address(0)) revert CadraErrors.ZeroAddress();

        uint256 claimsRemaining = senior ? seniorClaimsRemaining : juniorClaimsRemaining;
        uint256 collateralRemaining = senior ? seniorCollateralRemaining : juniorCollateralRemaining;
        uint256 grossCollateral = claimAmount == claimsRemaining
            ? collateralRemaining
            : Math.mulDiv(claimAmount, collateralRemaining, claimsRemaining);
        uint256 feeAmount = (grossCollateral * redemptionFeeBps) / CadraConstants.BPS_DENOMINATOR;
        collateralOut = grossCollateral - feeAmount;
        if (collateralOut < minCollateralOut) {
            revert CadraErrors.SlippageExceeded(0, minCollateralOut, collateralOut);
        }

        if (senior) {
            seniorClaimsRemaining = claimsRemaining - claimAmount;
            seniorCollateralRemaining = collateralRemaining - grossCollateral;
            seniorToken.burn(msg.sender, claimAmount);
        } else {
            juniorClaimsRemaining = claimsRemaining - claimAmount;
            juniorCollateralRemaining = collateralRemaining - grossCollateral;
            juniorToken.burn(msg.sender, claimAmount);
        }
        if (feeAmount != 0) collateral.safeTransfer(feeRouter, feeAmount);
        if (collateralOut != 0) collateral.safeTransfer(receiver, collateralOut);
        _assertBacking();
        emit TrancheRedeemed(senior, msg.sender, receiver, claimAmount, collateralOut, feeAmount);
    }

    function _reservedCollateral() private view returns (uint256) {
        if (settled) return seniorCollateralRemaining + juniorCollateralRemaining;
        return Math.mulDiv(juniorToken.totalSupply(), collateralUnit, CadraConstants.SHARE_SCALE);
    }

    function _assertBacking() private view {
        uint256 required = _reservedCollateral();
        uint256 balance = collateral.balanceOf(address(this));
        if (balance < required) {
            revert CadraErrors.InsufficientReserve(address(collateral), required, balance);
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
