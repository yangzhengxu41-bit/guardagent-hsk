// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

/// @title AgentVault — on-chain risk limits for an autonomous trading agent
/// @notice The agent (hot wallet) can only trade through this vault. Position
/// caps, a daily-drawdown circuit breaker, whitelists and an owner kill
/// switch are enforced by the contract, not by the agent's goodwill.
/// Equity is computed on-chain from token balances x oracle prices.

interface IERC20 {
    function transfer(address to, uint256 amount) external returns (bool);
    function transferFrom(address from, address to, uint256 amount) external returns (bool);
    function balanceOf(address account) external view returns (uint256);
    function approve(address spender, uint256 amount) external returns (bool);
}

interface ISwapRouter {
    function swap(
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 minAmountOut,
        address recipient
    ) external returns (uint256 amountOut);
}

interface IPriceOracle {
    /// @return price of one whole token unit, scaled by 1e18, in quote units
    function getPrice(address token) external view returns (uint256);
}

contract AgentVault {
    address public owner;
    address public agent;
    IPriceOracle public oracle;

    bool public killed;
    bool public breakerTripped;

    uint256 public maxPositionBps;        // per-trade entry cap, bps of equity
    uint256 public dailyDrawdownLimitBps; // day drawdown that trips the breaker
    uint256 public peakDrawdownLimitBps;  // drawdown from peak that trips it

    uint256 public dayStartEquity;
    uint256 public peakEquity;
    uint256 public lastEquity;
    uint256 public currentDay;

    mapping(address => bool) public allowedRouters;
    mapping(address => bool) public allowedTokens;
    address[] public trackedTokens;

    event TradeExecuted(address indexed router, address tokenIn, address tokenOut, uint256 amountIn, uint256 amountOut, bool isExit, uint256 equityAfter);
    event EquityReported(uint256 equity, uint256 peakEquity, uint256 dayStartEquity);
    event BreakerTripped(uint256 equity, uint256 referenceEquity, string reason);
    event BreakerReset(uint256 equity);
    event Killed();
    event ParamsUpdated(uint256 maxPositionBps, uint256 dailyDrawdownLimitBps, uint256 peakDrawdownLimitBps);
    event AgentUpdated(address agent);
    event Withdrawn(address token, uint256 amount);

    error NotOwner();
    error NotAgent();
    error VaultKilled();
    error BreakerActive();
    error NotWhitelisted();
    error PositionTooLarge(uint256 amountIn, uint256 cap);
    error ZeroEquity();

    modifier onlyOwner() { if (msg.sender != owner) revert NotOwner(); _; }
    modifier onlyAgent() { if (msg.sender != agent) revert NotAgent(); _; }

    constructor(address _agent, IPriceOracle _oracle) {
        owner = msg.sender;
        agent = _agent;
        oracle = _oracle;
        maxPositionBps = 2500;         // 25% of equity per entry
        dailyDrawdownLimitBps = 1000;  // -10% day drawdown trips
        peakDrawdownLimitBps = 2000;   // -20% from peak trips
        currentDay = block.timestamp / 1 days;
    }

    // ---------- owner controls ----------

    function setAgent(address _agent) external onlyOwner {
        agent = _agent;
        emit AgentUpdated(_agent);
    }

    function setParams(uint256 _maxPositionBps, uint256 _dailyDrawdownLimitBps, uint256 _peakDrawdownLimitBps) external onlyOwner {
        maxPositionBps = _maxPositionBps;
        dailyDrawdownLimitBps = _dailyDrawdownLimitBps;
        peakDrawdownLimitBps = _peakDrawdownLimitBps;
        emit ParamsUpdated(_maxPositionBps, _dailyDrawdownLimitBps, _peakDrawdownLimitBps);
    }

    function setRouterAllowed(address router, bool allowed) external onlyOwner {
        allowedRouters[router] = allowed;
    }

    function setTokenAllowed(address token, bool allowed) external onlyOwner {
        if (allowed && !allowedTokens[token]) trackedTokens.push(token);
        allowedTokens[token] = allowed;
    }

    function killSwitch() external onlyOwner {
        killed = true;
        emit Killed();
    }

    function resetBreaker() external onlyOwner {
        uint256 equity = computeEquity();
        breakerTripped = false;
        dayStartEquity = equity;
        peakEquity = equity;
        lastEquity = equity;
        emit BreakerReset(equity);
    }

    function withdraw(address token, uint256 amount) external onlyOwner {
        IERC20(token).transfer(owner, amount);
        emit Withdrawn(token, amount);
    }

    function deposit(address token, uint256 amount) external onlyOwner {
        IERC20(token).transferFrom(msg.sender, address(this), amount);
    }

    // ---------- equity accounting ----------

    function computeEquity() public view returns (uint256 equity) {
        for (uint256 i = 0; i < trackedTokens.length; i++) {
            address t = trackedTokens[i];
            if (!allowedTokens[t]) continue;
            uint256 bal = IERC20(t).balanceOf(address(this));
            if (bal == 0) continue;
            equity += (bal * oracle.getPrice(t)) / 1e18;
        }
    }

    /// @notice Refresh equity, roll the day, update peak, trip breaker if needed.
    function reportEquity() public returns (uint256 equity) {
        equity = computeEquity();
        uint256 today = block.timestamp / 1 days;
        if (today != currentDay) {
            currentDay = today;
            dayStartEquity = equity;
        }
        if (dayStartEquity == 0) dayStartEquity = equity;
        if (equity > peakEquity) peakEquity = equity;
        lastEquity = equity;
        emit EquityReported(equity, peakEquity, dayStartEquity);

        if (!breakerTripped && equity > 0) {
            if (dayStartEquity > 0 && equity < dayStartEquity) {
                uint256 dd = ((dayStartEquity - equity) * 10_000) / dayStartEquity;
                if (dd >= dailyDrawdownLimitBps) {
                    breakerTripped = true;
                    emit BreakerTripped(equity, dayStartEquity, "daily drawdown limit");
                }
            }
            if (!breakerTripped && peakEquity > 0 && equity < peakEquity) {
                uint256 dd = ((peakEquity - equity) * 10_000) / peakEquity;
                if (dd >= peakDrawdownLimitBps) {
                    breakerTripped = true;
                    emit BreakerTripped(equity, peakEquity, "peak drawdown limit");
                }
            }
        }
    }

    // ---------- trading ----------

    function executeTrade(
        address router,
        address tokenIn,
        address tokenOut,
        uint256 amountIn,
        uint256 minAmountOut,
        bool isExit
    ) external onlyAgent returns (uint256 amountOut) {
        if (killed) revert VaultKilled();
        if (!allowedRouters[router] || !allowedTokens[tokenIn] || !allowedTokens[tokenOut]) {
            revert NotWhitelisted();
        }
        uint256 equity = reportEquity();
        if (equity == 0) revert ZeroEquity();
        if (!isExit) {
            if (breakerTripped) revert BreakerActive();
            uint256 cap = (equity * maxPositionBps) / 10_000;
            // amountIn is denominated in tokenIn; convert cap via oracle price
            uint256 amountInValue = (amountIn * oracle.getPrice(tokenIn)) / 1e18;
            if (amountInValue > cap) revert PositionTooLarge(amountInValue, cap);
        }
        IERC20(tokenIn).approve(router, amountIn);
        amountOut = ISwapRouter(router).swap(tokenIn, tokenOut, amountIn, minAmountOut, address(this));
        uint256 equityAfter = reportEquity();
        emit TradeExecuted(router, tokenIn, tokenOut, amountIn, amountOut, isExit, equityAfter);
    }
}
