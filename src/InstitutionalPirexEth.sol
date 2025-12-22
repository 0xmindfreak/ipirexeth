// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {ERC20} from "solmate/tokens/ERC20.sol";
import {SafeTransferLib} from "solmate/utils/SafeTransferLib.sol";
import {Errors} from "./libraries/Errors.sol";
import {DataTypes} from "./libraries/DataTypes.sol";
import {Constants} from "./libraries/Constants.sol";
import {IPirexFees} from "./interfaces/IPirexFees.sol";
import {InstitutionalPirexEthValidators} from "./InstitutionalPirexEthValidators.sol";
import {InstitutionalPirexEthDepositLogic} from "./libraries/InstitutionalPirexEthDepositLogic.sol";
import {InstitutionalPirexEthConfigurationLogic} from "./libraries/InstitutionalPirexEthConfigurationLogic.sol";
import {InstitutionalPirexEthWithdrawLogic} from "./libraries/InstitutionalPirexEthWithdrawLogic.sol";

/**
 * @title  Main contract for handling interactions with pxETH
 * @notice This contract manages various interactions with pxETH, such as deposits, redemptions, and fee adjustments.
 * @dev    This contract inherits from InstitutionalPirexEthValidators and utilizes SafeTransferLib for ERC20 token transfers.
 * @author redactedcartel.finance
 * @custom:oz-upgrades-unsafe-allow external-library-linking
 */
