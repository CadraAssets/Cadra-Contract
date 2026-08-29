// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { CadraSet } from "./CadraSet.sol";
import { CadraSetFactory } from "./CadraSetFactory.sol";
import { CadraSplitVault } from "./CadraSplitVault.sol";
import { CadraSplitFactory } from "./CadraSplitFactory.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraProtocolLens
/// @notice Read-only aggregation surface intended for the Cadra app and independent indexers.
contract CadraProtocolLens {
    struct SetSummary {
        address set;
        uint256 totalSupply;
        uint256 userBalance;
        uint16 issuanceFeeBps;
        uint16 redemptionFeeBps;
        bool paused;
    }

    struct SplitSummary {
        address split;
        address collateral;
        address seniorToken;
        address juniorToken;
        uint256 seniorSupply;
        uint256 juniorSupply;
        uint256 userSeniorBalance;
        uint256 userJuniorBalance;
        uint48 depositClose;
        uint48 maturity;
        bool paused;
        bool settled;
        uint256 settlementPriceE18;
    }

    CadraSetFactory public immutable setFactory;
    CadraSplitFactory public immutable splitFactory;

    constructor(address setFactory_, address splitFactory_) {
        if (setFactory_ == address(0) || splitFactory_ == address(0)) revert CadraErrors.ZeroAddress();
        setFactory = CadraSetFactory(setFactory_);
        splitFactory = CadraSplitFactory(splitFactory_);
    }

    function setSummaries(uint256 offset, uint256 limit, address user)
        external
        view
        returns (SetSummary[] memory summaries)
    {
        address[] memory sets = setFactory.allSets(offset, limit);
        summaries = new SetSummary[](sets.length);
        for (uint256 i; i < sets.length; ++i) {
            CadraSet set = CadraSet(sets[i]);
            summaries[i] = SetSummary({
                set: sets[i],
                totalSupply: set.totalSupply(),
                userBalance: set.balanceOf(user),
                issuanceFeeBps: set.issuanceFeeBps(),
                redemptionFeeBps: set.redemptionFeeBps(),
                paused: set.paused()
            });
        }
    }

    function splitSummaries(uint256 offset, uint256 limit, address user)
        external
        view
        returns (SplitSummary[] memory summaries)
    {
        address[] memory splits = splitFactory.allSplits(offset, limit);
        summaries = new SplitSummary[](splits.length);
        for (uint256 i; i < splits.length; ++i) {
            CadraSplitVault split = CadraSplitVault(splits[i]);
            address senior = address(split.seniorToken());
            address junior = address(split.juniorToken());
            summaries[i] = SplitSummary({
                split: splits[i],
                collateral: address(split.collateral()),
                seniorToken: senior,
                juniorToken: junior,
                seniorSupply: IERC20(senior).totalSupply(),
                juniorSupply: IERC20(junior).totalSupply(),
                userSeniorBalance: IERC20(senior).balanceOf(user),
                userJuniorBalance: IERC20(junior).balanceOf(user),
                depositClose: split.depositClose(),
                maturity: split.maturity(),
                paused: split.paused(),
                settled: split.settled(),
                settlementPriceE18: split.settlementPriceE18()
            });
        }
    }
}
