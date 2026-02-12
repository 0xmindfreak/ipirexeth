// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {AccessControlDefaultAdminRulesUpgradeable} from "openzeppelin-contracts-upgradeable/contracts/access/extensions/AccessControlDefaultAdminRulesUpgradeable.sol";
import {ERC4626} from "solmate/mixins/ERC4626.sol";
import {DataTypes} from "./libraries/DataTypes.sol";
import {IPirexEth} from "./interfaces/IPirexEth.sol";
import {Errors} from "./libraries/Errors.sol";
import {Initializable} from "openzeppelin-contracts-upgradeable/contracts/proxy/utils/Initializable.sol";
import {RewardRecipientGatewayStorage} from "./RewardRecipientGatewayStorage.sol";

/**
 * @title  RewardRecipientGateway
 * @notice Properly accept and forward rewards to both instances of PirexEth (standard and institutional).
 * @dev    Inherits from AccessControlDefaultAdminRulesUpgradeable to control access to critical functions.
 * @dev    Also acts as the updated version of the RewardRecipient, with the ability stated above for forwarding.
 * @author redactedcartel.finance
 */
contract RewardRecipientGateway is
    Initializable,
    AccessControlDefaultAdminRulesUpgradeable,
    RewardRecipientGatewayStorage
{
    /**
     * @notice The role assigned to external keepers responsible for specific protocol functions.
     * @dev    This constant represents the keccak256 hash of the string "KEEPER_ROLE".
     */
    bytes32 private constant KEEPER_ROLE = keccak256("KEEPER_ROLE");

    /**
     * @notice Role identifier for the oracle role.
     * @dev    This constant represents the keccak256 hash of the string "ORACLE_ROLE".
     */
    bytes32 private constant ORACLE_ROLE = keccak256("ORACLE_ROLE");

    // Pirex contracts
    /**
     * @notice The IPirexEth interface for interacting with the PirexEth contract.
     * @dev    This interface defines the methods available for communication with the PirexEth contract.
     * @custom:oz-upgrades-unsafe-allow state-variable-immutable
     */
    IPirexEth public immutable pirexEth;

    /**
     * @notice The IPirexEth interface for interacting with the InstitutionalPirexEth contract.
     * @dev    This interface defines the methods available for communication with the InstitutionalPirexEth contract.
     * @custom:oz-upgrades-unsafe-allow state-variable-immutable
     */
    IPirexEth public immutable institutionalPirexEth;

    /**
     * @notice The AutoPxEth contract used to query balance information
     * @custom:oz-upgrades-unsafe-allow state-variable-immutable
     */
    ERC4626 public immutable autoPxEth;

    /**
     * @notice The AutoPxEth contract (for institutional system) used to query balance information
     * @custom:oz-upgrades-unsafe-allow state-variable-immutable
     */
    ERC4626 public immutable institutionalAutoPxEth;

    /**
     * @notice The legacy RewardRecipient contract address
     * @custom:oz-upgrades-unsafe-allow state-variable-immutable
     */
    address public immutable legacyRewardRecipient;

    // Events
    /**
     * @notice Emitted when a contract address is set.
     * @dev    Signals changes to contract addresses, indicating updates to PirexEth or OracleAdapter.
     * @param  c                DataTypes.Contract  Enum indicating the contract type.
     * @param  contractAddress  address             The new address of the contract.
     */
    event SetContract(DataTypes.Contract indexed c, address contractAddress);

    /**
     * @notice Constructor to set the admin and initial delay for access control transfer.
     * @dev    Initializes the contract with the specified admin address and initial delay for access control transfer.
     * @param  _pirexEth                address  PirexEth address.
     * @param  _institutionalPirexEth   address  InstitutionalPirexEth address.
     * @param  _autoPxEth               address  AutoPxEth address.
     * @param  _institutionalAutoPxEth  address  AutoPxEth address (for institutional system).
     * @param  _legacyRewardRecipient   address  Legacy RewardRecipient address.
     * @custom:oz-upgrades-unsafe-allow constructor
     */
    constructor(
        address _pirexEth,
        address _institutionalPirexEth,
        address _autoPxEth,
        address _institutionalAutoPxEth,
        address _legacyRewardRecipient
    ) {
        if (_pirexEth == address(0)) revert Errors.ZeroAddress();
        if (_institutionalPirexEth == address(0)) revert Errors.ZeroAddress();
        if (_autoPxEth == address(0)) revert Errors.ZeroAddress();
        if (_institutionalAutoPxEth == address(0)) revert Errors.ZeroAddress();
        if (_legacyRewardRecipient == address(0)) revert Errors.ZeroAddress();

        pirexEth = IPirexEth(_pirexEth);
        institutionalPirexEth = IPirexEth(_institutionalPirexEth);
        autoPxEth = ERC4626(_autoPxEth);
        institutionalAutoPxEth = ERC4626(_institutionalAutoPxEth);
        legacyRewardRecipient = _legacyRewardRecipient;
        _disableInitializers();
    }

    /**
     * @notice Initializes the contract with the provided parameters.
     * @dev This function must be called only once during contract deployment.
     * @param initialDelay        uint48  The initial delay value.
     * @param initialDefaultAdmin address The initial default admin address.
     */
    function initialize(
        uint48 initialDelay,
        address initialDefaultAdmin
    ) external initializer {
        __AccessControlDefaultAdminRules_init(
            initialDelay,
            initialDefaultAdmin
        );
    }

    /**
     * @notice Dissolve a validator belonging to the legacy recipient.
     * @dev    Allows the dissolution of a validator by the Oracle.
     * @param  _pubKey  bytes  Key of the validator.
     */
    function dissolveValidator(
        bytes calldata _pubKey
    ) external payable onlyRole(ORACLE_ROLE) {
        // Check which set the validator belongs to
        IPirexEth _pirexEth = _getValidatorManager(_pubKey);
        _pirexEth.dissolveValidator{value: msg.value}(_pubKey);
    }

    /**
     * @notice Dissolve a validator.
     * @dev    Allows the dissolution of a validator by the Oracle.
     * @param  _pubKey  bytes    Key of the validator.
     * @param  _amount  uint256  ETH amount.
     */
    function dissolveValidator(
        bytes calldata _pubKey,
        uint256 _amount
    ) external onlyRole(ORACLE_ROLE) {
        // Check which set the validator belongs to
        IPirexEth _pirexEth = _getValidatorManager(_pubKey);
        _pirexEth.dissolveValidator{value: _amount}(_pubKey);
    }

    /**
     * @notice Slash a validator.
     * @dev    Allows the slashing of a validator by a Keeper, potentially using a buffer for penalty compensation.
     * @param  _pubKey          bytes                      Key of the validator.
     * @param  _removeIndex     uint256                    Validator public key index.
     * @param  _amount          uint256                    ETH amount released from Beacon chain.
     * @param  _unordered       bool                       Removed in a gas-efficient way or not.
     * @param  _useBuffer       bool                       Whether to use a buffer to compensate for the penalty.
     * @param  _burnerAccounts  DataTypes.BurnerAccount[]  Burner accounts.
     */
    function slashValidator(
        bytes calldata _pubKey,
        uint256 _removeIndex,
        uint256 _amount,
        bool _unordered,
        bool _useBuffer,
        DataTypes.BurnerAccount[] calldata _burnerAccounts
    ) external payable onlyRole(KEEPER_ROLE) {
        if (
            msg.sender != legacyRewardRecipient && _useBuffer && msg.value > 0
        ) {
            revert Errors.NoETHAllowed();
        }

        // Check which set the validator belongs to
        DataTypes.ValidatorStatus _status = pirexEth.status(_pubKey);
        IPirexEth _pirexEth;

        if (
            _status == DataTypes.ValidatorStatus.Staking ||
            _status == DataTypes.ValidatorStatus.Withdrawable
        ) {
            _pirexEth = pirexEth;
        } else {
            // No further check needed as it will revert anyway if invalid pubKey is specified
            _pirexEth = institutionalPirexEth;
        }

        _pirexEth.slashValidator{
            value: (msg.sender == legacyRewardRecipient ? 0 : _amount) +
                msg.value
        }(
            _pubKey,
            _removeIndex,
            _amount,
            _unordered,
            _useBuffer,
            _burnerAccounts
        );
    }

    /**
     * @notice Forward harvested rewards from the legacy RewardRecipient.
     * @dev    Handles rewards from the legacy RewardRecipient.
     * @param  _endBlock  uint256  Block until which ETH rewards are computed.
     */
    function harvest(uint256 _endBlock) external payable onlyRole(KEEPER_ROLE) {
        _distributeRewards(msg.value, _endBlock);
    }

    /**
     * @notice Process available ETH received directly (except from the legacy recipient)
     * @dev    Handles rewards from validators using the new withdrawal credential.
     * @param  _amount    uint256  Amount of ETH to be harvested.
     * @param  _endBlock  uint256  Block until which ETH rewards are computed.
     */
    function harvest(
        uint256 _amount,
        uint256 _endBlock
    ) external onlyRole(KEEPER_ROLE) {
        _distributeRewards(_amount, _endBlock);
    }

    /**
     * @notice Retrieve the pirexEth instance where the validator belongs to based on pubKey
     * @param  _pubKey  bytes      Key of the validator.
     * @return          IPirexEth  PirexEth instance managing the specified pubKey
     */
    function _getValidatorManager(
        bytes calldata _pubKey
    ) internal view returns (IPirexEth) {
        if (
            pirexEth.status(_pubKey) == DataTypes.ValidatorStatus.Withdrawable
        ) {
            return pirexEth;
        } else {
            // No further check needed as it will revert anyway if invalid pubKey is specified
            return institutionalPirexEth;
        }
    }

    /**
     * @notice Distribute received rewards.
     * @dev    Rewards are proportionately distributed to both institutional and standard pirexEth systems
     *         based on the ratio of managed assets.
     * @param  _amount    uint256  Amount of ETH to be harvested.
     * @param  _endBlock  uint256  Block until which ETH rewards are computed.
     */
    function _distributeRewards(uint256 _amount, uint256 _endBlock) internal {
        // Calculate the rewards that should go to the institutional system based on the total assets ratio
        uint256 standardAssets = autoPxEth.totalAssets();
        uint256 institutionalAssets = institutionalAutoPxEth.totalAssets();
        uint256 institutionalRewards = (institutionalAssets * _amount) /
            (standardAssets + institutionalAssets);
        uint256 standardRewards = _amount - institutionalRewards;

        // Prevent harvest when either system's reward is still below reward rate for 1 week
        // Note that this restriction only applies to vaults managing non-zero assets
        if (
            (standardRewards < 604_800 && standardAssets > 0) ||
            (institutionalRewards < 604_800 && institutionalAssets > 0)
        ) {
            revert Errors.NoRewards();
        }

        pirexEth.harvest{value: standardRewards}(_endBlock);
        institutionalPirexEth.harvest{value: institutionalRewards}(_endBlock);
    }

    /**
     * @notice Receive MEV rewards.
     * @dev    Allows the contract to receive MEV rewards in the form of ETH.
     */
    receive() external payable {}
}
