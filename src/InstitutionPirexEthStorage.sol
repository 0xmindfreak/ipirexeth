// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {DataTypes} from "./libraries/DataTypes.sol";
import {IPirexEth} from "./interfaces/IPirexEth.sol";

/**
 * @title  InstitutionPirexEthStorage
 * @notice InstitutionPirexEth storage
 * @dev    This contract packages storage variable of InstitutionPirexEth
 * @author redactedcartel.finance
 */

abstract contract InstitutionPirexEthStorage is IPirexEth {
    /**
     * @notice Reserved storage space for future layout changes.
     * @dev This reserved storage space ensures compatibility with future upgrades or changes to the contract's storage layout.
     *      It is left unused but reserved to accommodate potential modifications without affecting existing storage variables.
     */
    uint256[50] private ______gap;
    
    /**
     * @notice Storage layout for the PirexEthValidatorVars struct.
     * @dev This struct holds the storage variables for PirexEthValidators related to validator variables.
     */
    DataTypes.PirexEthValidatorVars public pirexEthValidatorVars;

    /**
     * @notice Storage layout for the PirexEthValidatorContracts struct.
     * @dev This struct holds the storage variables for PirexEthValidators related to contract addresses.
     */
    DataTypes.PirexEthValidatorContracts public pirexEthValidatorContracts;

    /**
     * @notice Queue to prioritize validator spinning on a FIFO basis.
     * @dev    This internal variable represents a deque (double-ended queue) used to prioritize validator
     *         spinning based on a First-In-First-Out (FIFO) basis.
     */
    DataTypes.ValidatorDeque internal _initializedValidators;

    /**
     * @notice Queue to prioritize the next validator to be exited when required on a FIFO basis.
     * @dev    This internal variable represents a deque (double-ended queue) used to prioritize validators
     *         for exiting based on a First-In-First-Out (FIFO) basis.
     */
    DataTypes.ValidatorDeque internal _stakingValidators;

    /**
     * @notice Validator statuses, mapping from validator public key to their status.
     * @dev    This mapping tracks the status of each validator, using their public key as the identifier.
     */
    mapping(bytes => DataTypes.ValidatorStatus) public status;

    /**
     * @notice Mapping from batchId to validator public key.
     * @dev    This mapping tracks the batch ID of each unstaked validator
     */
    mapping(uint256 => bytes) public batchIdToValidator;

    /**
     * @notice Accounts designated for burning pxEth when the buffer is used for top-up and the validator is slashed.
     * @dev    This mapping identifies accounts designated for burning pxEth under specific conditions.
     */
    mapping(address => bool) public burnerAccounts;

    /**
     * @notice Mapping of maximum fees allowed for different operations in the contract.
     * @dev    The `maxFees` mapping associates each fee type (Deposit, Redemption, InstantRedemption) with its corresponding maximum fee percentage.
     *         For example, a value of 200000 represents a maximum fee of 20% (200000 / 1000000).
     *         Developers can access and modify these maximum fees directly through this public mapping.
     */
    mapping(DataTypes.Fees => uint32) public maxFees;

    /**
     * @notice Mapping of fees for different operations in the contract.
     * @dev    The `fees` mapping associates each fee type (Deposit, Redemption, InstantRedemption) with its corresponding fee percentage.
     *         For example, a value of 5000 represents a 0.5% fee (5000 / 1000000).
     *         Developers can access and modify these fees directly through this public mapping.
     */
    mapping(DataTypes.Fees => uint32) public fees;
}
