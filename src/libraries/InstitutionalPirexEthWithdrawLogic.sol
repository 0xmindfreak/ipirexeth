// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {ERC20} from "solmate/tokens/ERC20.sol";
import {SafeTransferLib} from "solmate/utils/SafeTransferLib.sol";
import {DataTypes} from "./DataTypes.sol";
import {Constants} from "./Constants.sol";
import {Errors} from "./Errors.sol";
import {WrappedToken} from "../tokens/WrappedToken.sol";
import {AutoPxEth} from "../AutoPxEth.sol";
import {PxEth} from "../PxEth.sol";
import {IPirexFees} from "../interfaces/IPirexFees.sol";
import {UpxEth} from "../tokens/UpxEth.sol";
import {InstitutionalPirexEthValidationLogic} from "./InstitutionalPirexEthValidationLogic.sol";
import {InstitutionalPirexEthConfigurationLogic} from "./InstitutionalPirexEthConfigurationLogic.sol";
import {InstitutionalPirexEthGenericLogic} from "./InstitutionalPirexEthGenericLogic.sol";
import {ValidatorQueue} from "./ValidatorQueue.sol";

/**
 * @title InstitutionalPirexEthWithdrawLogic
 * @notice Library containing the logic for Institutional PirexEth operations.
 * @dev This library provides the implementation for various operations related to Institutional PirexEth.
 * @author redactedcartel.finance
 */
