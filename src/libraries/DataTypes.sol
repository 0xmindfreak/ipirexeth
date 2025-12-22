// SPDX-License-Identifier: MIT

pragma solidity 0.8.25;

import {WrappedToken} from "../tokens/WrappedToken.sol";
import {AutoPxEth} from "../AutoPxEth.sol";
import {PxEth} from "../PxEth.sol";
import {IPirexFees} from "../interfaces/IPirexFees.sol";
import {UpxEth} from "../tokens/UpxEth.sol";
import {IOracleAdapter} from "../interfaces/IOracleAdapter.sol";

/**
 * @title DataTypes
 * @notice Library containing various data structures and enums for the PirexEth.
 * @dev This library provides data structures and enums crucial for the functionality of the Pirex protocol.
 * @author redactedcartel.finance
 */
library DataTypes {
    // Validator struct type
    struct Validator {
        // Publickey of the validator
        bytes pubKey;
        // Signature associated with the validator
        bytes signature;
        // Root hash of deposit data for the validator
        bytes32 depositDataRoot;
        // beneficiazry address to receive pxEth against preDeposit
        address receiver;
    }

    // ValidatorDeque struct type
    struct ValidatorDeque {
        // Beginning index of the validator deque
        int128 _begin;
        // End index of the validator deque
        int128 _end;
        // Mapping of validator index to Validator struct
        mapping(int128 => Validator) _validators;
    }

    // Burner Account Type
    struct BurnerAccount {
        // Address of the burner account
        address account;
        // Amount associated with the burner account
        uint256 amount;
    }

    // Configurable fees
    enum Fees {
        // Fee type for deposit
        Deposit,
        // Fee type for redemption
        Redemption,
        // Fee type for instant redemption
        InstantRedemption
    }

    // Configurable contracts
    enum Contract {
        // PxEth contract
        PxEth,
        // UpxEth contract
        UpxEth,
        // AutoPxEth contract
        AutoPxEth,
        // OracleAdapter contract
        OracleAdapter,
        // PirexEth contract
        PirexEth,
        // RewardRecipient contract
        RewardRecipient,
        // Institional PxEth contract
        InstitutionalPxEth
    }

    // Validator statuses
    enum ValidatorStatus {
        // The validator is not staking and has no defined status.
        None,
        // The validator is actively participating in the staking process.
        // It could be in one of the following states: pending_initialized, pending_queued, or active_ongoing.
        Staking,
        // The validator has proceed with the withdrawal process.
        // It represents a meta state for active_exiting, exited_unslashed, and the withdrawal process being possible.
        Withdrawable,
        // The validator's status indicating that ETH is released to the pirexEthValidators
        // It represents the withdrawal_done status.
        Dissolved,
        // The validator's status indicating that it has been slashed due to misbehavior.
        // It serves as a meta state encompassing active_slashed, exited_slashed,
        // and the possibility of starting the withdrawal process (withdrawal_possible) or already completed (withdrawal_done)
        // with the release of ETH, subject to a penalty for the misbehavior.
        Slashed
    }

    // PirexEth state variables
    struct PirexEthValidatorVars {
        // This variable represents the buffer amount,
        // which is utilized for immediate withdrawals and emergency top-ups.
        // It serves as a reserve to facilitate rapid withdrawals or cover unexpected events within the protocol.
        uint256 buffer;
        // This variable represents the upper limit for the buffer size,
        // determining the maximum amount that can be reserved for immediate withdrawals,
        // and emergency top-ups in the protocol.
        uint256 maxBufferSize;
        // This variable represents the percentage of the total supply of pxEth that is allocated
        // to determine the maximum buffer size. It influences the dynamic adjustment of the buffer
        // size based on the total supply of pxEth in the protocol.
        uint256 maxBufferSizePct;
        // This variable determines the maximum number of validators that can be processed in a single call to the `_deposit` function.
        // It helps control the efficiency and gas cost of the depositing process.
        uint256 maxProcessedValidatorCount;
        // This variable holds the status indicator (paused or not) for depositing Ether to the beacon chain deposit contract.
        uint256 depositEtherPaused;
        // This variable holds the amount of pending deposits that are waiting to be staked.
        //  It ensures that the buffer size is sufficient for multiples of DEPOSIT_SIZE, including preDepositAmount.
        uint256 pendingDeposit;
        // This variable holds the amount of Ether that is pending withdrawal,
        //  and it must be greater than or equal to multiples of DEPOSIT_SIZE.
        uint256 pendingWithdrawal;
        // This variable represents the amount of Ether available for redemptions by burning upxEth.
        uint256 outstandingRedemptions;
        // This variable represents the batch ID for a validator's voluntary exit.
        uint256 batchId;
        // This variable represents the block number until which ETH rewards are computed.
        uint256 endBlock;
        // The `paused` state variable indicates whether certain functionalities of the contract are currently paused or active.
        //  A value of 1 denotes a paused state, while 0 indicates the contract is not paused.
        uint256 paused;
        // This variable holds the withdrawal credentials, which are used to receive valdiator rewards
        bytes withdrawalCredentials;
    }

    // PirexEth Validator external contracts
    struct PirexEthValidatorContracts {
        // This variable holds the address of the Institutional UpxEth contract,
        // which represents pending redemption.
        UpxEth iupxEth;
        // This variable holds the address of the PxEth contract,
        // which represents ETH deposit made to Dinero protocol.
        PxEth pxEth;
        // This variable holds the address of the AutoPxEth contract,
        // which represents pxEth deposit to auto compounding vault.
        AutoPxEth autoPxEth;
        // This variable holds the address of the IPxEth contract,
        // which represents wrapped apxEth token.
        WrappedToken institutionalPxEth;
        // This variable holds the address of the OracleAdapter contract,
        // which is used to request validator exit and update its status to dissolves or slashed.
        IOracleAdapter oracleAdapter;
        // This variable holds the address of the entity designated to receive consensus,
        // execution and MEV rewards.
        address rewardRecipient;
    }

    // validator param struct
    struct ValidatorParams {
        // Publickey of the validator
        bytes pubKey;
        // validator withdrawal credentials
        bytes withdrawalCredentials;
        // Signature associated with the validator
        bytes signature;
        // Root hash of deposit data for the validator
        bytes32 depositDataRoot;
        // beneficiazry address to receive pxEth against preDeposit
        address receiver;
    }

    // redemption param struct
    struct InitiateRedemptionParams {
        //  Whether the initiation should trigger voluntary exit.
        bool shouldTriggerValidatorExit;
        // pirex fees contract address
        IPirexFees pirexFees;
        // address of the redemption receiver
        address receiver;
        // stake amount for beacon chain
        uint256 depositSize;
        // amount to redeem for ETH
        uint256 assets;
    }

    /*//////////////////////////////////////////////////////////////
                        VENDOR TYPES
    //////////////////////////////////////////////////////////////*/

    // https://github.com/aave/aave-v3-core/blob/6070e82d962d9b12835c88e68210d0e63f08d035/contracts/protocol/libraries/types/DataTypes.sol

    struct ReserveConfigurationMap {
        //bit 0-15: LTV
        //bit 16-31: Liq. threshold
        //bit 32-47: Liq. bonus
        //bit 48-55: Decimals
        //bit 56: reserve is active
        //bit 57: reserve is frozen
        //bit 58: borrowing is enabled
        //bit 59: stable rate borrowing enabled
        //bit 60: asset is paused
        //bit 61: borrowing in isolation mode is enabled
        //bit 62: siloed borrowing enabled
        //bit 63: flashloaning enabled
        //bit 64-79: reserve factor
        //bit 80-115 borrow cap in whole tokens, borrowCap == 0 => no cap
        //bit 116-151 supply cap in whole tokens, supplyCap == 0 => no cap
        //bit 152-167 liquidation protocol fee
        //bit 168-175 eMode category
        //bit 176-211 unbacked mint cap in whole tokens, unbackedMintCap == 0 => minting disabled
        //bit 212-251 debt ceiling for isolation mode with (ReserveConfiguration::DEBT_CEILING_DECIMALS) decimals
        //bit 252-255 unused

        uint256 data;
    }

    // https://github.com/aave/aave-v3-core/blob/6070e82d962d9b12835c88e68210d0e63f08d035/contracts/protocol/libraries/types/DataTypes.sol

    struct ReserveData {
        //stores the reserve configuration
        ReserveConfigurationMap configuration;
        //the liquidity index. Expressed in ray
        uint128 liquidityIndex;
        //the current supply rate. Expressed in ray
        uint128 currentLiquidityRate;
        //variable borrow index. Expressed in ray
        uint128 variableBorrowIndex;
        //the current variable borrow rate. Expressed in ray
        uint128 currentVariableBorrowRate;
        //the current stable borrow rate. Expressed in ray
        uint128 currentStableBorrowRate;
        //timestamp of last update
        uint40 lastUpdateTimestamp;
        //the id of the reserve. Represents the position in the list of the active reserves
        uint16 id;
        //aToken address
        address aTokenAddress;
        //stableDebtToken address
        address stableDebtTokenAddress;
        //variableDebtToken address
        address variableDebtTokenAddress;
        //address of the interest rate strategy
        address interestRateStrategyAddress;
        //the current treasury balance, scaled
        uint128 accruedToTreasury;
        //the outstanding unbacked aTokens minted through the bridging feature
        uint128 unbacked;
        //the outstanding debt borrowed against this asset in isolation mode
        uint128 isolationModeTotalDebt;
    }

    // https://github.com/aave/aave-v3-core/blob/6070e82d962d9b12835c88e68210d0e63f08d035/contracts/protocol/libraries/types/DataTypes.sol

    enum InterestRateMode {
        NONE,
        STABLE,
        VARIABLE
    }
}
