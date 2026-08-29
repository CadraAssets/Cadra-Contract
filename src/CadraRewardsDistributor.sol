// SPDX-License-Identifier: MIT
pragma solidity 0.8.30;

import {
    AccessControlDefaultAdminRules
} from "@openzeppelin/contracts/access/extensions/AccessControlDefaultAdminRules.sol";
import { Pausable } from "@openzeppelin/contracts/utils/Pausable.sol";
import { ReentrancyGuard } from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import { MerkleProof } from "@openzeppelin/contracts/utils/cryptography/MerkleProof.sol";
import { IERC20 } from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import { SafeERC20 } from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import { ICadraAssetRegistry } from "./interfaces/ICadraAssetRegistry.sol";
import { CadraErrors } from "./libraries/CadraErrors.sol";

/// @title CadraRewardsDistributor
/// @notice Distributes already-realized protocol fee assets through immutable, time-bounded Merkle campaigns.
/// @dev Campaign creation cannot mint value and cannot allocate more than the token balance already held.
/// @custom:security-contact security@cadra.xyz
contract CadraRewardsDistributor is AccessControlDefaultAdminRules, Pausable, ReentrancyGuard {
    using SafeERC20 for IERC20;

    bytes32 public constant CAMPAIGN_MANAGER_ROLE = keccak256("CAMPAIGN_MANAGER_ROLE");
    bytes32 public constant GUARDIAN_ROLE = keccak256("GUARDIAN_ROLE");

    struct Campaign {
        address rewardToken;
        address clawbackReceiver;
        bytes32 merkleRoot;
        uint128 totalAllocated;
        uint128 totalClaimed;
        uint48 deadline;
        bool clawedBack;
    }

    ICadraAssetRegistry public immutable assetRegistry;
    uint256 public nextCampaignId;
    mapping(uint256 campaignId => Campaign campaign) public campaigns;
    mapping(address token => uint256 amount) public reservedByToken;
    mapping(uint256 campaignId => mapping(uint256 wordIndex => uint256 claimedWord)) private _claimedBitMap;

    event CampaignCreated(
        uint256 indexed campaignId,
        address indexed rewardToken,
        bytes32 indexed merkleRoot,
        uint256 totalAllocated,
        uint48 deadline,
        address clawbackReceiver
    );
    event RewardsClaimed(uint256 indexed campaignId, uint256 indexed index, address indexed account, uint256 amount);
    event CampaignClawedBack(uint256 indexed campaignId, address indexed receiver, uint256 amount);
    event UnallocatedWithdrawn(address indexed token, address indexed receiver, uint256 amount);

    constructor(uint48 adminDelay, address admin, address campaignManager, address guardian, address registry)
        AccessControlDefaultAdminRules(adminDelay, admin)
    {
        if (admin == address(0) || campaignManager == address(0) || guardian == address(0) || registry == address(0)) {
            revert CadraErrors.ZeroAddress();
        }
        assetRegistry = ICadraAssetRegistry(registry);
        _grantRole(CAMPAIGN_MANAGER_ROLE, campaignManager);
        _grantRole(GUARDIAN_ROLE, guardian);
    }

    function createCampaign(
        address rewardToken,
        bytes32 merkleRoot,
        uint128 totalAllocated,
        uint48 deadline,
        address clawbackReceiver
    ) external onlyRole(CAMPAIGN_MANAGER_ROLE) returns (uint256 campaignId) {
        if (rewardToken == address(0) || clawbackReceiver == address(0)) {
            revert CadraErrors.ZeroAddress();
        }
        // Campaign validity is explicitly time-based; a small timestamp drift does not affect reserved accounting.
        // forge-lint: disable-next-line(block-timestamp)
        if (merkleRoot == bytes32(0) || totalAllocated == 0 || deadline <= block.timestamp) {
            revert CadraErrors.InvalidConfiguration();
        }
        if (!assetRegistry.assetConfig(rewardToken).registered) revert CadraErrors.UnsupportedAsset(rewardToken);

        uint256 balance = IERC20(rewardToken).balanceOf(address(this));
        uint256 reserved = reservedByToken[rewardToken];
        uint256 available = balance > reserved ? balance - reserved : 0;
        if (totalAllocated > available) {
            revert CadraErrors.InsufficientUnallocatedRewards(rewardToken, totalAllocated, available);
        }

        campaignId = nextCampaignId++;
        campaigns[campaignId] = Campaign({
            rewardToken: rewardToken,
            clawbackReceiver: clawbackReceiver,
            merkleRoot: merkleRoot,
            totalAllocated: totalAllocated,
            totalClaimed: 0,
            deadline: deadline,
            clawedBack: false
        });
        reservedByToken[rewardToken] = reserved + totalAllocated;
        emit CampaignCreated(campaignId, rewardToken, merkleRoot, totalAllocated, deadline, clawbackReceiver);
    }

    function claim(uint256 campaignId, uint256 index, address account, uint256 amount, bytes32[] calldata merkleProof)
        external
        whenNotPaused
        nonReentrant
    {
        Campaign storage campaign = campaigns[campaignId];
        if (campaign.rewardToken == address(0)) revert CadraErrors.InvalidConfiguration();
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp > campaign.deadline) revert CadraErrors.CampaignExpired(campaignId);
        if (isClaimed(campaignId, index)) revert CadraErrors.AlreadyClaimed(campaignId, index);
        bytes32 leaf = keccak256(bytes.concat(keccak256(abi.encode(index, account, amount))));
        if (!MerkleProof.verifyCalldata(merkleProof, campaign.merkleRoot, leaf)) {
            revert CadraErrors.InvalidMerkleProof();
        }
        uint256 remainingAllocation = uint256(campaign.totalAllocated) - uint256(campaign.totalClaimed);
        if (amount > remainingAllocation || amount > type(uint128).max) {
            revert CadraErrors.InvalidConfiguration();
        }

        _setClaimed(campaignId, index);
        // The bound above proves that the narrowing cast cannot truncate.
        // forge-lint: disable-next-line(unsafe-typecast)
        campaign.totalClaimed += uint128(amount);
        reservedByToken[campaign.rewardToken] -= amount;
        IERC20(campaign.rewardToken).safeTransfer(account, amount);
        emit RewardsClaimed(campaignId, index, account, amount);
    }

    function clawback(uint256 campaignId) external nonReentrant {
        Campaign storage campaign = campaigns[campaignId];
        if (campaign.rewardToken == address(0)) revert CadraErrors.InvalidConfiguration();
        // forge-lint: disable-next-line(block-timestamp)
        if (block.timestamp <= campaign.deadline) revert CadraErrors.CampaignActive(campaignId);
        if (campaign.clawedBack) revert CadraErrors.InvalidConfiguration();

        campaign.clawedBack = true;
        uint256 remaining = uint256(campaign.totalAllocated) - uint256(campaign.totalClaimed);
        reservedByToken[campaign.rewardToken] -= remaining;
        if (remaining != 0) IERC20(campaign.rewardToken).safeTransfer(campaign.clawbackReceiver, remaining);
        emit CampaignClawedBack(campaignId, campaign.clawbackReceiver, remaining);
    }

    function withdrawUnallocated(address token, address receiver, uint256 amount)
        external
        onlyRole(DEFAULT_ADMIN_ROLE)
        nonReentrant
    {
        if (receiver == address(0)) revert CadraErrors.ZeroAddress();
        uint256 balance = IERC20(token).balanceOf(address(this));
        uint256 reserved = reservedByToken[token];
        uint256 available = balance > reserved ? balance - reserved : 0;
        if (amount > available) revert CadraErrors.InsufficientUnallocatedRewards(token, amount, available);
        IERC20(token).safeTransfer(receiver, amount);
        emit UnallocatedWithdrawn(token, receiver, amount);
    }

    function isClaimed(uint256 campaignId, uint256 index) public view returns (bool) {
        uint256 wordIndex = index >> 8;
        uint256 bitIndex = index & 255;
        return (_claimedBitMap[campaignId][wordIndex] & (2 ** bitIndex)) != 0;
    }

    function unallocatedBalance(address token) external view returns (uint256) {
        uint256 balance = IERC20(token).balanceOf(address(this));
        uint256 reserved = reservedByToken[token];
        return balance > reserved ? balance - reserved : 0;
    }

    function pause() external onlyRole(GUARDIAN_ROLE) {
        _pause();
    }

    function unpause() external onlyRole(DEFAULT_ADMIN_ROLE) {
        _unpause();
    }

    function _setClaimed(uint256 campaignId, uint256 index) private {
        uint256 wordIndex = index >> 8;
        uint256 bitIndex = index & 255;
        _claimedBitMap[campaignId][wordIndex] |= 2 ** bitIndex;
    }
}
