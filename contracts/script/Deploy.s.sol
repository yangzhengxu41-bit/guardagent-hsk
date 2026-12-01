// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Script, console} from "forge-std/Script.sol";
import {AgentVault} from "../src/AgentVault.sol";
import {MockERC20, MockOracle, MockRouter} from "../src/demo/DemoTokens.sol";

/// @notice Testnet demo deployment: tokens + oracle + router + vault, wired and funded.
/// Run: forge script script/Deploy.s.sol --rpc-url https://testnet.hsk.xyz --broadcast --private-key $PK
contract Deploy is Script {
    function run() external {
        vm.startBroadcast();
        address deployer = msg.sender;

        MockERC20 usdt = new MockERC20("Mock USDT", "mUSDT");
        MockERC20 weth = new MockERC20("Mock WETH", "mWETH");
        MockOracle oracle = new MockOracle();
        oracle.setPrice(address(usdt), 1e18);
        oracle.setPrice(address(weth), 3000e18);
        MockRouter router = new MockRouter(oracle);

        // Demo: deployer acts as both owner and agent hot wallet.
        // Production separates the two roles (owner = cold wallet).
        AgentVault vault = new AgentVault(deployer, oracle, address(usdt)); // quoteToken = mUSDT (C-01 fix)
        vault.setRouterAllowed(address(router), true);
        vault.setTokenAllowed(address(usdt), true);
        vault.setTokenAllowed(address(weth), true);

        usdt.mint(address(vault), 100_000e18);
        weth.mint(address(router), 1_000e18);
        usdt.mint(address(router), 1_000_000e18);
        vault.reportEquity();
        vm.stopBroadcast();

        console.log("USDT  ", address(usdt));
        console.log("WETH  ", address(weth));
        console.log("ORACLE", address(oracle));
        console.log("ROUTER", address(router));
        console.log("VAULT ", address(vault));
    }
}
