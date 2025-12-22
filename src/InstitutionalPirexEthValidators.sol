// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {ERC20} from "solmate/tokens/ERC20.sol";
import {SafeTransferLib} from "solmate/utils/SafeTransferLib.sol";
import {ReentrancyGuardUpgradeable} from "openzeppelin-contracts-upgradeable/contracts/utils/ReentrancyGuardUpgradeable.sol";
import {AccessControlDefaultAdminRulesUpgradeable} from "openzeppelin-contracts-upgradeable/contracts/access/extensions/AccessControlDefaultAdminRulesUpgradeable.sol";
import {UpxEth} from "./tokens/UpxEth.sol";
import {Errors} from "./libraries/Errors.sol";
import {DataTypes} from "./libraries/DataTypes.sol";
import {InstitutionalPirexEthWithdrawLogic} from "./libraries/InstitutionalPirexEthWithdrawLogic.sol";
import {InstitutionalPirexEthConfigurationLogic} from "./libraries/InstitutionalPirexEthConfigurationLogic.sol";
import {InstitutionalPirexEthDepositLogic} from "./libraries/InstitutionalPirexEthDepositLogic.sol";
import {InstitutionalPirexEthValidatorManagementLogic} from "./libraries/InstitutionalPirexEthValidatorManagementLogic.sol";
import {Constants} from "./libraries/Constants.sol";
import {ValidatorQueue} from "./libraries/ValidatorQueue.sol";
import {PxEth} from "./PxEth.sol";
import {InstitutionPirexEthStorage} from "./InstitutionPirexEthStorage.sol";
import {Initializable} from "openzeppelin-contracts-upgradeable/contracts/proxy/utils/Initializable.sol";

/**
 * @title  PirexEthValidators
 * @notice Manages validators and deposits for the Eth2.0 deposit contract
 * @dev    This contract includes functionality for handling validator-related operations and deposits.
 * @author redactedcartel.finance
 */

