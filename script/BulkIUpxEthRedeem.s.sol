// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {Script} from "forge-std/Script.sol";
import {InstitutionalPirexEth} from "src/InstitutionalPirexEth.sol";

contract BulkIUpxEthRedeemScript is Script {
    function run() external {
        uint256 vaultPrivateKey = vm.envUint("VAULT_PRIVATE_KEY");
        address institutionalPirexEthAddress = 0x7E97417195e90B8478Bdf5A98EE3d11709b27eCc;
        vm.startBroadcast(vaultPrivateKey);

        InstitutionalPirexEth institutionalPirexEth = InstitutionalPirexEth(institutionalPirexEthAddress);

        uint256[] memory amounts = new uint256[](3);
        amounts[0] = 1 ether; // replace with actual amounts
        amounts[1] = 1 ether;
        amounts[2] = 1 ether;

        uint256[] memory tokenIds = new uint256[](3);
        tokenIds[0] = 1; // replace with actual token IDs
        tokenIds[1] = 2;
        tokenIds[2] = 3;

        address receiver = vm.addr(vaultPrivateKey); // replace with actual receiver address

        institutionalPirexEth.bulkRedeemWithIUpxEth(tokenIds, amounts, receiver);

        vm.stopBroadcast();
    }
}
