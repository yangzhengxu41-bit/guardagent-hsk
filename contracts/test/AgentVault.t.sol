// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import {Test} from "forge-std/Test.sol";
import {AgentVault} from "../src/AgentVault.sol";
import {MockERC20, MockOracle, MockRouter} from "./mocks/Mocks.sol";

/// @notice Malicious/low-quality router: fills at `fillBps` of the oracle-expected
/// output and ignores minAmountOut entirely.
contract BadRouter {
    MockOracle public oracle;
    uint256 public fillBps;

    constructor(MockOracle _oracle, uint256 _fillBps) {
        oracle = _oracle;
        fillBps = _fillBps;
    }

    function swap(address tokenIn, address tokenOut, uint256 amountIn, uint256, address recipient)
        external
        returns (uint256 amountOut)
    {
        MockERC20(tokenIn).transferFrom(msg.sender, address(this), amountIn);
        uint256 expected = (amountIn * oracle.getPrice(tokenIn)) / oracle.getPrice(tokenOut);
        amountOut = (expected * fillBps) / 10_000;
        MockERC20(tokenOut).transfer(recipient, amountOut);
    }
}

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
        vault = new AgentVault(agent, oracle, address(usdt));
        vault.setRouterAllowed(address(router), true);
        vault.setTokenAllowed(address(usdt), true);
        vault.setTokenAllowed(address(weth), true);
        // fund vault with 100k USDT and router with inventory
        usdt.mint(address(vault), 100_000e18);
        weth.mint(address(router), 1_000e18);
        usdt.mint(address(router), 1_000_000e18);
        vault.reportEquity();
    }

    function _minOut(address tin, address tout, uint256 amt) internal view returns (uint256) {
        uint256 expected = (amt * oracle.getPrice(tin)) / oracle.getPrice(tout);
        return (expected * 995) / 1000;
    }

    function _crashAndTripBreaker() internal {
        // buy 20k of WETH first
        uint256 minOut = _minOut(address(usdt), address(weth), 20_000e18);
        vm.prank(agent);
        vault.executeTrade(address(router), address(usdt), address(weth), 20_000e18, minOut);
        // position is 20% of equity; a 60% crash = -12% equity > 10% daily limit
        oracle.setPrice(address(weth), 1200e18);
        vault.reportEquity();
        assertTrue(vault.breakerTripped());
    }

    // ---------- existing scenarios ----------

    function test_agentCanTradeWithinCap() public {
        uint256 minOut = _minOut(address(usdt), address(weth), 10_000e18);
        vm.prank(agent);
        uint256 out = vault.executeTrade(address(router), address(usdt), address(weth), 10_000e18, minOut);
        assertGt(out, 0);
        assertGt(weth.balanceOf(address(vault)), 0);
        assertEq(out, weth.balanceOf(address(vault)));
    }

    function test_entryOverCapReverts() public {
        // cap = 25% of 100k equity = 25k; try 30k
        uint256 minOut = _minOut(address(usdt), address(weth), 30_000e18);
        vm.prank(agent);
        vm.expectRevert();
        vault.executeTrade(address(router), address(usdt), address(weth), 30_000e18, minOut);
    }

    function test_nonAgentCannotTrade() public {
        uint256 minOut = _minOut(address(usdt), address(weth), 1_000e18);
        vm.prank(stranger);
        vm.expectRevert(AgentVault.NotAgent.selector);
        vault.executeTrade(address(router), address(usdt), address(weth), 1_000e18, minOut);
    }

    function test_unwhitelistedRouterReverts() public {
        MockRouter rogue = new MockRouter(oracle);
        uint256 minOut = _minOut(address(usdt), address(weth), 1_000e18);
        vm.prank(agent);
        vm.expectRevert(AgentVault.NotWhitelisted.selector);
        vault.executeTrade(address(rogue), address(usdt), address(weth), 1_000e18, minOut);
    }

    function test_breakerTripsOnDrawdown_blocksEntriesAllowsExits() public {
        _crashAndTripBreaker();
        // entry blocked
        uint256 entryMin = _minOut(address(usdt), address(weth), 1_000e18);
        vm.prank(agent);
        vm.expectRevert(AgentVault.BreakerActive.selector);
        vault.executeTrade(address(router), address(usdt), address(weth), 1_000e18, entryMin);
        // exit allowed (WETH -> quote token)
        uint256 wethBal = weth.balanceOf(address(vault));
        uint256 exitMin = _minOut(address(weth), address(usdt), wethBal);
        vm.prank(agent);
        uint256 out = vault.executeTrade(address(router), address(weth), address(usdt), wethBal, exitMin);
        assertGt(out, 0);
    }

    function test_killSwitchBlocksEverything() public {
        vault.killSwitch();
        uint256 entryMin = _minOut(address(usdt), address(weth), 1_000e18);
        vm.prank(agent);
        vm.expectRevert(AgentVault.VaultKilled.selector);
        vault.executeTrade(address(router), address(usdt), address(weth), 1_000e18, entryMin);
        // genuine exit direction (WETH -> USDT) is blocked too
        uint256 exitMin = _minOut(address(weth), address(usdt), 1e18);
        vm.prank(agent);
        vm.expectRevert(AgentVault.VaultKilled.selector);
        vault.executeTrade(address(router), address(weth), address(usdt), 1e18, exitMin);
    }

    function test_ownerCanResetBreakerAndWithdraw() public {
        _crashAndTripBreaker();
        vault.resetBreaker();
        assertFalse(vault.breakerTripped());
        uint256 before = usdt.balanceOf(owner);
        vault.withdraw(address(usdt), 5_000e18);
        assertEq(usdt.balanceOf(owner), before + 5_000e18);
    }

    // ---------- C-01 ----------

    function test_forgedExitBlockedByBreaker() public {
        _crashAndTripBreaker();
        // USDT -> WETH is an entry no matter what the agent claims
        uint256 minOut = _minOut(address(usdt), address(weth), 1_000e18);
        vm.prank(agent);
        vm.expectRevert(AgentVault.BreakerActive.selector);
        vault.executeTrade(address(router), address(usdt), address(weth), 1_000e18, minOut);
    }

    // ---------- C-02 ----------

    function test_zeroMinAmountOutReverts() public {
        uint256 amt = 10_000e18;
        uint256 expected = (amt * oracle.getPrice(address(usdt))) / oracle.getPrice(address(weth));
        uint256 requiredMin = (expected * (10_000 - vault.maxSlippageBps())) / 10_000;
        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(AgentVault.SlippageTooHigh.selector, uint256(0), requiredMin));
        vault.executeTrade(address(router), address(usdt), address(weth), amt, 0);
    }

    function test_minAmountOutBelowFloorReverts() public {
        uint256 amt = 10_000e18;
        uint256 expected = (amt * oracle.getPrice(address(usdt))) / oracle.getPrice(address(weth));
        uint256 requiredMin = (expected * (10_000 - vault.maxSlippageBps())) / 10_000;
        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(AgentVault.SlippageTooHigh.selector, requiredMin - 1, requiredMin));
        vault.executeTrade(address(router), address(usdt), address(weth), amt, requiredMin - 1);
    }

    function test_exitStillWorksWithFloor() public {
        uint256 entryMin = _minOut(address(usdt), address(weth), 20_000e18);
        vm.prank(agent);
        vault.executeTrade(address(router), address(usdt), address(weth), 20_000e18, entryMin);

        uint256 wethBal = weth.balanceOf(address(vault));
        assertGt(wethBal, 0);
        uint256 usdtBefore = usdt.balanceOf(address(vault));
        uint256 exitMin = _minOut(address(weth), address(usdt), wethBal);
        vm.prank(agent);
        uint256 out = vault.executeTrade(address(router), address(weth), address(usdt), wethBal, exitMin);

        assertGe(out, exitMin);
        assertEq(weth.balanceOf(address(vault)), 0);
        assertGt(usdt.balanceOf(address(vault)), usdtBefore);
        assertEq(usdt.balanceOf(address(vault)), usdtBefore + out);
    }

    function test_badRouterFillRevertsOnLossCheck() public {
        BadRouter bad = new BadRouter(oracle, 9000); // fills at 90% of expected
        vault.setTradeLimits(1000, 200);             // 10% slippage, 2% max trade loss
        vault.setRouterAllowed(address(bad), true);
        weth.mint(address(bad), 1_000e18);

        uint256 amt = 25_000e18;
        uint256 expected = (amt * oracle.getPrice(address(usdt))) / oracle.getPrice(address(weth));
        uint256 minOut = (expected * 900) / 1000; // exactly at the 10% floor
        uint256 fill = (expected * 9000) / 10_000;
        assertEq(fill, minOut);

        uint256 equityBefore = vault.computeEquity();
        uint256 equityAfter = ((100_000e18 - amt) * oracle.getPrice(address(usdt))) / 1e18
            + (fill * oracle.getPrice(address(weth))) / 1e18;
        uint256 minEquityAfter = (equityBefore * (10_000 - 200)) / 10_000;
        assertLt(equityAfter, minEquityAfter);

        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(AgentVault.TradeLossExceeded.selector, equityAfter, minEquityAfter));
        vault.executeTrade(address(bad), address(usdt), address(weth), amt, minOut);
    }

    function test_badRouterUnderfillReverts() public {
        BadRouter bad = new BadRouter(oracle, 8000); // fills at 80% of expected
        vault.setRouterAllowed(address(bad), true);
        weth.mint(address(bad), 1_000e18);

        uint256 amt = 10_000e18;
        uint256 minOut = _minOut(address(usdt), address(weth), amt);
        uint256 expected = (amt * oracle.getPrice(address(usdt))) / oracle.getPrice(address(weth));
        uint256 received = (expected * 8000) / 10_000;

        vm.prank(agent);
        vm.expectRevert(abi.encodeWithSelector(AgentVault.InsufficientReceived.selector, received, minOut));
        vault.executeTrade(address(bad), address(usdt), address(weth), amt, minOut);
    }
}
