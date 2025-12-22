// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {ERC20} from "solmate/tokens/ERC20.sol";
import {SafeTransferLib} from "solmate/utils/SafeTransferLib.sol";
import {DataTypes} from "./DataTypes.sol";
import {Errors} from "./Errors.sol";
import {Constants} from "./Constants.sol";
import {WrappedToken} from "../tokens/WrappedToken.sol";
import {AutoPxEth} from "../AutoPxEth.sol";
import {PxEth} from "../PxEth.sol";
import {UpxEth} from "../tokens/UpxEth.sol";
import {InstitutionalPirexEthValidationLogic} from "./InstitutionalPirexEthValidationLogic.sol";
import {IOracleAdapter} from "../interfaces/IOracleAdapter.sol";

/**
 * @title InstitutionalPirexEthConfigurationLogic
 * @notice Library containing the logic for Institutional PirexEth configurations.
 * @dev This library provides the implementation for various configuration operations related to Institutional PirexEth.
 * @author redactedcartel.finance
 */
library InstitutionalPirexEthConfigurationLogic {
    /**
     * @dev This library provides enhanced safety features for ERC20 token transfers, reducing the risk of common vulnerabilities.
     */
    using SafeTransferLib for ERC20;

    /**
     * @notice Emitted when a contract address is set.
     * @dev    This event is triggered when a contract address is set for a specific contract type.
     * @param  c                DataTypes.Contract  The type of the contract being set.
     * @param  contractAddress  address             The address of the contract being set.
     */
    event SetContract(DataTypes.Contract indexed c, address contractAddress);

    /**
     * @notice Emitted when the max buffer size percentage is set.
     * @dev    This event is triggered when the max buffer size percentage is updated.
     *         The `pct` parameter represents the new max buffer size percentage.
     * @param  pct  uint256  The new max buffer size percentage.
     */
    event SetMaxBufferSizePct(uint256 pct);

    /**
     * @notice Emitted when the maximum processed validator count is set.
     * @dev    This event is triggered when the maximum count of processed validators is set, indicating a change in the processing limit.
     * @param  count  uint256  The new maximum count of processed validators.
     */
    event SetMaxProcessedValidatorCount(uint256 count);

    /**
     * @notice Event emitted when the fee amount for a specific fee type is set.
     * @dev    Use this event to log changes in the fee amount for a particular fee type, including the fee type and the new fee amount.
     * @param  f    DataTypes.Fees  indexed (Deposit, Redemption, InstantRedemption) for which the fee amount is being set.
     * @param  fee  uint32                  New fee amount for the specified fee type.
     */
    event SetFee(DataTypes.Fees indexed f, uint32 fee);

    /**
     * @notice Event emitted when the maximum fee for a specific fee type is set.
     * @dev    Use this event to log changes in the maximum fee for a particular fee type, including the fee type and the new maximum fee.
     * @param  f       DataTypes.Fees  indexed  Deposit, Redemption or InstantRedemption for which the maximum fee is being set.
     * @param  maxFee  uint32                   New maximum fee amount for the specified fee type.
     */
    event SetMaxFee(DataTypes.Fees indexed f, uint32 maxFee);

    /**
     * @notice Emitted when a burner account is approved.
     * @dev    This event is triggered when a burner account is approved.
     *         The `account` parameter represents the approved burner account.
     * @param  account  address  The approved burner account.
     */
    event ApproveBurnerAccount(address indexed account);

    /**
     * @notice Emitted when a burner account is revoked.
     * @dev    This event is triggered when a burner account is revoked.
     *         The `account` parameter represents the revoked burner account.
     * @param  account  address  The revoked burner account.
     */
    event RevokeBurnerAccount(address indexed account);

    /**
     * @notice Emitted when the max buffer size is updated.
     * @dev    This event is triggered when max buffer size is updated
     * @param  maxBufferSize  uint256  The updated maximum buffer size.
     */
    event UpdateMaxBufferSize(uint256 maxBufferSize);

    /**
     * @notice Emitted when the withdrawal credentials are set.
     * @dev    This event is triggered when the withdrawal credentials are updated, indicating a change in the credentials used for validator withdrawals.
     * @param  withdrawalCredentials  bytes  The new withdrawal credentials.
     */
    event SetWithdrawCredentials(bytes withdrawalCredentials);

    /**
     * @notice Emitted when the status of depositing Ether is paused or unpaused.
     * @dev    This event is triggered when there is a change in the status of depositing Ether.
     *         The `newStatus` parameter indicates whether depositing Ether is currently paused or unpaused.
     *         Pausing depositing Ether can be useful in certain scenarios, such as during contract upgrades or emergency situations.
     * @param  newStatus  uint256  The new status indicating whether depositing Ether is paused or unpaused.
     */
    event DepositEtherPaused(uint256 newStatus);

    /**
     * @notice Event emitted when the contract's pause state is toggled.
     * @dev    Use this event to log changes in the contract's pause state, including the account triggering the change and the new state.
     * @param  account  address  Address of the entity toggling the pause state.
     * @param  state    uint256  New pause state: 1 for paused, 0 for not paused.
     */
    event SetPauseState(address account, uint256 state);

    /**
     * @notice Set contract address for a specific contract type.
     * @dev This function sets the contract address for UpxEth, PxEth, AutoPxEth, InstitutionalPxEth,
     *      OracleAdapter, and RewardRecipient.
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts Contract storage structure
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      Variables storage structure
     * @param _contract                  DataTypes.Contract                   Contract
     * @param contractAddress            address                              Contract address
     */
    function executeSetContract(
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.Contract _contract,
        address contractAddress
    ) external {
        InstitutionalPirexEthValidationLogic.validateSetContract(
            contractAddress
        );

        emit SetContract(_contract, contractAddress);

        if (_contract == DataTypes.Contract.UpxEth) {
            pirexEthValidatorContracts.iupxEth = UpxEth(contractAddress);
        } else if (_contract == DataTypes.Contract.PxEth) {
            pirexEthValidatorContracts.pxEth = PxEth(contractAddress);
        } else if (_contract == DataTypes.Contract.AutoPxEth) {
            ERC20 pxEthERC20 = ERC20(address(pirexEthValidatorContracts.pxEth));
            address oldAutoPxEth = address(
                pirexEthValidatorContracts.autoPxEth
            );

            if (oldAutoPxEth != address(0)) {
                pxEthERC20.safeApprove(oldAutoPxEth, 0);
            }

            pirexEthValidatorContracts.autoPxEth = AutoPxEth(contractAddress);

            pxEthERC20.safeApprove(address(contractAddress), type(uint256).max);
        } else if (_contract == DataTypes.Contract.InstitutionalPxEth) {
            ERC20 apxEthERC20 = ERC20(
                address(pirexEthValidatorContracts.autoPxEth)
            );
            address oldWrapper = address(
                pirexEthValidatorContracts.institutionalPxEth
            );

            if (oldWrapper != address(0)) {
                apxEthERC20.safeApprove(oldWrapper, 0);
            }

            pirexEthValidatorContracts.institutionalPxEth = WrappedToken(
                contractAddress
            );
            apxEthERC20.safeApprove(
                address(pirexEthValidatorContracts.institutionalPxEth),
                type(uint256).max
            );
        } else if (_contract == DataTypes.Contract.OracleAdapter) {
            pirexEthValidatorContracts.oracleAdapter = IOracleAdapter(
                contractAddress
            );
        } else if (_contract == DataTypes.Contract.RewardRecipient) {
            pirexEthValidatorContracts.rewardRecipient = contractAddress;
            pirexEthValidatorVars.withdrawalCredentials = abi.encodePacked(
                bytes1(0x01),
                bytes11(0x0),
                contractAddress
            );

            emit SetWithdrawCredentials(
                pirexEthValidatorVars.withdrawalCredentials
            );
        } else {
            revert Errors.UnrecognisedContract();
        }
    }

    /**
     * @notice Set the max buffer size percentage.
     * @dev This function allows setting the maximum buffer size percentage.
     * @param pirexEthValidatorVars DataTypes.PirexEthValidatorVars Variables storage structure
     * @param pct                   uint256                         The new max buffer size percentage.
     */
    function executeSetMaxBufferSizePct(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        uint256 pct
    ) external {
        InstitutionalPirexEthValidationLogic.validateSetMaxBufferSizePct(pct);
        emit SetMaxBufferSizePct(pct);
        pirexEthValidatorVars.maxBufferSizePct = pct;
        _updateMaxBufferSize(pirexEthValidatorVars, pirexEthValidatorContracts);
    }

    /**
     * @notice Set the maximum count of processed validators.
     * @dev This function allows setting the maximum count of processed validators,
     *      indicating a change in the processing limit.
     * @param pirexEthValidatorVars DataTypes.PirexEthValidatorVars Variables storage structure
     * @param count                 uint256                         The new maximum count of processed validators.
     */
    function executeSetMaxProcessedValidatorCount(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        uint256 count
    ) external {
        InstitutionalPirexEthValidationLogic
            .validateSetMaxProcessedValidatorCount(count);
        emit SetMaxProcessedValidatorCount(count);
        pirexEthValidatorVars.maxProcessedValidatorCount = count;
    }

    /**
     * @notice Set fee
     * @dev    This function allows an entity to set the fee amount for a specific fee type.
     * @param  maxFees mapping        Maximum fees mapping
     * @param  fees    mapping        Fees mapping
     * @param  f       DataTypes.Fees Fee
     * @param  fee     uint32         Fee amount
     */
    function executeSetFee(
        mapping(DataTypes.Fees => uint32) storage maxFees,
        mapping(DataTypes.Fees => uint32) storage fees,
        DataTypes.Fees f,
        uint32 fee
    ) external {
        InstitutionalPirexEthValidationLogic.validateSetFee(maxFees, f, fee);
        fees[f] = fee;
        emit SetFee(f, fee);
    }

    /**
     * @notice Set Max fee
     * @dev    This function allows an entity to set the maximum fee for a specific fee type.
     * @param  maxFees mapping        Maximum fees mapping
     * @param  fees    mapping        Fees mapping
     * @param  f       DataTypes.Fees Fee
     * @param  maxFee  uint32         Max fee amount
     */
    function executeSetMaxFee(
        mapping(DataTypes.Fees => uint32) storage maxFees,
        mapping(DataTypes.Fees => uint32) storage fees,
        DataTypes.Fees f,
        uint32 maxFee
    ) external {
        InstitutionalPirexEthValidationLogic.validateSetMaxFee(fees, f, maxFee);
        maxFees[f] = maxFee;
        emit SetMaxFee(f, maxFee);
    }

    /**
     * @notice Toggle the ability to deposit ETH to validators
     * @dev    Function to pause / unpause eth deposit.
     * @param  pirexEthValidatorVars DataTypes.PirexEthValidatorVars Variables storage structure
     */
    function executeTogglePauseDepositEther(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars
    ) external {
        pirexEthValidatorVars.depositEtherPaused = pirexEthValidatorVars
            .depositEtherPaused == Constants._NOT_PAUSED
            ? Constants._PAUSED
            : Constants._NOT_PAUSED;

        emit DepositEtherPaused(pirexEthValidatorVars.depositEtherPaused);
    }

    /**
     * @notice Toggle the contract's pause state
     * @dev    This function allows an entity to toggle the contract's pause state.
     * @param  pirexEthValidatorVars DataTypes.PirexEthValidatorVars Variables storage structure
     */
    function executeTogglePauseState(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars
    ) external {
        pirexEthValidatorVars.paused = pirexEthValidatorVars.paused ==
            Constants._PAUSED
            ? Constants._NOT_PAUSED
            : Constants._PAUSED;

        emit SetPauseState(msg.sender, pirexEthValidatorVars.paused);
    }

    /**
     * @notice Executes toggling of burner accounts.
     * @dev This function executes toggling of burner accounts.
     * @param burnerAccounts mapping   Burner accounts mapping
     * @param accounts       address[] Array of burner accounts
     * @param state          bool      State to be set for the burner accounts
     */
    function executeToggleBurnerAccounts(
        mapping(address => bool) storage burnerAccounts,
        address[] memory accounts,
        bool state
    ) external {
        uint256 _len = accounts.length;

        for (uint256 _i; _i < _len; ) {
            address account = accounts[_i];

            burnerAccounts[account] = state;

            if (state) {
                emit ApproveBurnerAccount(account);
            } else {
                emit RevokeBurnerAccount(account);
            }

            unchecked {
                ++_i;
            }
        }
    }

    /**
     * @notice Burns pxETH to update the maximum buffer size.
     * @dev This function burns pxETH to update the maximum buffer size.
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      The storage reference to the PirexEthValidatorVars struct.
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts The storage reference to the PirexEthValidatorContracts struct.
     * @param postFeeAmount              uint256                              The amount of pxETH tokens to burn.
     */
    function burnPxEth(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        uint256 postFeeAmount
    ) public {
        pirexEthValidatorContracts.pxEth.burn(address(this), postFeeAmount);
        _updateMaxBufferSize(pirexEthValidatorVars, pirexEthValidatorContracts);
    }

    /**
     * @notice Mints pxETH to update the maximum buffer size.
     * @dev This function mints pxETH to update the maximum buffer size.
     * @param   pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      The storage reference to the PirexEthValidatorVars struct.
     * @param   pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts The storage reference to the PirexEthValidatorContracts struct.
     * @param   account                    address                              The address to which pxETH tokens will be minted.
     * @param   postFeeAmount              uint256                              The amount of pxETH tokens to mint sans fee.
     */
    function mintPxEth(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        address account,
        uint256 postFeeAmount
    ) public {
        pirexEthValidatorContracts.pxEth.mint(account, postFeeAmount);
        _updateMaxBufferSize(pirexEthValidatorVars, pirexEthValidatorContracts);
    }

    /**
     * @notice Check if the contract has enough buffer to cover the specified amount.
     * @dev   Checks if the contract has enough buffer to cover the specified amount. Iterates through the provided
     *        `$burnerAccounts`, verifies each account's approval status, burns the corresponding amount of pxETH, and
     *        updates the buffer accordingly. Reverts if there is insufficient buffer, if an account is not approved, or
     *        if the sum of burned amounts does not match the specified amount.
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      Variables storage structure
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts Contracts storage structure
     * @param burnerAccounts             mapping                              Burner accounts mapping
     * @param amount                     uint256                              The amount to be updated in the buffer.
     * @param $burnerAccounts            DataTypes.BurnerAccount[]            Burner accounts for maintaining pxEth peg by burning `amount` pxEth.
     */
    function updateBuffer(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        mapping(address => bool) storage burnerAccounts,
        uint256 amount,
        DataTypes.BurnerAccount[] memory $burnerAccounts
    ) public {
        if (pirexEthValidatorVars.buffer < amount) {
            revert Errors.NotEnoughBuffer();
        }
        pirexEthValidatorVars.buffer -= amount;
        batchBurnPxEth(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            burnerAccounts,
            amount,
            $burnerAccounts
        );
    }

    /**
     * @notice Batch burn pxETH tokens from multiple burner accounts.
     * @dev Iterates through the provided `$burnerAccounts`, verifies each account's approval status, burns the
     * corresponding amount of pxETH, and calculates the total burned amount. Reverts if any account is not approved.
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      Variables storage structure.
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts Contracts storage structure.
     * @param burnerAccounts             mapping                              Burner accounts mapping.
     * @param amount                     uint256                              The total amount of pxEth to be burned from all accounts.
     * @param $burnerAccounts            DataTypes.BurnerAccount[]            Burner accounts for maintaining pxEth peg by burning `amount` pxEth.
     */
    function batchBurnPxEth(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts,
        mapping(address => bool) storage burnerAccounts,
        uint256 amount,
        DataTypes.BurnerAccount[] memory $burnerAccounts
    ) public {
        uint256 _len = $burnerAccounts.length;

        ERC20 _ipxEthERC20 = ERC20(
            address(pirexEthValidatorContracts.institutionalPxEth)
        );

        for (uint256 _i; _i < _len; ) {
            if (!burnerAccounts[$burnerAccounts[_i].account])
                revert Errors.AccountNotApproved();

            uint256 _apxEthShares = pirexEthValidatorContracts
                .autoPxEth
                .previewWithdraw($burnerAccounts[_i].amount);

            _ipxEthERC20.safeTransferFrom(
                $burnerAccounts[_i].account,
                address(this),
                _apxEthShares
            );
            pirexEthValidatorContracts.institutionalPxEth.unwrap(
                address(this),
                _apxEthShares
            );
            unchecked {
                ++_i;
            }
        }

        pirexEthValidatorContracts.autoPxEth.withdraw(
            amount,
            address(this),
            address(this)
        );

        burnPxEth(pirexEthValidatorVars, pirexEthValidatorContracts, amount);
    }

    /**
     * @dev Updates the maximum buffer size based on the total supply of PxEth and the max buffer size percentage.
     *      If the current buffer exceeds the new max buffer size, the excess is added to pending deposits.
     * @param pirexEthValidatorVars      DataTypes.PirexEthValidatorVars      Storage structure containing validator variables.
     * @param pirexEthValidatorContracts DataTypes.PirexEthValidatorContracts Storage structure containing contract instances.
     */
    function _updateMaxBufferSize(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        DataTypes.PirexEthValidatorContracts storage pirexEthValidatorContracts
    ) internal {
        pirexEthValidatorVars.maxBufferSize =
            (pirexEthValidatorContracts.pxEth.totalSupply() *
                pirexEthValidatorVars.maxBufferSizePct) /
            Constants.DENOMINATOR;
        emit UpdateMaxBufferSize(pirexEthValidatorVars.maxBufferSize);
        if (
            pirexEthValidatorVars.buffer > pirexEthValidatorVars.maxBufferSize
        ) {
            uint256 _excessBuffer = pirexEthValidatorVars.buffer -
                pirexEthValidatorVars.maxBufferSize;
            pirexEthValidatorVars.buffer = pirexEthValidatorVars.maxBufferSize;
            pirexEthValidatorVars.pendingDeposit += _excessBuffer;
        }
    }
}
