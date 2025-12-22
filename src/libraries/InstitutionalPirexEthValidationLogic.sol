// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {Errors} from "./Errors.sol";
import {Constants} from "./Constants.sol";
import {PxEth} from "../PxEth.sol";
import {DataTypes} from "./DataTypes.sol";

/**
 * @title InstitutionalPirexEthValidationLogic
 * @notice Library containing the logic for Institutional PirexEth validation operations.
 * @dev This library provides the implementation for various validation operations related to Institutional PirexEth.
 * @author redactedcartel.finance
 */
library InstitutionalPirexEthValidationLogic {
    /**
     * @notice Validates the setting of a contract address.
     * @dev This function checks the validity of setting a contract address.
     * @param contractAddress address             Contract address
     */
    function validateSetContract(address contractAddress) external pure {
        if (contractAddress == address(0)) revert Errors.ZeroAddress();
    }

    /**
     * @notice Validates the setting of the max buffer size percentage.
     * @dev This function checks the validity of setting the max buffer size percentage.
     * @param pct uint256 The new max buffer size percentage.
     */
    function validateSetMaxBufferSizePct(uint256 pct) external pure {
        if (pct > Constants.DENOMINATOR) {
            revert Errors.ExceedsMax();
        }
    }

    /**
     * @notice Validates the setting of the maximum processed validator count.
     * @dev This function checks the validity of setting the maximum processed validator count.
     * @param count uint256 The new maximum count of processed validators.
     */
    function validateSetMaxProcessedValidatorCount(
        uint256 count
    ) external pure {
        if (count == 0) {
            revert Errors.InvalidMaxProcessedCount();
        }
    }

    /**
     * @notice Validates emergency withdrawal parameters.
     * @dev This function checks the validity of emergency withdrawal parameters before processing the withdrawal.
     * @param paused   uint256    Pause status; should be Constants._NOT_PAUSED to proceed with the withdrawal.
     * @param amount   uint256    The amount to be withdrawn; must be greater than zero.
     * @param token    address    The token address to be withdrawn; should not be the same as the PxEth contract address.
     * @param ipxEth   address    ipxEth contract address.
     * @param receiver address    The address to receive the emergency withdrawal funds.
     */
    function validateEmergencyWithdraw(
        uint256 paused,
        uint256 amount,
        address token,
        address ipxEth,
        address receiver
    ) external pure {
        if (paused == Constants._NOT_PAUSED) revert Errors.NotPaused();
        if (receiver == address(0)) revert Errors.ZeroAddress();
        if (amount == 0) revert Errors.ZeroAmount();
        if (token == address(0)) revert Errors.ZeroAddress();
        if (token == address(ipxEth)) revert Errors.InvalidToken();
    }

    /**
     * @notice Validates and sets the maximum fee for a specific fee type.
     * @dev This function checks whether the specified fee is within the allowable range for the given fee type
     *      and sets the maximum fee accordingly.
     * @param maxFees mapping        The storage structure containing the maximum fees for different fee types.
     * @param f       DataTypes.Fees The fee type for which the maximum fee is being set.
     * @param fee     uint32         The new maximum fee to be set for the specified fee type.
     */
    function validateSetFee(
        mapping(DataTypes.Fees => uint32) storage maxFees,
        DataTypes.Fees f,
        uint32 fee
    ) external view {
        if (fee > maxFees[f]) revert Errors.InvalidFee();
    }

    /**
     * @notice Validates and sets the maximum fee for a specific fee type within the allowable range.
     * @dev This function checks whether the specified maximum fee is within the allowable range
     *      (between the current fee and the maximum denominator) for the given fee type and sets the maximum fee accordingly.
     * @param fees   mapping        The storage structure containing the current fees for different fee types.
     * @param f      DataTypes.Fees The fee type for which the maximum fee is being set.
     * @param maxFee uint32         The new maximum fee to be set for the specified fee type.
     */
    function validateSetMaxFee(
        mapping(DataTypes.Fees => uint32) storage fees,
        DataTypes.Fees f,
        uint32 maxFee
    ) external view {
        if (maxFee < fees[f] || maxFee > Constants.DENOMINATOR) {
            revert Errors.InvalidMaxFee();
        }
    }

    /**
     * @notice Validates the parameters for a deposit operation.
     * @dev This function checks whether the specified assets amount is non-zero and the receiver address is non-zero.
     * @param assets   uint256  The amount of assets (e.g., ETH) to be deposited.
     * @param receiver address  The recipient address for the deposit.
     */
    function validateDeposit(uint256 assets, address receiver) external pure {
        if (assets == 0) revert Errors.ZeroAmount();
        if (receiver == address(0)) revert Errors.ZeroAddress();
    }

    /**
     * @notice Validates whether privileged deposit is allowed.
     * @dev This function checks if depositing ether is not paused for privileged deposit operations.
     * @param pirexEthValidatorVars DataTypes.PirexEthValidatorVars Storage structure containing validator variables.
     */
    function validateDepositPrivileged(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars
    ) external view {
        if (pirexEthValidatorVars.depositEtherPaused == Constants._PAUSED)
            revert Errors.DepositingEtherPaused();
    }

    /**
     * @notice Validates parameters for initiating a redemption.
     * @dev This function checks the validity of redemption initiation parameters.
     * @param assets   uint256 The amount of assets to be redeemed.
     * @param receiver address The recipient address for the redeemed assets.
     */
    function validateInitiateRedemption(
        uint256 assets,
        address receiver
    ) external pure {
        if (assets == 0) revert Errors.ZeroAmount();
        if (receiver == address(0)) revert Errors.ZeroAddress();
    }

    /**
     * @notice Validates parameters for redeeming with institutional uPxEth.
     * @dev This function checks the validity of redemption parameters when using institutional uPxEth.
     * @param assets   uint256 The amount of assets to be redeemed.
     * @param receiver address The recipient address for the redeemed assets.
     */
    function validateRedeemWithIUpxEth(
        uint256 assets,
        address receiver
    ) external pure {
        if (assets == 0) revert Errors.ZeroAmount();
        if (receiver == address(0)) revert Errors.ZeroAddress();
    }

    /**
     * @notice Validates parameters for instant redeeming with institutional PxEth.
     * @dev This function checks the validity of redemption parameters when using institutional PxEth for instant redemption.
     * @param assets   uint256 The amount of assets to be instantly redeemed.
     * @param receiver address The recipient address for the instantly redeemed assets.
     */
    function validateInstantRedeemWithIPxEth(
        uint256 assets,
        address receiver
    ) external pure {
        if (assets == 0) revert Errors.ZeroAmount();
        if (receiver == address(0)) revert Errors.ZeroAddress();
    }

    /**
     * @notice Validates parameters for bulk redemption with IUpxEth.
     * @dev This function validates the parameters for bulk redemption with IUpxEth. It checks if the token IDs and amounts arrays
     *      are not empty, and their lengths match. Returns the length of the token IDs array.
     * @param tokenIds uint256[] An array of token IDs representing the validator batches for redemption.
     * @param amounts  uint256[] An array of amounts representing the IUpxEth to be redeemed for each corresponding token ID.
     * @return         uint256   The length of the token IDs array.
     */
    function validateBulkRedeemWithIUpxEth(
        uint256[] memory tokenIds,
        uint256[] memory amounts
    ) external pure returns (uint256) {
        uint256 tLen = tokenIds.length;
        uint256 aLen = amounts.length;

        if (tLen == 0) revert Errors.EmptyArray();
        if (tLen != aLen) revert Errors.MismatchedArrayLengths();

        return tLen;
    }

    /**
     * @notice Validates parameters for dissolving a validator.
     * @dev This function checks the validity of parameters when dissolving a validator.
     * @param status      mapping The storage mapping for validator status.
     * @param pubKey      bytes The public key of the validator to be dissolved.
     * @param amount      uint256 The amount to be dissolved, which should match the initial deposit size.
     * @param depositSize uint256 The initial deposit size of the validator.
     */
    function validateDissolveValidator(
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        bytes memory pubKey,
        uint256 amount,
        uint256 depositSize
    ) external view {
        if (amount != depositSize) revert Errors.InvalidAmount();
        if (status[pubKey] != DataTypes.ValidatorStatus.Withdrawable)
            revert Errors.NotWithdrawable();
    }

    /**
     * @notice Validates parameters for topping up the stake of a validator.
     * @dev This function checks the validity of parameters when topping up the stake of a validator.
     * @param status mapping The storage mapping for validator status.
     * @param pubKey bytes The public key of the validator to top up the stake for.
     */
    function validateTopUpStake(
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        bytes calldata pubKey
    ) external view {
        if (status[pubKey] != DataTypes.ValidatorStatus.Staking)
            revert Errors.ValidatorNotStaking();
    }
}
