# GitHub push package — ready for one approval (2026-12-01)

Local repo: ~/workspace/hsk-horizon (commits 617c0f2, b2b251d + poster)
Target: new PUBLIC repo on Yang's GitHub account (yangzhengxu41-bit)

## Repo metadata
- Name: `guardagent`
- Description: "AI trading agent with on-chain risk limits — position cap + drawdown circuit breaker enforced by an AgentVault contract on HSK Chain. HSK Horizon Hackathon Seoul, Track 1."
- Visibility: public (hackathon requires public Git link)
- Default branch: main

## Push route (pick at approval time)
Route A (preferred): GitHub connector create-repo + push-files in as few
calls as possible (each connector write = one approval card for Yang;
batch all files in ONE push call).
Route B: Yang runs locally:
  git remote add origin https://github.com/yangzhengxu41-bit/guardagent.git
  git push -u origin main

Note: the Tencent-server PAT (muse-workflow-editor2) is scoped to
football-score-model + tesla-fleet-host only — it cannot create this repo.

## After push, fill BUIDL links
- GitHub: https://github.com/yangzhengxu41-bit/guardagent
- Demo video (repo file): https://github.com/yangzhengxu41-bit/guardagent/blob/main/video/guardagent-demo.mp4
  (or YouTube upload if Yang prefers — needs his Google account, ask first)
- Dashboard: https://github.com/yangzhengxu41-bit/guardagent/blob/main/dashboard/index.html

## Pre-push checklist (done 2026-12-01 07:36)
- [x] keys/ excluded via .gitignore (verified: no key files tracked)
- [x] video/guardagent-demo.mp4 tracked, 175s / 1.27MB, plays OK
- [x] video/poster.png extracted
- [x] Vault live on testnet: breakerTripped = 0 (ARMED after demo reset)
- [x] README + BUIDL_DRAFT.md committed
- [ ] Yang approval card → create repo + push (Route A) — NOT triggered yet
