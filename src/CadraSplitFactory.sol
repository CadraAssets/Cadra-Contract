// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {
    AccessControlDefaultAdminRules
} from "@openzeppelin/contracts/access/extensions/AccessControlDefaultAdminRules.sol";
import { Clones } from "@openzeppelin/contracts/proxy/Clones.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { ICadraAssetRegistry } from "./interfaces/ICadraAssetRegistry.sol";
import { CadraSplitVault } from "./CadraSplitVault.sol";
import { CadraConstants } from "./libraries/CadraConstants.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraSplitFactory
/// @notice Canonical registry and deployment authority for immutable Cadra Split maturities.
/// @custom:security-contact security@cadra.xyz
contract CadraSplitFactory is AccessControlDefaultAdminRules, ReentrancyGuard {
    bytes32 public constant SPLIT_CREATOR_ROLE = keccak256("SPLIT_CREATOR_ROLE");
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");
    uint48 public constant MAX_SETTLEMENT_DELAY = 7 days;

    struct SplitConfig {
        string seniorName;
        string seniorSymbol;
        string juniorName;
        string juniorSymbol;
        address collateral;
        address settlementOracle;
        uint256 seniorNotionalUsdE18;
        uint48 depositClose;
        uint48 maturity;
        uint48 maxSettlementDelay;
        uint16 depositFeeBps;
        uint16 recombineFeeBps;
        uint16 redemptionFeeBps;
    }

    ICadraAssetRegistry public immutable assetRegistry;
    address public immutable feeRouter;
    address public immutable splitImplementation;
    address[] private _allSplits;
    mapping(address split => bool canonical) public isSplit;
    mapping(bytes32 configHash => address split) public splitByConfigHash;

    event SplitCreated(address indexed split, bytes32 indexed configHash, SplitConfig config);

    constructor(
        uint48 adminDelay,
        address admin,
        address creator,
        address guardian,
        address registry,
        address feeRouter_
    ) AccessControlDefaultAdminRules(adminDelay, admin) {
        if (
            admin == address(0) || creator == address(0) || guardian == address(0) || registry == address(0)
                || feeRouter_ == address(0)
        ) revert CadraErrors.ZeroAddress();
        assetRegistry = ICadraAssetRegistry(registry);
        feeRouter = feeRouter_;
        splitImplementation = address(new CadraSplitVault());
        _grantRole(SPLIT_CREATOR_ROLE, creator);
        _grantRole(GUARDIAN_ROLE, guardian);
    }

    function createSplit(SplitConfig calldata config)
        external
        onlyRole(SPLIT_CREATOR_ROLE)
        nonReentrant
        returns (address split)
    {
        if (!assetRegistry.isCollateralActive(config.collateral)) {
            revert CadraErrors.UnsupportedAsset(config.collateral);
        }
        if (config.settlementOracle == address(0) || config.settlementOracle.code.length == 0) {
            revert CadraErrors.InvalidConfiguration();
        }
        // Maturity markets are explicitly timestamp-based; parameters use day-scale buffers.
        // forge-lint: disable-next-line(block-timestamp)
        if (
            config.seniorNotionalUsdE18 == 0 || config.seniorNotionalUsdE18 % CadraConstants.SHARE_SCALE != 0
                // forge-lint: disable-next-line(block-timestamp)
                || config.depositClose >= config.maturity || config.maturity <= block.timestamp
                || config.maxSettlementDelay == 0 || config.maxSettlementDelay > MAX_SETTLEMENT_DELAY
                || config.depositFeeBps > CadraConstants.MAX_PROTOCOL_FEE_BPS
                || config.recombineFeeBps > CadraConstants.MAX_PROTOCOL_FEE_BPS
                || config.redemptionFeeBps > CadraConstants.MAX_PROTOCOL_FEE_BPS
        ) revert CadraErrors.InvalidConfiguration();

        bytes32 configHash = keccak256(abi.encode(block.chainid, config));
        if (splitByConfigHash[configHash] != address(0)) revert CadraErrors.AlreadyExists(configHash);

        split = Clones.cloneDeterministic(splitImplementation, configHash);
        // Record canonical state before initialization. Any initialization failure reverts these writes atomically.
        splitByConfigHash[configHash] = split;
        isSplit[split] = true;
        _allSplits.push(split);
        CadraSplitVault(split)
            .initialize(
                config.seniorName,
                config.seniorSymbol,
                config.juniorName,
                config.juniorSymbol,
                address(assetRegistry),
                feeRouter,
                config.collateral,
                config.settlementOracle,
                config.seniorNotionalUsdE18,
                config.depositClose,
                config.maturity,
                config.maxSettlementDelay,
                config.depositFeeBps,
                config.recombineFeeBps,
                config.redemptionFeeBps
            );
        emit SplitCreated(split, configHash, config);
    }

    function setPauseStatus(address split, bool status) external {
        if (!isSplit[split]) revert CadraErrors.UnknownDeployment(split);
        if (status) {
            _checkRole(GUARDIAN_ROLE, msg.sender);
        } else {
            _checkRole(DEFAULT_ADMIN_ROLE, msg.sender);
        }
        CadraSplitVault(split).setPaused(status);
    }

    function rescueSplitExcess(address split, address token, address receiver, uint256 amount)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        if (!isSplit[split]) revert CadraErrors.UnknownDeployment(split);
        CadraSplitVault(split).rescueExcess(token, receiver, amount);
    }

    function allSplitsLength() external view returns (uint256) {
        return _allSplits.length;
    }

    function allSplits(uint256 offset, uint256 limit) external view returns (address[] memory splits) {
        uint256 length = _allSplits.length;
        if (offset >= length) return new address[](0);
        uint256 end = offset + limit;
        if (end > length) end = length;
        splits = new address[](end - offset);
        for (uint256 i = offset; i < end; ++i) {
            splits[i - offset] = _allSplits[i];
        }
    }
}
