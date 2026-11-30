# GuardAgent demo video script (~2:30)

Format: captioned slideshow (slides + on-screen captions), 1280×720.
Voiceover can be layered later; captions carry the full narration.

## Slide 1 — Title (0:00–0:15)
**GuardAgent — an AI trading agent whose risk limits live on-chain**
HSK Chain Horizon Hackathon · Seoul · Track 1: AI Agent Trading
Caption: "AI trading agents are powerful — and one bad decision away from
blowing up an account. GuardAgent makes the limits unbreakable."

## Slide 2 — The problem (0:15–0:35)
Caption: "Today, an agent's risk controls live in the agent's own code.
If the agent is compromised, buggy, or just wrong, nothing stops it from
over-sizing a trade or trading through a crash. We run a live copy-trading
system where a drawdown breaker saved the account more than once — so we
asked: what if the breaker lived in a contract instead?"

## Slide 3 — Architecture (0:35–1:00)
Diagram: Owner → AgentVault ← Agent → DEX router.
Caption: "The agent can only trade through the AgentVault contract.
The vault enforces a per-entry position cap, a drawdown circuit breaker,
router and token whitelists, and an owner kill switch. Equity is computed
on-chain from balances times oracle prices, and every trade emits an
auditable event."

## Slide 4 — Live demo, steps 1–2 (1:00–1:30)
Terminal evidence: buy 20,000 mUSDT OK (tx 0x49a9…); 30,000 entry reverted.
Caption: "On HSK Chain testnet, the agent buys inside its 25% cap — fine.
It tries a 30,000 entry — the vault reverts it. The agent cannot
over-size, even if it wants to."

## Slide 5 — Live demo, steps 3–5 (1:30–2:00)
Crash → breakerTripped = true → entry reverted → full exit OK.
Caption: "The price crashes 60%. The vault's equity check trips the
breaker: new entries are blocked at the contract level, but exits stay
open, so the agent can always de-risk. Only the owner can reset."

## Slide 6 — Dashboard + close (2:00–2:30)
Dashboard screenshot values + roadmap bullets.
Caption: "Everything is verifiable on-chain: equity, breaker state, and
parameters, live from the HSK testnet RPC. Next: HSKSwap pools, a
production price feed, and mainnet deployment. GuardAgent — let the
agent be smart; let the contract be strict."