library InstitutionalPirexEthWithdrawLogic {
    /**
     * @dev This library extends the functionality of the DataTypes.ValidatorDeque data structure to facilitate validator management.
     */
    using ValidatorQueue for DataTypes.ValidatorDeque;

    /**
     * @notice Smart contract uses the SafeTransferLib library for secure ERC20 token transfers.
     * @dev    The SafeTransferLib library provides enhanced safety checks and error handling for ERC20 token transfers,
     *         reducing the risk of common vulnerabilities such as reentrancy attacks. By using this library,
     *         the smart contract ensures safer and more reliable interactions with ERC20 tokens.
     */
    using SafeTransferLib for ERC20;

    /**
     * @notice Event emitted when an emergency withdrawal occurs.
     * @dev    Use this event to log details about emergency withdrawals, including the receiver's address, the token involved, and the withdrawn amount.
     * @param  receiver address  indexed  Address of the receiver of the emergency withdrawal.
     * @param  token    address  indexed  Address of the token involved in the emergency withdrawal.
     * @param  amount   uint256           Amount withdrawn in the emergency withdrawal.
     */
    event EmergencyWithdrawal(
        address indexed receiver,
        address indexed token,
        uint256 amount
    );

    /**
     * @notice Emitted when a validator is dissolved.
     * @dev    This event is triggered when a validator is dissolved, indicating the update of the validator state.
     * @param  pubKey  bytes  Public key of the dissolved validator.
     */
    event DissolveValidator(bytes pubKey);

    /**
     * @notice Event emitted when a redemption is initiated by burning pxETH in return for upxETH.
     * @dev    Use this event to log details about the redemption initiation, including the redeemed asset amount, post-fee amount, and the receiver's address.
     * @param  assets         uint256           Amount of pxETH burnt for the redemption.
     * @param  postFeeAmount  uint256           Amount of pxETH distributed to the receiver after deducting fees.
     * @param  receiver       address  indexed  Address of the receiver of the upxETH.
     */
    event InitiateRedemption(
        uint256 assets,
        uint256 postFeeAmount,
        address indexed receiver
    );

    /**
     * @notice Event emitted when pxETH is redeemed for ETH with fees.
     * @dev    Use this event to log details about pxETH redemption, including the redeemed asset amount, post-fee amount, and the receiver's address.
     * @param  assets         uint256           Amount of pxETH redeemed.
     * @param  postFeeAmount  uint256           Amount of ETH received by the receiver after deducting fees.
     * @param  _receiver      address  indexed  Address of the receiver of the redeemed ETH.
     */
    event RedeemWithIPxEth(
        uint256 assets,
        uint256 postFeeAmount,
        address indexed _receiver
    );

    /**
     * @notice Event emitted when ETH is redeemed using UpxETH.
     * @dev    Use this event to log details about the redemption, including the tokenId, redeemed asset amount, and the receiver's address.
     * @param  tokenId   uint256           Identifier for the redemption batch.
     * @param  assets    uint256           Amount of ETH redeemed.
     * @param  receiver  address  indexed  Address of the receiver of the redeemed ETH.
     */
    event RedeemWithIUpxEth(
        uint256 tokenId,
        uint256 assets,
        address indexed receiver
    );

    /**
     * @notice Emitted when a validator is slashed.
     * @dev    This event is triggered when a validator is slashed, indicating the slashing action and its details.
     * @param  pubKey          bytes    Public key of the slashed validator.
     * @param  useBuffer       bool     Indicates whether a buffer is used during slashing.
     * @param  releasedAmount  uint256  Amount released from the Beacon chain.
     * @param  penalty         uint256  Penalty amount.
     */
    event SlashValidator(
        bytes pubKey,
        bool useBuffer,
        uint256 releasedAmount,
        uint256 penalty
    );

    /**
     * @notice Executes an emergency withdrawal.
     * @dev This function performs an emergency withdrawal of assets. It checks the validity of the emergency withdrawal parameters,
     *      updates the pending deposit if necessary, and transfers the withdrawn assets to the specified receiver.
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      Storage structure for Pirex Eth Validator variables.
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts Storage structure for Pirex Eth Validator contracts.
     * @param amount                     uint256                              The amount of assets to withdraw.
     * @param token                      address                              The address of the token to withdraw (use address(0) for ETH).
     * @param receiver                   address                              The address to receive the withdrawn assets.
     * @param burnerAccounts             mapping                              Burner accounts mapping.
     * @param $burnerAccounts            DataTypes.BurnerAccount[]            Burner accounts for maintaining pxEth peg when `token` is Eth
     */
    function executeEmergencyWithdraw(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        uint256 amount,
        address token,
        address receiver,
        mapping(address => bool) storage burnerAccounts,
        DataTypes.BurnerAccount[] memory $burnerAccounts
    ) external {
        InstitutionalPirexEthValidationLogic.validateEmergencyWithdraw(
            pirexEthValidatorVars.paused,
            amount,
            token,
            address(pirexEthValidatorContracts.institutionalPxEth),
            receiver
        );
        if (token == Constants.ETH) {
            uint256 _buffer = pirexEthValidatorVars.buffer;
            uint256 _pendingDeposit = pirexEthValidatorVars.pendingDeposit;
            uint256 _outstandingRedemptions = pirexEthValidatorVars
                .outstandingRedemptions;
            uint256 _totalEthBalance = _buffer +
                _pendingDeposit +
                _outstandingRedemptions;

            if (amount > _totalEthBalance) {
                revert Errors.NotEnoughETH();
            }

            uint256 _burnAmount;

            if (amount == _totalEthBalance) {
                pirexEthValidatorVars.pendingDeposit = 0;
                pirexEthValidatorVars.outstandingRedemptions = 0;
                _burnAmount = _buffer;
            } else {
                uint256 _remainingAmount = amount;

                if (_buffer >= _remainingAmount) {
                    _remainingAmount = 0;
                } else {
                    _remainingAmount -= _buffer;
                }

                _burnAmount = amount >= _buffer ? _buffer : amount;

                if (
                    _remainingAmount > 0 && _pendingDeposit >= _remainingAmount
                ) {
                    pirexEthValidatorVars.pendingDeposit -= _remainingAmount;
                    _remainingAmount = 0;
                } else if (_remainingAmount > 0) {
                    _remainingAmount -= _pendingDeposit;
                    pirexEthValidatorVars.pendingDeposit = 0;
                }

                if (
                    _remainingAmount > 0 &&
                    _outstandingRedemptions >= _remainingAmount
                ) {
                    pirexEthValidatorVars
                        .outstandingRedemptions -= _remainingAmount;
                    _remainingAmount = 0;
                }

                assert(_remainingAmount == 0);
            }

            // burn ipxEth and update Buffer
            InstitutionalPirexEthConfigurationLogic.updateBuffer(
                pirexEthValidatorVars,
                pirexEthValidatorContracts,
                burnerAccounts,
                _burnAmount,
                $burnerAccounts
            );

            // Handle ETH withdrawal
            (bool _success, ) = payable(receiver).call{value: amount}("");
            assert(_success);
        } else {
            ERC20(token).safeTransfer(receiver, amount);
        }
        emit EmergencyWithdrawal(receiver, token, amount);
    }

    /**
     * @notice Executes instant redemption with IUpxEth.
     * @dev This function performs an instant redemption with IUpxEth. It validates the redemption parameters, transfers the IUpxEth assets to the contract,
     *      unwraps IUpxEth for apxEth, redeems apxEth for pxETH, calculates fees, distributes fees, burns pxETH, and transfers the remaining assets to the receiver.
     * @param fees                       mapping                              Storage structure for fees.
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts Storage structure for Pirex Eth Validator contracts.
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      Storage structure for Pirex Eth Validator variables.
     * @param assets                     uint256                              The amount of IUpxEth to redeem.
     * @param receiver                   address                              The address to receive the redeemed assets.
     * @param pirexFees                  IPirexFees                           The interface for Pirex fees.
     * @return postFeeAmount             uint256                              The amount of pxETH to be transferred to the receiver after fees.
     * @return feeAmount                 uint256                              The amount of pxETH distributed as fees.
     */
    function instantRedeemWithIPxEth(
        mapping(DataTypes.Fees => uint32) storage fees,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        uint256 assets,
        address receiver,
        IPirexFees pirexFees
    ) external returns (uint256 postFeeAmount, uint256 feeAmount) {
        InstitutionalPirexEthValidationLogic.validateInstantRedeemWithIPxEth(
            assets,
            receiver
        );

        uint256 _pxEthAmount;
        (_pxEthAmount, postFeeAmount, feeAmount) = redeemPxEth(
            fees,
            DataTypes.Fees.InstantRedemption,
            assets,
            pirexEthValidatorContracts.institutionalPxEth,
            pirexEthValidatorContracts.autoPxEth
        );

        if (_pxEthAmount > pirexEthValidatorVars.buffer)
            revert Errors.NotEnoughBuffer();
        pirexEthValidatorVars.buffer -= _pxEthAmount;
        distributeFees(
            feeAmount,
            pirexEthValidatorContracts.institutionalPxEth,
            pirexFees
        );

        InstitutionalPirexEthConfigurationLogic.burnPxEth(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            _pxEthAmount
        );

        (bool _success, ) = payable(receiver).call{value: _pxEthAmount}("");
        assert(_success);

        emit RedeemWithIPxEth(assets, _pxEthAmount, receiver);
    }

    /**
     * @notice Executes redemption with IUpxEth.
     * @dev This function performs a redemption with IUpxEth. It validates the redemption parameters, checks the validator status,
     *      burns IUpxEth tokens, updates outstanding redemptions, emits an event, and transfers redeemed assets to the receiver.
     * @param status                     mapping                              Storage structure for validator statuses.
     * @param batchIdToValidator         mapping                              Storage structure for batch IDs to validator addresses.
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      Storage structure for Pirex Eth Validator variables.
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts Storage structure for Pirex Eth Validator contracts.
     * @param tokenId                    uint256                              The token ID representing the validator batch.
     * @param assets                     uint256                              The amount of IUpxEth to redeem.
     * @param receiver                   address                              The address to receive the redeemed assets.
     */
    function executeRedeemWithIUpxEth(
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        mapping(uint256 => bytes) storage batchIdToValidator,
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        uint256 tokenId,
        uint256 assets,
        address receiver
    ) public {
        InstitutionalPirexEthValidationLogic.validateRedeemWithIUpxEth(
            assets,
            receiver
        );

        DataTypes.ValidatorStatus _validatorStatus = status[
            batchIdToValidator[tokenId]
        ];

        if (
            _validatorStatus != DataTypes.ValidatorStatus.Dissolved &&
            _validatorStatus != DataTypes.ValidatorStatus.Slashed
        ) {
            revert Errors.StatusNotDissolvedOrSlashed();
        }

        if (pirexEthValidatorVars.outstandingRedemptions < assets)
            revert Errors.NotEnoughETH();

        pirexEthValidatorContracts.iupxEth.burn(msg.sender, tokenId, assets);

        pirexEthValidatorVars.outstandingRedemptions -= assets;

        emit RedeemWithIUpxEth(tokenId, assets, receiver);
        (bool _success, ) = payable(receiver).call{value: assets}("");
        assert(_success);
    }

    /**
     * @notice Executes dissolution of a validator.
     * @dev This function executes the dissolution of a validator. It updates the status of the validator to 'Dissolved',
     *      emits a DissolveValidator event, and increments the outstanding redemptions counter.
     * @param status                mapping                         Storage mapping for validator statuses.
     * @param pirexEthValidatorVars DataTypes.PirexEthValidatorVars Storage structure for PirexEth validator variables.
     * @param pubKey                bytes                           The public key of the validator to be dissolved.
     * @param amount                uint256                         The amount of ETH to be redeemed during the dissolution.
     * @param depositSize           uint256                         The original deposit size of the validator.
     */
    function executeDissolveValidator(
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        bytes memory pubKey,
        uint256 amount,
        uint256 depositSize
    ) external {
        InstitutionalPirexEthValidationLogic.validateDissolveValidator(
            status,
            pubKey,
            amount,
            depositSize
        );
        status[pubKey] = DataTypes.ValidatorStatus.Dissolved;
        emit DissolveValidator(pubKey);
        pirexEthValidatorVars.outstandingRedemptions += amount;
    }

    /**
     * @notice Executes initiation of the redemption process.
     * @dev This function initiates the redemption process by calculating the amount of pxETH to be redeemed,
     *      computing fees, and validating parameters. It then burns the required amount of pxETH, distributes fees,
     *      and triggers the redemption process.
     * @param fees                       mapping                              Storage mapping for fee rates.
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      Storage structure for PirexEth validator variables.
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts Storage structure for PirexEth validator contracts.
     * @param stakingValidators          DataTypes.ValidatorDeque             Storage structure for staking validators.
     * @param batchIdToValidator         mapping                              Storage mapping to track batch IDs to validator public keys.
     * @param status                     mapping                              Storage mapping for validator statuses.
     * @param initiateRedemptionParams   DataTypes.InitiateRedemptionParams   Parameters for initiating the redemption process.
     * @return ipxEthPostFeeAmount       uint256                              The amount of pxETH to be redeemed after deducting fees.
     * @return ipxEthFeeAmount           uint256                              The total fee amount deducted during redemption.
     */
    function executeInitiateRedemption(
        mapping(DataTypes.Fees => uint32) storage fees,
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        DataTypes.ValidatorDeque storage stakingValidators,
        mapping(uint256 => bytes) storage batchIdToValidator,
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        DataTypes.InitiateRedemptionParams memory initiateRedemptionParams
    ) external returns (uint256 ipxEthPostFeeAmount, uint256 ipxEthFeeAmount) {
        InstitutionalPirexEthValidationLogic.validateInitiateRedemption(
            initiateRedemptionParams.assets,
            initiateRedemptionParams.receiver
        );

        uint256 pxEthPostFeeAmount;
        (
            pxEthPostFeeAmount,
            ipxEthPostFeeAmount,
            ipxEthFeeAmount
        ) = redeemPxEth(
            fees,
            DataTypes.Fees.Redemption,
            initiateRedemptionParams.assets,
            pirexEthValidatorContracts.institutionalPxEth,
            pirexEthValidatorContracts.autoPxEth
        );

        validateInitiateRedemption(
            pirexEthValidatorVars.pendingWithdrawal,
            pxEthPostFeeAmount,
            initiateRedemptionParams.depositSize,
            initiateRedemptionParams.shouldTriggerValidatorExit,
            stakingValidators.count()
        );

        emit InitiateRedemption(
            pxEthPostFeeAmount,
            ipxEthPostFeeAmount,
            initiateRedemptionParams.receiver
        );

        InstitutionalPirexEthConfigurationLogic.burnPxEth(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            pxEthPostFeeAmount
        );

        distributeFees(
            ipxEthFeeAmount,
            pirexEthValidatorContracts.institutionalPxEth,
            initiateRedemptionParams.pirexFees
        );

        initiateRedemption(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            stakingValidators,
            batchIdToValidator,
            status,
            initiateRedemptionParams.depositSize,
            pxEthPostFeeAmount,
            initiateRedemptionParams.receiver,
            initiateRedemptionParams.shouldTriggerValidatorExit
        );
    }

    function executeBulkRedeemWithIUpxEth(
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        mapping(uint256 => bytes) storage batchIdToValidator,
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        uint256[] memory tokenIds,
        uint256[] memory amounts,
        address receiver
    ) external {
        uint256 _tLen = InstitutionalPirexEthValidationLogic
            .validateBulkRedeemWithIUpxEth(tokenIds, amounts);

        for (uint256 i; i < _tLen; ++i) {
            executeRedeemWithIUpxEth(
                status,
                batchIdToValidator,
                pirexEthValidatorVars,
                pirexEthValidatorContracts,
                tokenIds[i],
                amounts[i],
                receiver
            );
        }
    }

    /**
     * @notice This function is part of the redemption process and should only be called from within the `executeInitiateRedemption` function.
     * @dev Initiates the redemption process by adding the specified amount of pxETH to the pending withdrawal.
     *      Iteratively processes pending withdrawals in multiples of DEPOSIT_SIZE, triggering validator exits, updating
     *      batch information, and changing validator statuses accordingly. The process continues until the remaining
     *      pending withdrawal is less than DEPOSIT_SIZE. If `_shouldTriggerValidatorExit` is true and there's remaining
     *      pxETH after the redemption process, the function reverts, preventing partial initiation of redemption.
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      Storage structure for PirexEth validator variables.
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts Storage structure for PirexEth validator contracts.
     * @param stakingValidators          DataTypes.ValidatorDeque             Storage structure for staking validators.
     * @param batchIdToValidator         mapping                              Storage mapping to track batch IDs to validator public keys.
     * @param status                     mapping                              Storage mapping for validator statuses.
     * @param depositSize                uint256                              The size of each redemption batch.
     * @param pxEthAmount                uint256                              The amount of pxETH to be redeemed.
     * @param receiver                   address                              The receiver address for iupxETH.
     * @param shouldTriggerValidatorExit bool                                 Whether to initiate partial redemption with a validator exit or not.
     */
    function initiateRedemption(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        DataTypes.ValidatorDeque storage stakingValidators,
        mapping(uint256 => bytes) storage batchIdToValidator,
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        uint256 depositSize,
        uint256 pxEthAmount,
        address receiver,
        bool shouldTriggerValidatorExit
    ) public {
        pirexEthValidatorVars.pendingWithdrawal += pxEthAmount;

        while (pirexEthValidatorVars.pendingWithdrawal / depositSize != 0) {
            uint256 _allocationPossible = depositSize +
                pxEthAmount -
                pirexEthValidatorVars.pendingWithdrawal;

            pirexEthValidatorContracts.iupxEth.mint(
                receiver,
                pirexEthValidatorVars.batchId,
                _allocationPossible,
                ""
            );

            (bytes memory _pubKey, , , , ) = stakingValidators.getNext(
                pirexEthValidatorVars.withdrawalCredentials
            );

            pirexEthValidatorVars.pendingWithdrawal -= depositSize;
            pxEthAmount -= _allocationPossible;

            pirexEthValidatorContracts.oracleAdapter.requestVoluntaryExit(
                _pubKey
            );

            batchIdToValidator[pirexEthValidatorVars.batchId++] = _pubKey;
            status[_pubKey] = DataTypes.ValidatorStatus.Withdrawable;
        }

        if (shouldTriggerValidatorExit && pxEthAmount > 0)
            revert Errors.NoPartialInitiateRedemption();

        if (pxEthAmount > 0) {
            if (stakingValidators.count() == 0)
                revert Errors.NoValidatorsLeft();
            pirexEthValidatorContracts.iupxEth.mint(
                receiver,
                pirexEthValidatorVars.batchId,
                pxEthAmount,
                ""
            );
        }
    }

    /**
     * @notice This function modifies the state of the contract by transferring and unwrapping tokens. It should be
     *         called with caution to avoid unexpected side effects.
     * @dev This function calculates the apxEth amount by transferring the specified amount of institutionalPxEth
     *      from the caller to the contract, unwrapping it to obtain the equivalent amount of ETH, and then redeeming
     *      the corresponding amount of autoPxEth. The apxEth amount is determined based on the apxEth-ETH ratio during
     *      the current block.
     * @param  fees                mapping      Storage mapping for fee rates.
     * @param  ipxEthAmount        uint256      The amount of institutionalPxEth to be used in the calculation.
     * @param  institutionalPxEth  WrappedToken The contract representing the wrapped institutionalPxEth.
     * @param  autoPxEth           AutoPxEth    The contract representing the autoPxEth.
     * @return pxEthPostFeeAmount  uint256      The pxEth amount after unwrapping and redeeming ipxEth sans fee.
     * @return ipxEthPostFeeAmount uint256      The ipxEth amount sans fee
     * @return ipxEthFeeAmount     uint256      The ipxEth fee amount
     */
    function redeemPxEth(
        mapping(DataTypes.Fees => uint32) storage fees,
        DataTypes.Fees feeType,
        uint256 ipxEthAmount,
        WrappedToken institutionalPxEth,
        AutoPxEth autoPxEth
    )
        public
        returns (
            uint256 pxEthPostFeeAmount,
            uint256 ipxEthPostFeeAmount,
            uint256 ipxEthFeeAmount
        )
    {
        institutionalPxEth.transferFrom(
            msg.sender,
            address(this),
            ipxEthAmount
        );

        // Get the pxETH amounts for the receiver and the protocol (fees)
        (
            ipxEthPostFeeAmount,
            ipxEthFeeAmount
        ) = InstitutionalPirexEthGenericLogic.computeAssetAmounts(
            fees,
            feeType,
            ipxEthAmount
        );

        // unwrap ipxEth for apxEth
        institutionalPxEth.unwrap(address(this), ipxEthPostFeeAmount);

        // The apxETH amount is calculated as per apxETH-ETH ratio during current block
        pxEthPostFeeAmount = autoPxEth.redeem(
            ipxEthPostFeeAmount,
            address(this),
            address(this)
        );
    }

    /**
     * @notice Distributes fees to relevant contracts.
     * @dev This function distributes fees to relevant contracts.
     * @param feeAmount          uint256      The amount of the fee token to be distributed.
     * @param institutionalPxEth WrappedToken Institutional PxEth token address
     * @param pirexFees          IPirexFees   PirexFees contract address
     */
    function distributeFees(
        uint256 feeAmount,
        WrappedToken institutionalPxEth,
        IPirexFees pirexFees
    ) public {
        if (feeAmount != 0) {
            // Allow PirexFees to distribute fees directly
            institutionalPxEth.operatorApprove(
                address(this),
                address(pirexFees),
                feeAmount
            );

            // Distribute fees
            pirexFees.distributeFees(
                address(this),
                address(institutionalPxEth),
                feeAmount
            );
        }
    }

    /**
     * @notice This function performs validation and may revert the transaction if the provided parameters are invalid.
     * @dev This function performs validation checks on the parameters provided for initiating the redemption process.
     *      It calculates the required number of validators based on the pending withdrawal and post-fee amount, and
     *      ensures that there are enough staking validators available. If `shouldTriggerValidatorExit` is true, it
     *      verifies that there is at least one validator to trigger an exit.
     * @param pendingWithdrawal          uint256 The current pending withdrawal amount.
     * @param postFeeAmount              uint256 The amount to be withdrawn after applying fees.
     * @param depositSize                uint256 The size of each withdrawal deposit.
     * @param shouldTriggerValidatorExit bool    A flag indicating whether initiating redemption should trigger a validator exit.
     * @param stakingValidatorCount      uint256 The count of currently staking validators.
     */
    function validateInitiateRedemption(
        uint256 pendingWithdrawal,
        uint256 postFeeAmount,
        uint256 depositSize,
        bool shouldTriggerValidatorExit,
        uint256 stakingValidatorCount
    ) public pure {
        uint256 _requiredValidators = (pendingWithdrawal + postFeeAmount) /
            depositSize;

        if (shouldTriggerValidatorExit && _requiredValidators == 0)
            revert Errors.NoValidatorExit();

        if (_requiredValidators > stakingValidatorCount)
            revert Errors.NotEnoughValidators();
    }
}
