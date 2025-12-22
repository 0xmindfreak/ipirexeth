// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {ERC20} from "solmate/tokens/ERC20.sol";
import {ERC20Upgradeable} from "openzeppelin-contracts-upgradeable/contracts/token/ERC20/ERC20Upgradeable.sol";
import {AccessControlDefaultAdminRulesUpgradeable} from "openzeppelin-contracts-upgradeable/contracts/access/extensions/AccessControlDefaultAdminRulesUpgradeable.sol";
import {Errors} from "../libraries/Errors.sol";
import {Initializable} from "openzeppelin-contracts-upgradeable/contracts/proxy/utils/Initializable.sol";
import {WrappedTokenStorage} from "./WrappedTokenStorage.sol";

/**
 * @title WrappedToken
 * @notice A contract for wrapping and unwrapping ERC20 tokens with access control.
 * @dev This contract allows wrapping and unwrapping of ERC20 tokens with role-based access control.
 *      It implements functions for wrapping, unwrapping, initializing, and operator approval.
 * @author redactedcartel.finance
 */
contract WrappedToken is
    Initializable,
    ERC20Upgradeable,
    AccessControlDefaultAdminRulesUpgradeable,
    WrappedTokenStorage
{
    // Roles
    /**
     * @notice The OPERATOR_ROLE role assigned for operator functions in the PxEth token contract.
     * @dev    Used to control access to critical functions.
     */
    bytes32 private constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");

    /**
     * @dev Bytes32 constant representing the role to mint new tokens.
     */
    bytes32 private constant MINTER_ROLE = keccak256("MINTER_ROLE");

    /**
     * @dev Bytes32 constant representing the role to burn (destroy) tokens.
     */
    bytes32 private constant BURNER_ROLE = keccak256("BURNER_ROLE");

    /**
     * @notice The role assigned to governance entities responsible for managing protocol parameters.
     * @dev    This role is assigned to governance entities that have the authority to manage and
     *         update various protocol parameters, ensuring the smooth operation and evolution of the protocol.
     */
    bytes32 internal constant GOVERNANCE_ROLE = keccak256("GOVERNANCE_ROLE");

    // Pirex contracts
    /**
     * @notice The undelrying token contract.
     * @dev    This variable holds the address of the underlying token contract
     * @custom:oz-upgrades-unsafe-allow state-variable-immutable
     */
    ERC20 public immutable underlyingToken;

    /**
     * @notice Constructor to initialize iPxEth token with access control.
     * @custom:oz-upgrades-unsafe-allow constructor
     */
    constructor(ERC20 _underlyingToken) {
        underlyingToken = _underlyingToken;
        _disableInitializers();
    }

    /**
     * @notice Initializes the contract with the provided parameters.
     * @dev This function must be called only once during contract deployment.
     * @param _name               string  The name of the ERC20 token.
     * @param _symbol             string  The symbol of the ERC20 token.
     * @param initialDelay        uint48  The initial delay value.
     * @param initialDefaultAdmin address The initial default admin address.
     */
    function initialize(
        string memory _name,
        string memory _symbol,
        uint48 initialDelay,
        address initialDefaultAdmin
    ) external initializer {
        __AccessControlDefaultAdminRules_init(
            initialDelay,
            initialDefaultAdmin
        );
        __ERC20_init(_name, _symbol);
    }

    function wrap(
        address _receiver,
        uint256 _amount
    ) external onlyRole(MINTER_ROLE) {
        underlyingToken.transferFrom(msg.sender, address(this), _amount);
        _mint(_receiver, _amount);
    }

    function unwrap(
        address _receiver,
        uint _amount
    ) external onlyRole(BURNER_ROLE) {
        _burn(msg.sender, _amount);
        underlyingToken.transfer(_receiver, _amount);
    }

    /**
     * @notice Operator function to approve allowances for specified accounts and amounts.
     * @dev    Only callable by the operator role.
     * @param  _from    address  Owner of the tokens.
     * @param  _to      address  Account to be approved.
     * @param  _amount  uint256  Amount to be approved.
     */
    function operatorApprove(
        address _from,
        address _to,
        uint256 _amount
    ) external onlyRole(OPERATOR_ROLE) {
        if (_from == address(0)) revert Errors.ZeroAddress();
        if (_to == address(0)) revert Errors.ZeroAddress();

        ERC20Storage storage __$;
        assembly {
            __$.slot := 0x52c63247e1f47db19d5ce0460030c497f067ca4cebf71ba98eeadabe20bace00
        }
        __$._allowances[_from][_to] = _amount;

        emit Approval(_from, _to, _amount);
    }
}
