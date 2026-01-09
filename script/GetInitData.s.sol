// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/bizflip.sol";

contract GetInitData is Script {
    function run() external pure {
        string memory name = "Bizflip Property";
        string memory symbol = "BZFP";
        uint256 mintFee = 0.01 ether;

        bytes memory data = abi.encodeWithSelector(
            BizflipFactory.initialize.selector,
            name,
            symbol,
            mintFee
        );

        console.log("--- COPY THE DATA BELOW FOR REMIX PROXY DEPLOYMENT ---");
        console.logBytes(data);
        console.log("------------------------------------------------------");
    }
}
