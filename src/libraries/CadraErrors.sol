// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

library CadraErrors {
    error ZeroAddress();
    error ZeroAmount();
    error InvalidArrayLength();
    error InvalidConfiguration();
    error InvalidFee();
    error InvalidComponentOrder();
    error UnsupportedAsset(address asset);
    error UnsupportedDecimals(uint8 decimals);
    error TransferAmountMismatch(address token, uint256 expected, uint256 received);
    error SlippageExceeded(uint256 index, uint256 limit, uint256 actual);
    error InsufficientReserve(address token, uint256 required, uint256 available);
    error NotFactory();
    error NotVault();
    error ProtocolPaused();
    error AlreadyExists(bytes32 configHash);
    error UnknownDeployment(address deployment);
    error TooEarly(uint256 availableAt);
    error TooLate(uint256 deadline);
    error AlreadySettled();
    error NotSettled();
    error InvalidOracleObservation();
    error InvalidMerkleProof();
    error AlreadyClaimed(uint256 campaignId, uint256 index);
    error CampaignExpired(uint256 campaignId);
    error CampaignActive(uint256 campaignId);
    error InsufficientUnallocatedRewards(address token, uint256 requested, uint256 available);
}
