// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {Errors} from "./Errors.sol";
import {DataTypes} from "./DataTypes.sol";
import {ValidatorQueue} from "./ValidatorQueue.sol";

/**
 * @title InstitutionalPirexEthValidatorManagementLogic
 * @notice Library containing the logic for Institutional PirexEth validator management operations.
 * @dev This library provides the implementation for various validator management operation related to Institutional PirexEth.
 * @author redactedcartel.finance
 */
library InstitutionalPirexEthValidatorManagementLogic {
    /**
     * @dev This library extends the functionality of the DataTypes.ValidatorDeque data structure to facilitate validator management.
     */
    using ValidatorQueue for DataTypes.ValidatorDeque;

    /**
     * @notice Add multiple synchronized validators to the queue to be ready for staking.
     * @dev This function is responsible for adding multiple validators to the initialized validator queue,
     *      ensuring synchronization with the PirexEthValidators state variables.
     * @param pirexEthValidatorVars DataTypes.PirexEthValidatorVars The storage variable holding PirexEthValidators related state variables.
     * @param status                mapping                         The storage variable representing the mapping of validator public keys to their status.
     * @param initializedValidators DataTypes.ValidatorDeque        The storage variable representing the deque of initialized validators.
     * @param validators            DataTypes.Validator[]           An array of validator details (public key, withdrawal credentials, etc.).
     */
    function executeAddInitializedValidators(
        DataTypes.PirexEthValidatorVars storage pirexEthValidatorVars,
        mapping(bytes => DataTypes.ValidatorStatus) storage status,
        DataTypes.ValidatorDeque storage initializedValidators,
        DataTypes.Validator[] memory validators
    ) external {
        uint256 _arrayLength = validators.length;
        for (uint256 _i; _i < _arrayLength; ) {
            if (status[validators[_i].pubKey] != DataTypes.ValidatorStatus.None)
                revert Errors.NoUsedValidator();

            initializedValidators.add(
                validators[_i],
                pirexEthValidatorVars.withdrawalCredentials
            );

            unchecked {
                ++_i;
            }
        }
    }

    /**
     * @notice Remove an initialized validator from the queue.
     * @dev This function is responsible for removing an initialized validator from the specified deque.
     * @param initializedValidators DataTypes.ValidatorDeque The storage variable representing the deque of initialized validators.
     * @param pubKey                bytes                    The public key of the validator to be removed.
     * @param removeIndex           uint256                  The index of the validator to be removed.
     * @param unordered             bool                     A flag indicating whether removal should be unordered (true) or ordered (false).
     */
    function executeRemoveInitializedValidator(
        DataTypes.ValidatorDeque storage initializedValidators,
        bytes memory pubKey,
        uint256 removeIndex,
        bool unordered
    ) external {
        bytes memory _removedPubKey;

        if (unordered) {
            _removedPubKey = initializedValidators.removeUnordered(removeIndex);
        } else {
            _removedPubKey = initializedValidators.removeOrdered(removeIndex);
        }

        assert(keccak256(_removedPubKey) == keccak256(pubKey));
    }
}
