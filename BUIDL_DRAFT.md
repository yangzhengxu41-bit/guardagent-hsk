# DoraHacks BUIDL submission draft — GuardAgent

Event: HSK Chain Horizon Hackathon · Seoul (dorahacks.io/hackathon/hskchainseoul)
Track: Track 1 — AI Agent Trading
Submit by: 2026-12-02 (deadline 2026-12-03 12:00 CST / 13:00 KST)
Status: DRAFT — final version to be shown to Yang before submitting.

---

## Project name
GuardAgent

## Tagline (one line)
An AI trading agent whose risk limits live on-chain: position caps and a
drawdown circuit breaker enforced by the vault contract, not by the agent.

## Description (paste-ready)

**Problem.** AI trading agents are only as safe as their own code. If an
agent is compromised, buggy, or simply wrong, nothing stops it from
over-sizing a trade or trading through a crash. We operate a live
copy-trading system where a drawdown circuit breaker has repeatedly
protected real funds — but off-chain guardrails can always be bypassed by
the process they guard.

**Solution.** GuardAgent moves the guardrails into a smart contract. The
agent trades exclusively through an `AgentVault` on HSK Chain, and the
vault enforces:

- **Position cap** — no single entry may exceed a configurable share of
  equity (default 25%). Over-sized trades revert.
- **Drawdown circuit breaker** — if on-chain equity falls beyond the
  daily (−10%) or peak (−20%) limit, the vault trips: new entries are
  blocked at the contract level while exits remain open, so the agent
  can always de-risk. Only the owner can reset it.
- **Whitelists** — the agent may only call approved DEX routers and tokens.
- **Kill switch** — the owner can freeze all trading instantly.
- **On-chain equity accounting** — equity = Σ token balance × oracle
  price, computed inside the contract; every trade emits an event, so
  the agent's behavior is fully auditable.

**Live demo (HSK Chain testnet, chain 133).** Vault
`0x1caBcbc5f34685953D18F08233E0D1F4DE010034`. The demo agent: (1) buys
inside the cap ✅, (2) tries an over-cap entry — reverted by the vault,
(3) price crashes −60% and the breaker trips, (4) new entry while
tripped — reverted, (5) full exit during the breaker ✅, (6) owner
resets. All transaction hashes are in `demo-evidence.md` in the repo.

**Why HSK Chain.** Low fees make per-trade on-chain risk checks viable,
and the vault is router-agnostic: any DEX router implementing the swap
interface (e.g. HSKSwap) can be whitelisted. Roadmap: HSKSwap pools, a
production price feed, separated cold-owner / hot-agent wallets, and
mainnet deployment.

## Links
- GitHub: https://github.com/yangzhengxu41-bit/guardagent-hsk
  (pushed 2026-11-30, 90 files, README read back verified; repo created
  by Yang on phone, push completed same day — ahead of the 12-01 plan)
- Demo video: [TO FILL — video/guardagent-demo.mp4 local file, 2:55;
  connector cannot push video files, so not yet in the repo. Recommended:
  upload unlisted to the existing YouTube channel “杨正旭” (same route as
  Reactive Omni https://youtu.be/L6ylCW9uASA) and fill the URL here;
  alternative is a GitHub Release asset. Decide before the 12-02 submit.]
- Dashboard: dashboard/index.html in repo (reads HSK testnet RPC live)

## Tech stack
Solidity 0.8.24 · Foundry (7 unit tests) · Python demo agent · HSK Chain
testnet RPC

## Team
Solo builder (Yang) + AI pair-programming. Online participation;
available for online Demo Day pitch.

## Submission checklist (12-02)
- [x] GitHub repo pushed (2026-11-30), README read back verified
- [ ] Video link works (upload pending, see Links above)
- [ ] BUIDL created on DoraHacks under this event, Track 1 selected
- [ ] Demo video URL filled
- [ ] Final text shown to Yang before clicking submit
- [ ] Screenshot/confirmation of submission saved
