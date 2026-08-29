// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import { ISettlementOracle } from "../interfaces/ISettlementOracle.sol";
import { CadraErrors } from "../libraries/CadraErrors.sol";

interface IDataStreamsVerifierProxy {
    function verify(bytes calldata payload, bytes calldata parameterPayload)
        external
        payable
        returns (bytes memory verifierResponse);
}

/// @title ChainlinkDataStreamsOracle
/// @notice Verifies a Chainlink Data Streams v3/v4 report whose validity interval contains the Split maturity.
/// @dev Robinhood Chain uses the Data Streams verifier proxy. Subscription billing uses an empty parameter payload.
contract ChainlinkDataStreamsOracle is ISettlementOracle {
    struct ReportV3 {
        bytes32 feedId;
        uint32 validFromTimestamp;
        uint32 observationsTimestamp;
        uint192 nativeFee;
        uint192 linkFee;
        uint32 expiresAt;
        int192 price;
        int192 bid;
        int192 ask;
    }

    struct ReportV4 {
        bytes32 feedId;
        uint32 validFromTimestamp;
        uint32 observationsTimestamp;
        uint192 nativeFee;
        uint192 linkFee;
        uint32 expiresAt;
        int192 price;
        uint32 marketStatus;
    }

    IDataStreamsVerifierProxy public immutable verifier;
    bytes32 public immutable feedId;
    uint8 public immutable feedDecimals;
    uint8 public immutable reportVersion;

    constructor(address verifier_, bytes32 feedId_, uint8 feedDecimals_, uint8 reportVersion_) {
        if (verifier_ == address(0) || verifier_.code.length == 0) revert CadraErrors.ZeroAddress();
        if (feedId_ == bytes32(0) || feedDecimals_ > 18 || (reportVersion_ != 3 && reportVersion_ != 4)) {
            revert CadraErrors.InvalidConfiguration();
        }
        verifier = IDataStreamsVerifierProxy(verifier_);
        feedId = feedId_;
        feedDecimals = feedDecimals_;
        reportVersion = reportVersion_;
    }

    function settlementPrice(uint48 maturity, bytes calldata signedReport)
        external
        returns (uint256 priceE18, uint48 observedAt)
    {
        bytes memory verified = verifier.verify(signedReport, bytes(""));
        bytes32 reportFeedId;
        uint32 validFrom;
        uint32 observed;
        int192 price;

        if (reportVersion == 3) {
            ReportV3 memory report = abi.decode(verified, (ReportV3));
            (reportFeedId, validFrom, observed, price) =
            (report.feedId, report.validFromTimestamp, report.observationsTimestamp, report.price);
        } else {
            ReportV4 memory report = abi.decode(verified, (ReportV4));
            (reportFeedId, validFrom, observed, price) =
            (report.feedId, report.validFromTimestamp, report.observationsTimestamp, report.price);
        }

        if (reportFeedId != feedId || price <= 0 || uint256(validFrom) > maturity || uint256(observed) < maturity) {
            revert CadraErrors.InvalidOracleObservation();
        }

        // Positivity is checked above and uint32 always fits uint48.
        // forge-lint: disable-next-line(unsafe-typecast)
        priceE18 = uint256(int256(price)) * (10 ** (18 - feedDecimals));
        observedAt = uint48(observed);
    }
}
