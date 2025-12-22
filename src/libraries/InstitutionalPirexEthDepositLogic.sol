// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {DataTypes} from "./DataTypes.sol";
import {Errors} from "./Errors.sol";
import {Constants} from "./Constants.sol";
import {AutoPxEth} from "../AutoPxEth.sol";
import {PxEth} from "../PxEth.sol";
import {InstitutionalPirexEthValidationLogic} from "./InstitutionalPirexEthValidationLogic.sol";
import {InstitutionalPirexEthConfigurationLogic} from "./InstitutionalPirexEthConfigurationLogic.sol";
import {IDepositContract} from "../interfaces/IDepositContract.sol";
import {ValidatorQueue} from "./ValidatorQueue.sol";

/**
 * @title  InstitutionalPirexEthDepositLogic
 * @notice Library containing the logic for Institutional PirexEth deposit operations.
 * @dev    This library provides the implementation for various deposit operations related to Institutional PirexEth.
 * @author redactedcartel.finance
 */
library InstitutionalPirexEthDepositLogic {
    /**
     * @dev This library extends the functionality of the DataTypes.ValidatorDeque data structure to facilitate validator management.
     */
    using ValidatorQueue for DataTypes.ValidatorDeque;

    /**
     * @notice Event emitted when ETH is deposited and minting ipxETH
     * @dev    Use this event to log details about the deposit, including the caller's address, the receiver's address, the deposited amount, and received ipxETH amount.
     * @param  caller          address  indexed  Address of the entity initiating the deposit.
     * @param  receiver        address  indexed  Address of the receiver of the minted ipxETH.
     * @param  deposited       uint256           Amount of ETH deposited.
     * @param  receivedAmount  uint256           Amount of ipxETH minted for the receiver.
     */
    event Deposit(
        address indexed caller,
        address indexed receiver,
        uint256 deposited,
        uint256 receivedAmount
    );

    /**
     * @notice Emitted when a validator is deposited, indicating the addition of a new validator.
     * @dev    This event is triggered when a user deposits ETH for staking, creating a new validator.
     *         Validators play a crucial role in the proof-of-stake consensus mechanism and contribute
     *         to the security and functionality of the network. The `pubKey` parameter represents the public key of the deposited validator.
     * @param  pubKey  bytes  Public key of the deposited validator.
     */
    event ValidatorDeposit(bytes pubKey);

    /**
     * @notice Emitted when a validator's stake is topped up.
     * @dev    This event is triggered when a validator's stake is topped up, indicating the top-up action and its details.
     * @param  pubKey       bytes    Public key of the topped-up validator.
     * @param  useBuffer    bool     Indicates whether a buffer is used during topping up.
     * @param  topUpAmount  uint256  Amount topped up.
     */
    event TopUp(bytes pubKey, bool useBuffer, uint256 topUpAmount);

    /**
     * @notice Emitted when harvesting rewards.
     * @dev    This event is triggered when rewards are harvested. The `amount` parameter indicates the amount of rewards harvested,
     *         and the `endBlock` parameter specifies the block until which ETH rewards are computed.
     * @param  amount    uint256  The amount of rewards harvested.
     * @param  endBlock  uint256  The block until which ETH rewards are computed.
     */
    event Harvest(uint256 amount, uint256 endBlock);

    /**
     * @notice Executes deposit operation.
     * @dev    This function executes the deposit operation.
     * @param  pirexEthValidatorVars       DataTypes.PirexEthValidatorVars       Variable storage structure
     * @param  pirexEthValidatorContracts  DataTypes.PirexEthValidatorContracts  Contracts storage structure
     * @param  initializedValidators       DataTypes.ValidatorDeque              Initialized validators storage
     * @param  stakingValidators           DataTypes.ValidatorDeque              Staking validators storage
     * @param  status                      mapping                               Validator status storage
     * @param  depositSize                 uint256                               Stake amount
     * @param  beaconChainDepositContract  address                               Beacon chain staking contract address
     * @param  preDepositAmount            uint256                               Validator initial stake amount
     * @param  assets                      uint256                               Eth deposit
     * @param  receiver                    address                               ipxEth recipient address
     * @return amount                      uint256                               ipxETH minted for the receiver
     */
    function executeDeposit(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        DataTypes.ValidatorDeque storage initializedValidators,
        DataTypes.ValidatorDeque storage stakingValidators,
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        uint256 depositSize,
        address beaconChainDepositContract,
        uint256 preDepositAmount,
        uint256 assets,
        address receiver,
        bool allowBeaconDeposit
    ) external returns (uint256 amount) {
        InstitutionalPirexEthValidationLogic.validateDeposit(assets, receiver);

        // Mint pxETH for the PirexEth contract first
        InstitutionalPirexEthConfigurationLogic.mintPxEth(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            address(this),
            assets
        );

        // Deposit pxETH into the autocompounding vault for apxEth
        // and then wrapping into ipxETH for the user
        uint256 apxEthShares = pirexEthValidatorContracts.autoPxEth.deposit(
            assets,
            address(this)
        );

        pirexEthValidatorContracts.institutionalPxEth.wrap(
            receiver,
            apxEthShares
        );

        addPendingDeposit(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            initializedValidators,
            stakingValidators,
            status,
            depositSize,
            beaconChainDepositContract,
            preDepositAmount,
            assets,
            allowBeaconDeposit
        );

        emit Deposit(msg.sender, receiver, assets, apxEthShares);

        amount = apxEthShares;
    }

    /**
     * @notice Initiate a privileged deposit to the ETH 2.0 deposit contract.
     * @dev    This function executes a privileged deposit by validating the conditions and then calling the generic deposit function.
     * @param  pirexEthValidatorVars DataTypes.PirexEthValidatorVars            The storage variable holding PirexEthValidators related state variables.
     * @param  pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts  The storage variable holding PirexEthValidators related contract addresses.
     * @param  initializedValidators DataTypes.ValidatorDeque                   The storage variable representing the deque of initialized validators.
     * @param  stakingValidators DataTypes.ValidatorDeque                       The storage variable representing the deque of staking validators.
     * @param  status                      mapping                              The storage variable representing the mapping of validator public keys to their status.
     * @param  depositSize                 uint256                              The amount of Ether to deposit.
     * @param  beaconChainDepositContract  address                              The address of the external beacon chain deposit contract.
     * @param  preDepositAmount            uint256                              The amount of Ether for pre-deposit.
     */
    function executeDepositPrivileged(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        DataTypes.ValidatorDeque storage initializedValidators,
        DataTypes.ValidatorDeque storage stakingValidators,
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        uint256 depositSize,
        address beaconChainDepositContract,
        uint256 preDepositAmount
    ) external {
        InstitutionalPirexEthValidationLogic.validateDepositPrivileged(
            pirexEthValidatorVars
        );
        deposit(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            initializedValidators,
            stakingValidators,
            status,
            depositSize,
            beaconChainDepositContract,
            preDepositAmount
        );
    }

    /**
     * @notice Executes the top-up stake operation.
     * @dev    This function allows users to top up the stake of an existing validator.
     * @param  pirexEthValidatorVars       DataTypes.PirexEthValidatorVars       Variable storage structure.
     * @param  pirexEthValidatorContracts  DataTypes.PirexEthValidatorContracts  Contracts storage structure.
     * @param  status                      mapping                               Storage for validator status.
     * @param  burnerAccounts              mapping                               Storage for burner accounts.
     * @param  pubKey                      bytes                                 Public key of the validator.
     * @param  signature                   bytes                                 Signature of the validator.
     * @param  depositDataRoot             bytes32                               Root of the deposit data.
     * @param  topUpAmount                 uint256                               Amount to be topped up.
     * @param  useBuffer                   bool                                  Flag indicating whether to use the buffer.
     * @param  burnerAccounts              DataTypes.BurnerAccount[]             Burner accounts for maintaining pxEth peg when `useBuffer` is true
     * @param  beaconChainDepositContract  address                               Beacon chain staking contract address.
     */
    function executeTopUpStake(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        mapping(address => bool) storage burnerAccounts,
        bytes memory pubKey,
        bytes memory signature,
        bytes32 depositDataRoot,
        uint256 topUpAmount,
        bool useBuffer,
        DataTypes.BurnerAccount[] memory $burnerAccounts,
        address beaconChainDepositContract
    ) external {
        InstitutionalPirexEthValidationLogic.validateTopUpStake(status, pubKey);

        if (useBuffer) {
            if (msg.value > 0) {
                revert Errors.NoETHAllowed();
            }
            InstitutionalPirexEthConfigurationLogic.updateBuffer(
                pirexEthValidatorVars,
                pirexEthValidatorContracts,
                burnerAccounts,
                topUpAmount,
                $burnerAccounts
            );
        } else if (msg.value != topUpAmount) {
            revert Errors.NoETH();
        }

        (bool success, ) = beaconChainDepositContract.call{value: topUpAmount}(
            abi.encodeCall(
                IDepositContract.deposit,
                (
                    pubKey,
                    pirexEthValidatorVars.withdrawalCredentials,
                    signature,
                    depositDataRoot
                )
            )
        );

        assert(success);

        emit TopUp(pubKey, useBuffer, topUpAmount);
    }

    /**
     * @notice Executes the harvest operation.
     * @dev    This function allows harvesting rewards and updating the end block for reward computation.
     * @param  pirexEthValidatorVars       DataTypes.PirexEthValidatorVars       Variable storage structure.
     * @param  pirexEthValidatorContracts  DataTypes.PirexEthValidatorContracts  Contracts storage structure.
     * @param  initializedValidators       DataTypes.ValidatorDeque              Storage for initialized validators.
     * @param  stakingValidators           DataTypes.ValidatorDeque              Storage for staking validators.
     * @param  status                      mapping                               Storage for validator status.
     * @param  depositSize                 uint256                               Stake amount.
     * @param  beaconChainDepositContract  address                               Beacon chain staking contract address.
     * @param  preDepositAmount            uint256                               Validator initial stake amount.
     * @param  endBlock                    uint256                               The block until which rewards are computed.
     * @param  ethAmount                   uint256                               Amount of rewards harvested.
     */
    function executeHarvest(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        DataTypes.ValidatorDeque storage initializedValidators,
        DataTypes.ValidatorDeque storage stakingValidators,
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        uint256 depositSize,
        address beaconChainDepositContract,
        uint256 preDepositAmount,
        uint256 endBlock,
        uint256 ethAmount
    ) external {
        if (ethAmount != 0) {
            // Update end block
            pirexEthValidatorVars.endBlock = endBlock;

            // Mint pxETH directly for the vault
            InstitutionalPirexEthConfigurationLogic.mintPxEth(
                pirexEthValidatorVars,
                pirexEthValidatorContracts,
                address(pirexEthValidatorContracts.autoPxEth),
                ethAmount
            );

            // Update rewards tracking with the newly added rewards
            pirexEthValidatorContracts.autoPxEth.notifyRewardAmount();

            // Direct the excess balance for pending deposit
            addPendingDeposit(
                pirexEthValidatorVars,
                pirexEthValidatorContracts,
                initializedValidators,
                stakingValidators,
                status,
                depositSize,
                beaconChainDepositContract,
                preDepositAmount,
                ethAmount,
                true
            );

            emit Harvest(ethAmount, endBlock);
        }
    }

    /**
     * @notice Adds the specified amount to the pending deposit, considering the available buffer space and deposit pause status.
     *         If the buffer space is available, it may be fully or partially utilized. The method then checks if depositing
     *         ETH is not paused and spins up a validator if conditions are met.
     * @dev    This function adds the specified amount to the pending deposit, taking into account buffer space and deposit pause status.
     *         If the buffer space is available, it may be fully or partially utilized. The function then checks if depositing ETH is not paused
     *         and spins up a validator if conditions are met.
     * @param  pirexEthValidatorVars       DataTypes.PirexEthValidatorVars       Variable storage structure.
     * @param  pirexEthValidatorContracts  DataTypes.PirexEthValidatorContracts  Contracts storage structure.
     * @param  initializedValidators       DataTypes.ValidatorDeque              Storage for initialized validators.
     * @param  stakingValidators           DataTypes.ValidatorDeque              Storage for staking validators.
     * @param  status                      mapping                               Storage for validator status.
     * @param  depositSize                 uint256                               Stake amount.
     * @param  beaconChainDepositContract  address                               Beacon chain staking contract address.
     * @param  preDepositAmount            uint256                               Validator initial stake amount.
     * @param  assets                      uint256                               The amount of ETH to be added to the pending deposit.
     */
    function addPendingDeposit(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        DataTypes.ValidatorDeque storage initializedValidators,
        DataTypes.ValidatorDeque storage stakingValidators,
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        uint256 depositSize,
        address beaconChainDepositContract,
        uint256 preDepositAmount,
        uint256 assets,
        bool allowBeaconDeposit
    ) public {
        uint256 _remainingBufferSpace = (
            pirexEthValidatorVars.maxBufferSize > pirexEthValidatorVars.buffer
                ? pirexEthValidatorVars.maxBufferSize -
                    pirexEthValidatorVars.buffer
                : 0
        );
        uint256 _remainingAmount = assets;

        if (_remainingBufferSpace != 0) {
            bool _canBufferSpaceFullyUtilized = _remainingBufferSpace <=
                _remainingAmount;
            pirexEthValidatorVars.buffer += _canBufferSpaceFullyUtilized
                ? _remainingBufferSpace
                : _remainingAmount;
            _remainingAmount -= _canBufferSpaceFullyUtilized
                ? _remainingBufferSpace
                : _remainingAmount;
        }

        pirexEthValidatorVars.pendingDeposit += _remainingAmount;

        if (
            allowBeaconDeposit &&
            pirexEthValidatorVars.depositEtherPaused == Constants._NOT_PAUSED
        ) {
            // Spin up a validator when possible
            deposit(
                pirexEthValidatorVars,
                pirexEthValidatorContracts,
                initializedValidators,
                stakingValidators,
                status,
                depositSize,
                beaconChainDepositContract,
                preDepositAmount
            );
        }
    }

    /**
     * @notice Processes the deposit of validators, taking into account the maximum processed validator count,
     *         the remaining deposit amount, and the status of initialized validators. It iterates through initialized
     *         validators, deposits them into the Beacon chain, mints pxETH if needed, and updates the validator status.
     * @dev    This function handles the deposit of validators by interacting with the Beacon chain and updating the necessary storage.
     *         It considers the maximum processed validator count, remaining deposit amount, and the status of initialized validators.
     *         The function iterates through initialized validators, deposits them into the Beacon chain, mints pxETH if a pre-deposit amount is specified,
     *         and updates the validator status to 'Staking'.
     * @param  pirexEthValidatorVars       DataTypes.PirexEthValidatorVars              Variable storage structure.
     * @param  pirexEthValidatorContracts  DataTypes.PirexEthValidatorContracts         Contracts storage structure.
     * @param  initializedValidators       DataTypes.ValidatorDeque                     Storage for initialized validators.
     * @param  stakingValidators           DataTypes.ValidatorDeque                     Storage for staking validators.
     * @param  status                      mapping(bytes => DataTypes.ValidatorStatus)  Storage for validator status.
     * @param  depositSize                 uint256                                      Stake amount.
     * @param  beaconChainDepositContract  address                                      Beacon chain staking contract address.
     * @param  preDepositAmount            uint256                                      Validator initial stake amount.
     */
    function deposit(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        DataTypes.ValidatorDeque storage initializedValidators,
        DataTypes.ValidatorDeque storage stakingValidators,
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        uint256 depositSize,
        address beaconChainDepositContract,
        uint256 preDepositAmount
    ) public {
        uint256 remainingCount = pirexEthValidatorVars
            .maxProcessedValidatorCount;
        uint256 _remainingdepositAmount = depositSize - preDepositAmount;

        while (
            initializedValidators.count() != 0 &&
            pirexEthValidatorVars.pendingDeposit >= _remainingdepositAmount &&
            remainingCount > 0
        ) {
            DataTypes.ValidatorParams memory validatorParams;
            // Get validator information
            (
                validatorParams.pubKey,
                validatorParams.withdrawalCredentials,
                validatorParams.signature,
                validatorParams.depositDataRoot,
                validatorParams.receiver
            ) = initializedValidators.getNext(
                pirexEthValidatorVars.withdrawalCredentials
            );

            // Make sure the validator hasn't been deposited into already
            // to prevent sending an extra eth equal to `_remainingdepositAmount`
            // until withdrawals are allowed
            if (
                status[validatorParams.pubKey] != DataTypes.ValidatorStatus.None
            ) revert Errors.NoUsedValidator();

            (bool success, ) = beaconChainDepositContract.call{
                value: _remainingdepositAmount
            }(
                abi.encodeCall(
                    IDepositContract.deposit,
                    (
                        validatorParams.pubKey,
                        validatorParams.withdrawalCredentials,
                        validatorParams.signature,
                        validatorParams.depositDataRoot
                    )
                )
            );

            assert(success);

            pirexEthValidatorVars.pendingDeposit -= _remainingdepositAmount;

            if (preDepositAmount != 0) {
                InstitutionalPirexEthConfigurationLogic.mintPxEth(
                    pirexEthValidatorVars,
                    pirexEthValidatorContracts,
                    address(this),
                    preDepositAmount
                );

                // Deposit pxETH into the autocompounding vault for apxEth
                // and then wrapping into ipxETH for the user
                uint256 apxEthShares = pirexEthValidatorContracts
                    .autoPxEth
                    .deposit(preDepositAmount, address(this));

                pirexEthValidatorContracts.institutionalPxEth.wrap(
                    validatorParams.receiver,
                    apxEthShares
                );
            }

            unchecked {
                --remainingCount;
            }

            status[validatorParams.pubKey] = DataTypes.ValidatorStatus.Staking;

            stakingValidators.add(
                DataTypes.Validator(
                    validatorParams.pubKey,
                    validatorParams.signature,
                    validatorParams.depositDataRoot,
                    validatorParams.receiver
                ),
                validatorParams.withdrawalCredentials
            );

            emit ValidatorDeposit(validatorParams.pubKey);
        }
    }
}
