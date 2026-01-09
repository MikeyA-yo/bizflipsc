// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/bizflip.sol";
import "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract DeployBizflip is Script {
    function run() external returns (address proxy, address implementation) {
        uint256 deployerPrivateKey = vm.envOr(
            "PRIVATE_KEY",
            uint256(
                0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80
            )
        ); // Anvil default #0
        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy Implementation
        BizflipFactory implementationContract = new BizflipFactory();
        implementation = address(implementationContract);

        // 2. Encode Initialization Data
        bytes memory initData = abi.encodeWithSelector(
            BizflipFactory.initialize.selector,
            "Bizflip Property",
            "BZFP",
            0.01 ether
        );

        // 3. Deploy Proxy
        ERC1967Proxy proxyContract = new ERC1967Proxy(implementation, initData);
        proxy = address(proxyContract);

        vm.stopBroadcast();

        console.log("Implementation deployed at:", implementation);
        console.log("Proxy deployed at:", proxy);
    }
}
