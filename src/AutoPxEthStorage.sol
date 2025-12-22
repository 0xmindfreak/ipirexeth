// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {IPirexEth} from "./interfaces/IPirexEth.sol";

/**
 * @title AutoPxEthStorage
 * @notice Autocompounding vault storage
 * @dev This contract packages storage variable of AutoPxEth
 * @author redactedcartel.finance
 */

abstract contract AutoPxEthStorage {
    // State variables for tracking rewards and actively staked assets

    /**
     * @notice Reserved storage space for future layout changes.
     * @dev This reserved storage space ensures compatibility with future upgrades or changes to the contract's storage layout.
     *      It is left unused but reserved to accommodate potential modifications without affecting existing storage variables.
     */
    uint256[50] private ______gap;

    /**
     * @notice Reference to the PirexEth contract.
     */
    IPirexEth public pirexEth;

    /**
     * @notice Timestamp when the current rewards period will end.
     */
    uint256 public periodFinish;

    /**
     * @notice Rate at which rewards are distributed per second.
     */
    uint256 public rewardRate;

    /**
     * @notice Timestamp of the last update to the reward variables.
     */
    uint256 public lastUpdateTime;

    /**
     * @notice Accumulated reward per token stored.
     */
    uint256 public rewardPerTokenStored;

    /**
     * @notice Last calculated reward per token paid to stakers.
     */
    uint256 public rewardPerTokenPaid;

    /**
     * @notice Total rewards available for distribution.
     */
    uint256 public rewards;

    /**
     * @notice Total assets actively staked in the vault.
     */
    uint256 public totalStaked;

    // State variables related to fees
    /**
     * @notice Withdrawal penalty percentage.
     */
    uint256 public withdrawalPenalty;

    /**
     * @notice Platform fee percentage.
     */
    uint256 public platformFee;

    /**
     * @notice Address of the platform that receives fees.
     */
    address public platform;
}
