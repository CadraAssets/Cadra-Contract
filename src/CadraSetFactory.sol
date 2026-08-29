// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {
    AccessControlDefaultAdminRules
} from "@openzeppelin/contracts/access/extensions/AccessControlDefaultAdminRules.sol";
import { ICadraAssetRegistry } from "./interfaces/ICadraAssetRegistry.sol";
import { CadraSet } from "./CadraSet.sol";
import { CadraConstants } from "./libraries/CadraConstants.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraSetFactory
/// @notice Canonical registry and deployment authority for immutable Cadra Set markets.
/// @custom:security-contact security@cadra.xyz
contract CadraSetFactory is AccessControlDefaultAdminRules {
    bytes32 public constant SET_CREATOR_ROLE = keccak256("SET_CREATOR_ROLE");
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");

    ICadraAssetRegistry public immutable assetRegistry;
    address public immutable feeRouter;

    address[] private _allSets;
    mapping(address set => bool canonical) public isSet;
    mapping(bytes32 configHash => address set) public setByConfigHash;

    event SetCreated(
        address indexed set,
        bytes32 indexed configHash,
        string name,
        string symbol,
        address[] components,
        uint256[] units,
        uint16 issuanceFeeBps,
        uint16 redemptionFeeBps
    );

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
        _grantRole(SET_CREATOR_ROLE, creator);
        _grantRole(GUARDIAN_ROLE, guardian);
    }

    function createSet(
        string calldata name,
        string calldata symbol,
        address[] calldata components,
        uint256[] calldata units,
        uint16 issuanceFeeBps,
        uint16 redemptionFeeBps
    ) external onlyRole(SET_CREATOR_ROLE) returns (address set) {
        uint256 length = components.length;
        if (length == 0 || length > CadraConstants.MAX_SET_COMPONENTS || length != units.length) {
            revert CadraErrors.InvalidArrayLength();
        }
        if (
            issuanceFeeBps > CadraConstants.MAX_PROTOCOL_FEE_BPS
                || redemptionFeeBps > CadraConstants.MAX_PROTOCOL_FEE_BPS
        ) revert CadraErrors.InvalidFee();

        address previous = address(0);
        for (uint256 i; i < length; ++i) {
            address component = components[i];
            if (component <= previous) revert CadraErrors.InvalidComponentOrder();
            if (units[i] == 0) revert CadraErrors.InvalidConfiguration();
            if (!assetRegistry.isSetAssetActive(component)) revert CadraErrors.UnsupportedAsset(component);
            previous = component;
        }

        bytes32 configHash =
            keccak256(abi.encode(block.chainid, name, symbol, components, units, issuanceFeeBps, redemptionFeeBps));
        if (setByConfigHash[configHash] != address(0)) revert CadraErrors.AlreadyExists(configHash);

        set = address(
            new CadraSet{ salt: configHash }(
                name, symbol, address(assetRegistry), feeRouter, components, units, issuanceFeeBps, redemptionFeeBps
            )
        );
        setByConfigHash[configHash] = set;
        isSet[set] = true;
        _allSets.push(set);
        emit SetCreated(set, configHash, name, symbol, components, units, issuanceFeeBps, redemptionFeeBps);
    }

    function setPauseStatus(address set, bool status) external {
        if (!isSet[set]) revert CadraErrors.UnknownDeployment(set);
        if (status) {
            _checkRole(GUARDIAN_ROLE, msg.sender);
        } else {
            _checkRole(DEFAULT_ADMIN_ROLE, msg.sender);
        }
        CadraSet(set).setPaused(status);
    }

    function rescueSetExcess(address set, address token, address receiver, uint256 amount)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
    {
        if (!isSet[set]) revert CadraErrors.UnknownDeployment(set);
        CadraSet(set).rescueExcess(token, receiver, amount);
    }

    function allSetsLength() external view returns (uint256) {
        return _allSets.length;
    }

    function allSets(uint256 offset, uint256 limit) external view returns (address[] memory sets) {
        uint256 length = _allSets.length;
        if (offset >= length) return new address[](0);
        uint256 end = offset + limit;
        if (end > length) end = length;
        sets = new address[](end - offset);
        for (uint256 i = offset; i < end; ++i) {
            sets[i - offset] = _allSets[i];
        }
    }
}
