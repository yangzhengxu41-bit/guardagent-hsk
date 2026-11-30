// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {AgentVault} from "../src/AgentVault.sol";
import {MockERC20, MockOracle, MockRouter} from "./mocks/Mocks.sol";

contract AgentVaultTest is Test {
    AgentVault vault;
    MockERC20 usdt;
    MockERC20 weth;
    MockOracle oracle;
    MockRouter router;
    address owner = address(this);
    address agent = address(0xA6E17);
    address stranger = address(0xB0B);

    function setUp() public {
        usdt = new MockERC20("Mock USDT", "USDT");
        weth = new MockERC20("Mock WETH", "WETH");
        oracle = new MockOracle();
        oracle.setPrice(address(usdt), 1e18);       // $1
        oracle.setPrice(address(weth), 3000e18);    // $3,000
        router = new MockRouter(oracle);
        vault = new AgentVault(agent, oracle);
        vault.setRouterAllowed(address(router), true);
        vault.setTokenAllowed(address(usdt), true);
        vault.setTokenAllowed(address(weth), true);
        // fund vault with 100k USDT and router with inventory
        usdt.mint(address(vault), 100_000e18);
        weth.mint(address(router), 1_000e18);
        usdt.mint(address(router), 1_000_000e18);
        vault.reportEquity();
    }

    function test_agentCanTradeWithinCap() public {
        vm.prank(agent);
        uint256 out = vault.executeTrade(address(router), address(usdt), address(weth), 10_000e18, 0, false);
        assertGt(out, 0);
        assertGt(weth.balanceOf(address(vault)), 0);
    }

    function test_entryOverCapReverts() public {
        // cap = 25% of 100k equity = 25k; try 30k
        vm.prank(agent);
        vm.expectRevert();
        vault.executeTrade(address(router), address(usdt), address(weth), 30_000e18, 0, false);
    }

    function test_nonAgentCannotTrade() public {
        vm.prank(stranger);
        vm.expectRevert(AgentVault.NotAgent.selector);
        vault.executeTrade(address(router), address(usdt), address(weth), 1_000e18, 0, false);
    }

    function test_unwhitelistedRouterReverts() public {
        MockRouter rogue = new MockRouter(oracle);
        vm.prank(agent);
        vm.expectRevert(AgentVault.NotWhitelisted.selector);
        vault.executeTrade(address(rogue), address(usdt), address(weth), 1_000e18, 0, false);
    }

    function test_breakerTripsOnDrawdown_blocksEntriesAllowsExits() public {
        // buy 20k of WETH first
        vm.prank(agent);
        vault.executeTrade(address(router), address(usdt), address(weth), 20_000e18, 0, false);
        // crash WETH price 60%: equity drops from ~100k to ~88k+... make it trip:
        // position is 20% of equity; a 60% crash = -12% equity > 10% daily limit
        oracle.setPrice(address(weth), 1200e18);
        vault.reportEquity();
        assertTrue(vault.breakerTripped());
        // entry blocked
        vm.prank(agent);
        vm.expectRevert(AgentVault.BreakerActive.selector);
        vault.executeTrade(address(router), address(usdt), address(weth), 1_000e18, 0, false);
        // exit allowed
        uint256 wethBal = weth.balanceOf(address(vault));
        vm.prank(agent);
        uint256 out = vault.executeTrade(address(router), address(weth), address(usdt), wethBal, 0, true);
        assertGt(out, 0);
    }

    function test_killSwitchBlocksEverything() public {
        vault.killSwitch();
        vm.prank(agent);
        vm.expectRevert(AgentVault.VaultKilled.selector);
        vault.executeTrade(address(router), address(usdt), address(weth), 1_000e18, 0, false);
        vm.prank(agent);
        vm.expectRevert(AgentVault.VaultKilled.selector);
        vault.executeTrade(address(router), address(usdt), address(weth), 1_000e18, 0, true);
    }

    function test_ownerCanResetBreakerAndWithdraw() public {
        vm.prank(agent);
        vault.executeTrade(address(router), address(usdt), address(weth), 20_000e18, 0, false);
        oracle.setPrice(address(weth), 1200e18);
        vault.reportEquity();
        assertTrue(vault.breakerTripped());
        vault.resetBreaker();
        assertFalse(vault.breakerTripped());
        uint256 before = usdt.balanceOf(owner);
        vault.withdraw(address(usdt), 5_000e18);
        assertEq(usdt.balanceOf(owner), before + 5_000e18);
    }
}
