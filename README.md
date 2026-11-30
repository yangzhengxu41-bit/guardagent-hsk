# GuardAgent — an AI trading agent whose risk limits live on-chain

**HSK Chain Horizon Hackathon · Seoul — Track 1: AI Agent Trading**

Most "AI trading agents" ask you to trust the agent's own code not to blow up
your account. GuardAgent flips that: the agent trades through a vault
contract, and the vault — not the agent — enforces the hard limits:

- **Position cap**: no single entry can exceed a configurable % of equity
  (default 25%). The agent literally cannot over-size a trade.
- **Drawdown circuit breaker**: if equity falls more than the daily limit
  (default −10% from day start, or −20% from peak), the vault trips:
  new entries are blocked at the contract level, exits stay open.
  Only the owner can reset it.
- **Whitelists**: the agent can only call approved routers and tokens.
- **Kill switch**: the owner can freeze all trading instantly.
- **On-chain equity accounting**: equity is computed from token balances ×
  oracle prices inside the contract, and every trade emits an event —
  the agent's track record is auditable by anyone.

The design comes from a live copy-trading system we operate in production
(drawdown breaker, position caps, kill switch) — ported from off-chain
guardrails into a smart contract, so the limits hold even if the agent
process is compromised or simply wrong.

## Architecture

```
            ┌──────────────────────────────┐
  Owner ───▶│  AgentVault (HSK Chain)      │◀─── Agent (hot wallet)
 (cold)     │  • position cap              │     • signal logic
            │  • drawdown breaker          │     • calls executeTrade()
            │  • router/token whitelists   │
            │  • kill switch               │
            │  • equity = Σ balance×price  │
            └──────────┬───────────────────┘
                       │ swap (whitelisted router only)
                       ▼
                 HSKSwap / DEX router
```

- `contracts/src/AgentVault.sol` — the vault (Foundry, Solidity 0.8.24)
- `contracts/test/AgentVault.t.sol` — 7 tests: cap enforcement, breaker
  trip/blocks-entries/allows-exits, kill switch, whitelists, permissions
- `contracts/script/Deploy.s.sol` — one-command deployment
- `agent/demo_agent.py` — demo agent running the full scenario on testnet
- `dashboard/index.html` — live read-only dashboard (equity, breaker
  state, parameters) reading HSK Chain testnet RPC

## Live on HSK Chain Testnet (chain 133)

| Contract | Address |
|---|---|
| AgentVault | `0x1caBcbc5f34685953D18F08233E0D1F4DE010034` |
| MockRouter (demo DEX) | `0x83EB89D3CfbBd6F6C10A29426a7b29E3dEDA97Be` |
| MockOracle | `0x9754c947d4513d4608A75d8149489b38BF0357D4` |
| mUSDT | `0x41De37FDF8Fe16813E41697bea4A5699801f7CC6` |
| mWETH | `0x3B3dB88D6f3f98486945Aa821fdCc30E5aAE18AF` |

RPC: `https://testnet.hsk.xyz`

### Demo run (all on-chain, see `demo-evidence.md`)

1. Agent buys mWETH with 20,000 mUSDT (inside the 25% cap) — ✅
2. Agent tries a 30,000 entry — ❌ reverted by the vault (`PositionTooLarge`)
3. Price crashes −60% → `reportEquity()` trips the breaker — ✅
4. Agent tries a new entry while tripped — ❌ reverted (`BreakerActive`)
5. Agent exits the full position during the breaker — ✅ (exits always allowed)
6. Owner resets the breaker — ✅

## Run it yourself

```bash
# tests
cd contracts && forge test

# deploy to HSK testnet (needs a testnet wallet with faucet HSK)
forge script script/Deploy.s.sol --rpc-url https://testnet.hsk.xyz \
  --broadcast --private-key $PK

# run the demo scenario (reads deployments.json + keys/testnet-wallet.txt)
python3 agent/demo_agent.py
```

## Roadmap to mainnet

- Swap the mock router/oracle for HSKSwap pools and a production price feed
- Separate owner (cold) and agent (hot) wallets; agent key holds no
  withdrawal rights by construction
- Conversational interface for positions/PnL and risk-parameter tuning
- Deploy to HSK Chain mainnet (required for prize claim; gas budget < $15)

## Notes

Demo tokens/router/oracle are testnet stand-ins so the full risk-control
loop can be exercised end-to-end without real funds. The vault logic is
router-agnostic: any DEX router implementing the swap interface can be
whitelisted.