abstract contract InstitutionalPirexEthValidators is
    Initializable,
    ReentrancyGuardUpgradeable,
    AccessControlDefaultAdminRulesUpgradeable,
    InstitutionPirexEthStorage
{
    /**
     * @dev This library extends the functionality of the DataTypes.ValidatorDeque data structure to facilitate validator management.
     */
    using ValidatorQueue for DataTypes.ValidatorDeque;

    /**
     * @dev This library provides enhanced safety features for ERC20 token transfers, reducing the risk of common vulnerabilities.
     */
    using SafeTransferLib for ERC20;

    /**
     * @notice The address of the external beacon chain deposit contract.
     * @dev    This variable holds the immutable address of the external beacon chain deposit contract.
     *         It is used to interact with the contract for depositing validators to the Ethereum 2.0 beacon chain.
     */
    address public immutable beaconChainDepositContract;

    /**
     * @notice The amount of Ether that a validator must deposit before being added to the initialized validator queue.
     * @dev    This variable represents the immutable pre-deposit amount required for a validator to be added to the initialized validator queue.
     *         Validators need to deposit this amount of Ether to be put in initialized validator queue.
     */
    uint256 public immutable preDepositAmount;

    /**
     * @notice The default deposit size for validators, set once during contract initialization.
     * @dev    This variable represents the immutable default deposit size for validators.
     *         It is set during the contract initialization and represents the amount of Ether a validator needs to deposit
     *         to participate in the Ethereum 2.0 staking process.
     */
    uint256 public immutable DEPOSIT_SIZE;

    // Events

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

    // Modifiers
    /**
     * @dev Reverts if the sender is not the specified reward recipient. Used to control access to functions that
     *      are intended for the designated recipient of rewards.
     */
    modifier onlyRewardRecipient() {
        if (msg.sender != pirexEthValidatorContracts.rewardRecipient)
            revert Errors.NotRewardRecipient();
        _;
    }

    /**
     * @dev Reverts if depositing Ether is not paused. Used to control access to functions that should only be
     *      callable when depositing Ether is in a paused state.
     */
    modifier onlyWhenDepositEtherPaused() {
        if (pirexEthValidatorVars.depositEtherPaused == Constants._NOT_PAUSED)
            revert Errors.DepositingEtherNotPaused();
        _;
    }

    /*//////////////////////////////////////////////////////////////
                        CONSTRUCTOR/INITIALIZATION LOGIC
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Initializes the PirexEthValidators contract.
     * @dev    Initializes the contract with the provided parameters and sets up the initial state.
     * @param  _beaconChainDepositContract address  The address of the deposit precompile
     * @param  _depositSize                uint256  Amount of ETH to stake
     * @param  _preDepositAmount           uint256  Amount of ETH for pre-deposit
     */
    constructor(
        address _beaconChainDepositContract,
        uint256 _depositSize,
        uint256 _preDepositAmount
    ) {
        if (_beaconChainDepositContract == address(0))
            revert Errors.ZeroAddress();
        if (_depositSize < 1 ether || _depositSize % 1 gwei != 0)
            revert Errors.ZeroMultiplier();
        if (
            (_preDepositAmount != 0 &&
                (_preDepositAmount > _depositSize ||
                    _preDepositAmount < 1 ether)) ||
            _preDepositAmount % 1 gwei != 0
        ) revert Errors.ZeroMultiplier();
        pirexEthValidatorVars.maxProcessedValidatorCount = 20;
        DEPOSIT_SIZE = _depositSize;
        beaconChainDepositContract = _beaconChainDepositContract;
        preDepositAmount = _preDepositAmount;
        pirexEthValidatorVars.depositEtherPaused = Constants._NOT_PAUSED;
    }

    function initialize(
        address _pxEth,
        address _initialDefaultAdmin,
        address _iupxEth,
        uint48 _initialDelay
    ) public virtual initializer {
        if (_pxEth == address(0)) revert Errors.ZeroAddress();
        if (_iupxEth == address(0)) revert Errors.ZeroAddress();
        __AccessControlDefaultAdminRules_init(
            _initialDelay,
            _initialDefaultAdmin
        );
        __ReentrancyGuard_init();
        pirexEthValidatorVars.maxProcessedValidatorCount = 20;
        pirexEthValidatorContracts.pxEth = PxEth(_pxEth);
        pirexEthValidatorContracts.iupxEth = UpxEth(_iupxEth);
        pirexEthValidatorVars.depositEtherPaused = Constants._NOT_PAUSED;
    }

    /*//////////////////////////////////////////////////////////////
                                VIEW
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Get the current state variables of PirexEthValidators related to validator variables.
     * @dev This function provides an external view to retrieve the current state variables of PirexEthValidators,
     *      specifically focusing on validator variables.
     * @return The current state variables in the form of a DataTypes.PirexEthValidatorVars struct.
     */
    function getPirexEthValidatorVars()
        external
        view
        returns (DataTypes.PirexEthValidatorVars memory)
    {
        return pirexEthValidatorVars;
    }

    /**
     * @notice Get the current state variables of PirexEthValidators related to contract addresses.
     * @dev This function provides an external view to retrieve the current state variables of PirexEthValidators,
     *      specifically focusing on contract addresses.
     * @return The current state variables in the form of a DataTypes.PirexEthValidatorContracts struct.
     */
    function getPirexEthValidatorContracts()
        external
        view
        returns (DataTypes.PirexEthValidatorContracts memory)
    {
        return pirexEthValidatorContracts;
    }

    /**
     * @notice Get the number of initialized validators
     * @dev    Returns the count of validators that are ready to be staked.
     * @return uint256 count of validators ready to be staked
     */
    function getInitializedValidatorCount() external view returns (uint256) {
        return _initializedValidators.count();
    }

    /**
     * @notice Get the number of staked validators
     * @dev    Returns the count of validators with staking status.
     * @return uint256 count of validators with staking status
     */
    function getStakingValidatorCount() public view returns (uint256) {
        return _stakingValidators.count();
    }

    /**
     * @notice Get the initialized validator info at the specified index
     * @dev    Returns the details of the initialized validator at the given index.
     * @param  _i  uint256  Index
     * @return     bytes    Public key
     * @return     bytes    Withdrawal credentials
     * @return     bytes    Signature
     * @return     bytes32  Deposit data root hash
     * @return     address  pxETH receiver
     */
    function getInitializedValidatorAt(
        uint256 _i
    )
        external
        view
        returns (bytes memory, bytes memory, bytes memory, bytes32, address)
    {
        return
            _initializedValidators.get(
                pirexEthValidatorVars.withdrawalCredentials,
                _i
            );
    }

    /**
     * @notice Get the staking validator info at the specified index
     * @dev    Returns the details of the staking validator at the given index.
     * @param  _i  uint256  Index
     * @return     bytes    Public key
     * @return     bytes    Withdrawal credentials
     * @return     bytes    Signature
     * @return     bytes32  Deposit data root hash
     * @return     address  pxETH receiver
     */
    function getStakingValidatorAt(
        uint256 _i
    )
        external
        view
        returns (bytes memory, bytes memory, bytes memory, bytes32, address)
    {
        return
            _stakingValidators.get(
                pirexEthValidatorVars.withdrawalCredentials,
                _i
            );
    }

    /*//////////////////////////////////////////////////////////////
                        RESTRICTED FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Set a contract address
     * @dev    Allows the governance role to set the address for a contract in the system.
     * @param  _contract        DataTypes.Contract  Contract
     * @param  contractAddress  address             Contract address
     */
    function setContract(
        DataTypes.Contract _contract,
        address contractAddress
    ) external onlyRole(Constants.GOVERNANCE_ROLE) {
        InstitutionalPirexEthConfigurationLogic.executeSetContract(
            pirexEthValidatorContracts,
            pirexEthValidatorVars,
            _contract,
            contractAddress
        );
    }

    /**
     * @notice Set the percentage that will be applied to total supply of pxEth to determine maxBufferSize
     * @dev    Allows the governance role to set the percentage of the total supply of pxEth that will be used as maxBufferSize.
     * @param  _pct  uint256  Max buffer size percentage
     */
    function setMaxBufferSizePct(
        uint256 _pct
    ) external onlyRole(Constants.GOVERNANCE_ROLE) {
        InstitutionalPirexEthConfigurationLogic.executeSetMaxBufferSizePct(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            _pct
        );
    }

    /**
     * @notice Set the maximum count of validators to be processed in a single _deposit call
     * @dev    Only the role with the GOVERNANCE_ROLE can execute this function.
     * @param _count  uint256  Maximum count of validators to be processed
     */
    function setMaxProcessedValidatorCount(
        uint256 _count
    ) external onlyRole(Constants.GOVERNANCE_ROLE) {
        InstitutionalPirexEthConfigurationLogic
            .executeSetMaxProcessedValidatorCount(
                pirexEthValidatorVars,
                _count
            );
    }

    /**
     * @notice Toggle the ability to deposit ETH to validators
     * @dev    Only the role with the GOVERNANCE_ROLE can execute this function.
     */
    function togglePauseDepositEther()
        external
        onlyRole(Constants.GOVERNANCE_ROLE)
    {
        InstitutionalPirexEthConfigurationLogic.executeTogglePauseDepositEther(
            pirexEthValidatorVars
        );
    }

    /**
     * @notice Approve or revoke addresses as burner accounts
     * @dev    Only the role with the GOVERNANCE_ROLE can execute this function.
     * @param _accounts  address[]  An array of addresses to be approved or revoked as burner accounts.
     * @param _state     bool       A boolean indicating whether to approve (true) or revoke (false) the burner account state.
     */
    function toggleBurnerAccounts(
        address[] calldata _accounts,
        bool _state
    ) external onlyRole(Constants.GOVERNANCE_ROLE) {
        InstitutionalPirexEthConfigurationLogic.executeToggleBurnerAccounts(
            burnerAccounts,
            _accounts,
            _state
        );
    }

    /*//////////////////////////////////////////////////////////////
                            MUTATIVE FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Update validator to Dissolve once Oracle confirms ETH release
     * @dev    Only the reward recipient can initiate the dissolution process.
     * @param  _pubKey  bytes  The public key of the validator to be dissolved.
     */
    function dissolveValidator(
        bytes calldata _pubKey
    ) external payable override onlyRewardRecipient {
        InstitutionalPirexEthWithdrawLogic.executeDissolveValidator(
            status,
            pirexEthValidatorVars,
            _pubKey,
            msg.value,
            DEPOSIT_SIZE
        );
    }

    /**
     * @notice Update validator state to be slashed
     * @dev    Only the reward recipient can initiate the slashing process.
     * @param  _pubKey             bytes                      The public key of the validator to be slashed.
     * @param  _removeIndex        uint256                    Index of the validator to be slashed.
     * @param  _amount             uint256                    ETH amount released from the Beacon chain.
     * @param  _unordered          bool                       Whether to remove from the staking validator queue in order or not.
     * @param  _useBuffer          bool                       Whether to use the buffer to compensate for the loss.
     * @param  _burnerAccounts     DataTypes.BurnerAccount[]  Burner accounts for maintaining pxEth peg when `_useBuffer` is used.
     */
    function slashValidator(
        bytes calldata _pubKey,
        uint256 _removeIndex,
        uint256 _amount,
        bool _unordered,
        bool _useBuffer,
        DataTypes.BurnerAccount[] calldata _burnerAccounts
    ) external payable override onlyRewardRecipient {
        uint256 _ethAmount = msg.value;
        DataTypes.ValidatorStatus _status = status[_pubKey];

        if (
            _status != DataTypes.ValidatorStatus.Staking &&
            _status != DataTypes.ValidatorStatus.Withdrawable
        ) revert Errors.StatusNotWithdrawableOrStaking();

        if (_useBuffer) {
            InstitutionalPirexEthConfigurationLogic.updateBuffer(
                pirexEthValidatorVars,
                pirexEthValidatorContracts,
                burnerAccounts,
                DEPOSIT_SIZE - _ethAmount,
                _burnerAccounts
            );
        } else if (_ethAmount != DEPOSIT_SIZE) {
            revert Errors.InvalidAmount();
        }

        // It is possible that validator can be slashed while exiting
        if (_status == DataTypes.ValidatorStatus.Staking) {
            bytes memory _removedPubKey;

            if (!_unordered) {
                _removedPubKey = _stakingValidators.removeOrdered(_removeIndex);
            } else {
                _removedPubKey = _stakingValidators.removeUnordered(
                    _removeIndex
                );
            }

            assert(keccak256(_pubKey) == keccak256(_removedPubKey));

            InstitutionalPirexEthDepositLogic.addPendingDeposit(
                pirexEthValidatorVars,
                pirexEthValidatorContracts,
                _initializedValidators,
                _stakingValidators,
                status,
                DEPOSIT_SIZE,
                beaconChainDepositContract,
                preDepositAmount,
                DEPOSIT_SIZE,
                true
            );
        } else {
            pirexEthValidatorVars.outstandingRedemptions += DEPOSIT_SIZE;
        }
        status[_pubKey] = DataTypes.ValidatorStatus.Slashed;

        emit SlashValidator(
            _pubKey,
            _useBuffer,
            _amount,
            DEPOSIT_SIZE - _amount
        );
    }

    /**
     * @notice Add multiple synced validators in the queue to be ready for staking.
     * @dev    Only callable when depositing Ether is paused and by a user with the GOVERNANCE_ROLE.
     * @param  _validators  DataTypes.Validator[]  An array of validator details (public key, withdrawal credentials, etc.).
     */
    function addInitializedValidators(
        DataTypes.Validator[] memory _validators
    ) external onlyWhenDepositEtherPaused onlyRole(Constants.GOVERNANCE_ROLE) {
        InstitutionalPirexEthValidatorManagementLogic
            .executeAddInitializedValidators(
                pirexEthValidatorVars,
                status,
                _initializedValidators,
                _validators
            );
    }

    /**
     * @notice Swap initialized validators specified by the indexes.
     * @dev    Only callable when depositing Ether is paused and by a user with the GOVERNANCE_ROLE.
     * @param  _fromIndex  uint256  The index of the validator to be swapped from.
     * @param  _toIndex    uint256  The index of the validator to be swapped to.
     */
    function swapInitializedValidator(
        uint256 _fromIndex,
        uint256 _toIndex
    ) external onlyWhenDepositEtherPaused onlyRole(Constants.GOVERNANCE_ROLE) {
        _initializedValidators.swap(_fromIndex, _toIndex);
    }

    /**
     * @notice Pop initialized validators from the queue.
     * @dev    Only callable when depositing Ether is paused and by a user with the GOVERNANCE_ROLE.
     * @param  _times  uint256  The count of pop operations to be performed.
     */
    function popInitializedValidator(
        uint256 _times
    ) external onlyWhenDepositEtherPaused onlyRole(Constants.GOVERNANCE_ROLE) {
        _initializedValidators.pop(_times);
    }

    /**
     * @notice Remove an initialized validator from the queue.
     * @dev    Only callable when depositing Ether is paused and by a user with the GOVERNANCE_ROLE.
     * @param  _pubKey       bytes    The public key of the validator to be removed.
     * @param  _removeIndex  uint256  The index of the validator to be removed.
     * @param  _unordered    bool     A flag indicating whether removal should be unordered (true) or ordered (false).
     */
    function removeInitializedValidator(
        bytes calldata _pubKey,
        uint256 _removeIndex,
        bool _unordered
    ) external onlyWhenDepositEtherPaused onlyRole(Constants.GOVERNANCE_ROLE) {
        InstitutionalPirexEthValidatorManagementLogic
            .executeRemoveInitializedValidator(
                _initializedValidators,
                _pubKey,
                _removeIndex,
                _unordered
            );
    }

    /**
     * @notice Clear all initialized validators from the queue.
     * @dev    Only callable when depositing Ether is paused and by a user with the GOVERNANCE_ROLE.
     */
    function clearInitializedValidator()
        external
        onlyWhenDepositEtherPaused
        onlyRole(Constants.GOVERNANCE_ROLE)
    {
        _initializedValidators.clear();
    }

    /**
     * @notice Trigger a privileged deposit to the ETH 2.0 deposit contract.
     * @dev    Only callable by a user with the KEEPER_ROLE and ensures that depositing Ether is not paused.
     *         This function initiates the deposit process to the ETH 2.0 deposit contract.
     */
    function depositPrivileged()
        external
        nonReentrant
        onlyRole(Constants.KEEPER_ROLE)
    {
        InstitutionalPirexEthDepositLogic.executeDepositPrivileged(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            _initializedValidators,
            _stakingValidators,
            status,
            DEPOSIT_SIZE,
            beaconChainDepositContract,
            preDepositAmount
        );
    }

    /**
     * @notice Top up ETH to a staking validator if the current balance drops below the effective balance.
     * @dev    Only callable by a user with the KEEPER_ROLE.
     * @param  _pubKey           bytes                      Validator public key.
     * @param  _signature        bytes                      A BLS12-381 signature.
     * @param  _depositDataRoot  bytes32                    The SHA-256 hash of the SSZ-encoded DepositData object.
     * @param  _topUpAmount      uint256                    Top-up amount in ETH.
     * @param  _useBuffer        bool                       Whether to use a buffer to compensate for the loss.
     * @param  _burnerAccounts   DataTypes.BurnerAccount[]  Burner accounts for maintaining pxEth peg when `_useBuffer` is true
     */
    function topUpStake(
        bytes calldata _pubKey,
        bytes calldata _signature,
        bytes32 _depositDataRoot,
        uint256 _topUpAmount,
        bool _useBuffer,
        DataTypes.BurnerAccount[] calldata _burnerAccounts
    ) external payable nonReentrant onlyRole(Constants.KEEPER_ROLE) {
        InstitutionalPirexEthDepositLogic.executeTopUpStake(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            status,
            burnerAccounts,
            _pubKey,
            _signature,
            _depositDataRoot,
            _topUpAmount,
            _useBuffer,
            _burnerAccounts,
            beaconChainDepositContract
        );
    }

    /**
     * @notice Harvest and mint staking rewards when available.
     * @dev    Only callable by the reward recipient.
     * @param  _endBlock           uint256  Block until which ETH rewards are computed.
     */
    function harvest(
        uint256 _endBlock
    ) external payable override onlyRewardRecipient {
        InstitutionalPirexEthDepositLogic.executeHarvest(
            pirexEthValidatorVars,
            pirexEthValidatorContracts,
            _initializedValidators,
            _stakingValidators,
            status,
            DEPOSIT_SIZE,
            beaconChainDepositContract,
            preDepositAmount,
            _endBlock,
            msg.value
        );
    }
}
