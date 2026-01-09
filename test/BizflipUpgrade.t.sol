// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/bizflip.sol";
import "@openzeppelin/contracts/proxy/ERC1967/ERC1967Proxy.sol";

contract BizflipUpgradeTest is Test {
    BizflipFactory public implementation;
    ERC1967Proxy public proxy;
    BizflipFactory public instance;

    address public owner = address(0x123);
    uint256 public mintFee = 0.01 ether;

    function setUp() public {
        vm.startPrank(owner);
        // Deploy Implementation
        implementation = new BizflipFactory();

        // Encode Init Data
        bytes memory initData = abi.encodeWithSelector(
            BizflipFactory.initialize.selector,
            "Bizflip Property",
            "BZFP",
            mintFee
        );

        // Deploy Proxy
        proxy = new ERC1967Proxy(address(implementation), initData);

        // Wrap proxy
        instance = BizflipFactory(address(proxy));
        vm.stopPrank();
    }

    function testInitialization() public {
        assertEq(instance.name(), "Bizflip Property");
        assertEq(instance.symbol(), "BZFP");
        assertEq(instance.mintFee(), mintFee);
        assertEq(instance.owner(), owner);
    }

    function testUpgrade() public {
        vm.startPrank(owner);

        // Deploy V2
        BizflipFactoryV2 v2Impl = new BizflipFactoryV2();

        // Upgrade
        instance.upgradeToAndCall(address(v2Impl), "");

        // Check new functionality
        BizflipFactoryV2 v2Instance = BizflipFactoryV2(address(proxy));
        assertEq(v2Instance.version(), "v2");

        // State preserved?
        assertEq(v2Instance.mintFee(), mintFee);

        vm.stopPrank();
    }
}

contract BizflipFactoryV2 is BizflipFactory {
    function version() public pure returns (string memory) {
        return "v2";
    }
}
