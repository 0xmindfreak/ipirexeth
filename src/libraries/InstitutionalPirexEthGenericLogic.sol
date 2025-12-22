// SPDX-License-Identifier: MIT
pragma solidity 0.8.25;

import {DataTypes} from "./DataTypes.sol";
import {Constants} from "./Constants.sol";
import {PxEth} from "../PxEth.sol";

/**
 * @title InstitutionalPirexEthGenericLogic
 * @notice Library containing the logic for Institutional PirexEth utilities.
 * @dev This library provides the implementation for various utilities related to Institutional PirexEth.
 * @author redactedcartel.finance
 */
library InstitutionalPirexEthGenericLogic {
    /**
     * @notice Calculates the post-fee asset amount and fee amount based on the specified fee type and total assets.
     * @dev This function calculates the post-fee asset amount and fee amount based on the specified fee type and total assets.
     * @param   f              DataTypes.Fees  representing the fee type.
     * @param   assets         uint256         Total ETH or pxETH asset amount.
     * @return  postFeeAmount  uint256         Post-fee asset amount (for mint/burn/claim/etc.).
     * @return  feeAmount      uint256         Fee amount.
     */
    function computeAssetAmounts(
        mapping(DataTypes.Fees => uint32) storage fees,
        DataTypes.Fees f,
        uint256 assets
    ) public view returns (uint256 postFeeAmount, uint256 feeAmount) {
        feeAmount = (assets * fees[f]) / Constants.DENOMINATOR;
        postFeeAmount = assets - feeAmount;
    }
}
