// SPDX-License-Identifier: AGPL-3.0-only
pragma solidity >=0.8.0;

/**
 * @dev Minimal ERC4626 interface to satisfy imports in RewardRecipientGateway.
 * This mirrors the function surface used by the project (totalAssets) while
 * keeping the canonical name/path expected from solmate.
 */
interface ERC4626 {
    function totalAssets() external view returns (uint256);
}