contract InstitutionalPirexEth is InstitutionalPirexEthValidators {
    /**
     * @notice Smart contract uses the SafeTransferLib library for secure ERC20 token transfers.
     * @dev    The SafeTransferLib library provides enhanced safety checks and error handling for ERC20 token transfers,
     *         reducing the risk of common vulnerabilities such as reentrancy attacks. By using this library,
     *         the smart contract ensures safer and more reliable interactions with ERC20 tokens.
     */
    using SafeTransferLib for ERC20;

    /**
     * @notice Immutable reference to the Pirex fee repository and distribution contract.
     * @dev    The `pirexFees` variable holds the address of the Pirex fee repository and distribution contract (IPirexFees).
     *         This contract is responsible for managing and distributing fees collected within the Pirex ecosystem.
     *         As an immutable variable, its value is set at deployment and cannot be changed thereafter.
     */
    IPirexFees public immutable pirexFees;

    // Modifiers
    /**
     * @dev Use this modifier to check if the contract is not currently paused before allowing function execution.
     */
    modifier whenNotPaused() {
        if (pirexEthValidatorVars.paused == Constants._PAUSED)
            revert Errors.Paused();
        _;
    }

    /**
     * @notice Contract constructor to initialize PirexEthValidator with necessary parameters and configurations.
     * @dev    This constructor sets up the PirexEthValidator contract, configuring key parameters and initializing state variables.
     * @param  _beaconChainDepositContract address  The address of the beacon chain deposit contract
     * @param  _depositSize                uint256  Amount of eth to stake
     * @param  _preDepositAmount           uint256  Amount of ETH for pre-deposit
     * @param  _pirexFees                  address  PirexFees contract address
     */
    constructor(
        address _beaconChainDepositContract,
        uint256 _depositSize,
        uint256 _preDepositAmount,
        address _pirexFees
    )
        InstitutionalPirexEthValidators(
            _beaconChainDepositContract,
            _depositSize,
            _preDepositAmount
        )
    {
        if (_pirexFees == address(0)) revert Errors.ZeroAddress();
        pirexFees = IPirexFees(_pirexFees);
        _disableInitializers();
    }

    /**
     * @notice Initializes the contract with the provided parameters.
     * @dev This function must be called only once during contract deployment.
     * @param _pxEth               address The address of the pxEth contract.
     * @param _initialDefaultAdmin address The initial default admin address.
     * @param _iupxEth             address The address of the IuPxEth contract.
     * @param _initialDelay        uint48  The initial delay value.
     */
    function initialize(
        address _pxEth,
        address _initialDefaultAdmin,
        address _iupxEth,
        uint48 _initialDelay
    ) public override initializer {
        super.initialize(_pxEth, _initialDefaultAdmin, _iupxEth, _initialDelay);
        maxFees[DataTypes.Fees.Redemption] = 200_000;
        maxFees[DataTypes.Fees.InstantRedemption] = 200_000;
        pirexEthValidatorVars.paused = Constants._NOT_PAUSED;
    }

    /*//////////////////////////////////////////////////////////////
                            MUTATIVE FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Set fee
     * @dev    This function allows an entity with the GOVERNANCE_ROLE to set the fee amount for a specific fee type.
     * @param  f    DataTypes.Fees  Fee
     * @param  fee  uint32          Fee amount
     */
    function setFee(
        DataTypes.Fees f,
        uint32 fee
    ) external onlyRole(Constants.GOVERNANCE_ROLE) {
        InstitutionalPirexEthConfigurationLogic.executeSetFee(
            maxFees,
            fees,
            f,
            fee
        );
    }

    /**
     * @notice Set Max fee
     * @dev    This function allows an entity with the GOVERNANCE_ROLE to set the maximum fee for a specific fee type.
     * @param  f       DataTypes.Fees  Fee
     * @param  maxFee  uint32          Max fee amount
     */
    function setMaxFee(
        DataTypes.Fees f,
        uint32 maxFee
    ) external onlyRole(Constants.GOVERNANCE_ROLE) {
        InstitutionalPirexEthConfigurationLogic.executeSetMaxFee(
            maxFees,
            fees,
            f,
            maxFee
        );
    }

    /**
     * @notice Toggle the contract's pause state
     * @dev    This function allows an entity with the GOVERNANCE_ROLE to toggle the contract's pause state.
     */
    function togglePauseState() external onlyRole(Constants.GOVERNANCE_ROLE) {
        InstitutionalPirexEthConfigurationLogic.executeTogglePauseState(
            pirexEthValidatorVars
        );
    }

    /**
     * @notice Emergency withdrawal for all ERC20 tokens and ETH (except ipxETH)
     * @dev    This function should only be called under major emergency
     * @param  receiver        address                   Receiver address
     * @param  token           address                   Token address
     * @param  amount          uint256                   Token amount
     * @param  _burnerAccounts DataTypes.BurnerAccount[] Burner accounts for maintaining pxEth peg when `token` is Eth
     */
    function emergencyWithdraw(
        address receiver,
        address token,
        uint256 amount,
        DataTypes.BurnerAccount[] calldata _burnerAccounts
    ) external onlyRole(Constants.GOVERNANCE_ROLE) onlyWhenDepositEtherPaused {
        InstitutionalPirexEthWithdrawLogic.executeEmergencyWithdraw(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            amount,
            token,
            receiver,
            burnerAccounts,
            _burnerAccounts
        );
    }

    /**
     * @notice Handle ipxETH minting in return for ETH deposits
     *         The investor deposits might stay in pending deposit buffer if initialized validator queue is empty or
     *         when `etherDepositPaused == PAUSED` or when deposit amount is more than `maxProcessedValidatorCount` number
     *         of validator can be allocated. In the later situation the pendingDeposit will be staked when `depositPrivileged(...)`
     *         is called.
     *         This protocol mirrors staking on Ethereum PoS : once the deposit is made, it would go through
     *         entire validator life cycle. This protocol works on pooling mechanism hence staking and voluntary exit
     *         of a validator will require the `pendingDeposit` and `pendingWithdrawal` in multiples of `DEPOSIT_SIZE`
     *         When amount is released after validator is slashed, a new validator might not be able to spinup until
     *         initialized validator queue is filled with required number of validators.
     * @dev    This function handles the minting of ipxETH in return for ETH deposits.
     * @param  _receiver           address  Receiver of the minted ipxEth
     * @param  _allowBeaconDeposit bool     Allow deposit to beacon chain deposit contract
     * @return amount              uint256  ipxETH minted for the receiver
     */
    function deposit(
        address _receiver,
        bool _allowBeaconDeposit
    )
        external
        payable
        whenNotPaused
        nonReentrant
        onlyRole(Constants.INVESTOR_ROLE)
        returns (uint256 amount)
    {
        amount = InstitutionalPirexEthDepositLogic.executeDeposit(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            _initializedValidators,
            _stakingValidators,
            status,
            DEPOSIT_SIZE,
            beaconChainDepositContract,
            preDepositAmount,
            msg.value,
            _receiver,
            _allowBeaconDeposit
        );
    }

    /**
     * @notice Initiate redemption by unwrapping ipxETH in return for iupxETH
     * @dev    This function is used to initiate redemption by burning unwrapping ipxEth and receiving iupxETH.
     * @param  _assets                      uint256  amount of ipxETH
     * @param  _receiver                    address  Receiver for iupxETH.
     * @param  _shouldTriggerValidatorExit  bool     Whether the initiation should trigger voluntary exit.
     * @return postFeeAmount                uint256  pxETH burnt for the receiver.
     * @return feeAmount                    uint256  pxETH distributed as fees.
     */
    function initiateRedemption(
        uint256 _assets,
        address _receiver,
        bool _shouldTriggerValidatorExit
    )
        external
        override
        whenNotPaused
        nonReentrant
        returns (uint256 postFeeAmount, uint256 feeAmount)
    {
        (postFeeAmount, feeAmount) = InstitutionalPirexEthWithdrawLogic
            .executeInitiateRedemption(
                fees,
                pirexEthValidatorVars,
                pirexEthValidatorContracts,
                _stakingValidators,
                batchIdToValidator,
                status,
                DataTypes.InitiateRedemptionParams({
                    shouldTriggerValidatorExit: _shouldTriggerValidatorExit,
                    pirexFees: pirexFees,
                    receiver: _receiver,
                    depositSize: DEPOSIT_SIZE,
                    assets: _assets
                })
            );
    }

    /**
     * @notice Bulk redeem back ETH using a set of iupxEth identifiers
     *         If the validator is slashed while exiting, iupxEth redemption would take
     *         longer than usual.
     * @dev    This function allows the bulk redemption of ETH using iupxEth tokens.
     * @param  _tokenIds  uint256[]  Redeem batch identifiers
     * @param  _amounts   uint256[]  Amounts of ETH to redeem for each identifier
     * @param  _receiver  address    Address of the ETH receiver
     */
    function bulkRedeemWithIUpxEth(
        uint256[] calldata _tokenIds,
        uint256[] calldata _amounts,
        address _receiver
    ) external whenNotPaused nonReentrant {
        InstitutionalPirexEthWithdrawLogic.executeBulkRedeemWithIUpxEth(
            status,
            batchIdToValidator,
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            _tokenIds,
            _amounts,
            _receiver
        );
    }

    /**
     * @notice Redeem back ETH using a single iupxEth identifier
     *         If the validator is slashed while exiting, iupxEth redemption would take
     *         longer than usual.
     * @dev    This function allows the redemption of ETH using iupxEth tokens.
     * @param  _tokenId  uint256  Redeem batch identifier
     * @param  _assets   uint256  Amount of ETH to redeem
     * @param  _receiver  address  Address of the ETH receiver
     */
    function redeemWithIUpxEth(
        uint256 _tokenId,
        uint256 _assets,
        address _receiver
    ) external whenNotPaused nonReentrant {
        InstitutionalPirexEthWithdrawLogic.executeRedeemWithIUpxEth(
            status,
            batchIdToValidator,
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            _tokenId,
            _assets,
            _receiver
        );
    }

    /**
     * @notice Instant redeem back ETH using ipxETH
     * @dev    This function unwraps ipxETH, calculates fees, and transfers ETH to the receiver.
     * @param  _assets        uint256   Amount of ipxETH to redeem.
     * @param  _receiver      address   Address of the ETH receiver.
     * @return postFeeAmount  uint256   Post-fee amount for the receiver.
     * @return feeAmount      uinit256  Fee amount sent to the PirexFees.
     */
    function instantRedeemWithIPxEth(
        uint256 _assets,
        address _receiver
    )
        external
        whenNotPaused
        nonReentrant
        returns (uint256 postFeeAmount, uint256 feeAmount)
    {
        (postFeeAmount, feeAmount) = InstitutionalPirexEthWithdrawLogic
            .instantRedeemWithIPxEth(
                fees,
                pirexEthValidatorContracts,
                pirexEthValidatorVars,
                _assets,
                _receiver,
                pirexFees
            );
    }
}
