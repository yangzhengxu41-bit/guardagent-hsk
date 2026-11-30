#!/usr/bin/env python3
"""Render 1280x720 slides for the GuardAgent demo video."""
from PIL import Image, ImageDraw, ImageFont
import pathlib, textwrap

OUT = pathlib.Path(__file__).parent / "slides"
W, H = 1280, 720
BG = (11, 15, 20); FG = (230, 237, 243); MUT = (139, 148, 158)
ACC = (63, 185, 80); BAD = (248, 81, 73); WARN = (210, 153, 34); CARD = (22, 27, 34)

def font(size, bold=False):
    names = ["/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf",
             "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf" if bold else "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"]
    for n in names:
        try: return ImageFont.truetype(n, size)
        except Exception: continue
    return ImageFont.load_default()

def slide(idx, title, lines, caption, accent=ACC):
    img = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(img)
    d.rectangle([0, 0, W, 10], fill=accent)
    d.text((60, 48), title, font=font(44, True), fill=FG)
    y = 140
    for line, color, size in lines:
        for part in textwrap.wrap(line, width=58):
            d.text((60, y), part, font=font(size), fill=color)
            y += int(size * 1.45)
        y += 10
    # caption bar
    d.rectangle([0, H - 150, W, H], fill=CARD)
    cy = H - 132
    for part in textwrap.wrap(caption, width=95):
        d.text((60, cy), part, font=font(24), fill=FG)
        cy += 32
    img.save(OUT / f"slide{idx}.png")
    print(f"slide{idx} done")

slide(1, "GuardAgent", [
    ("An AI trading agent whose risk limits live on-chain", FG, 30),
    ("HSK Chain Horizon Hackathon · Seoul", MUT, 26),
    ("Track 1: AI Agent Trading", MUT, 26),
    ("Vault: 0x1caBcbc5f34685953D18F08233E0D1F4DE010034 (HSK testnet)", MUT, 20),
], "AI trading agents are powerful — and one bad decision away from blowing up an account. GuardAgent makes the limits unbreakable.")

slide(2, "The problem", [
    ("Agent risk controls usually live in the agent's own code.", FG, 28),
    ("Compromised, buggy, or simply wrong — nothing stops it from", FG, 28),
    ("over-sizing a trade or trading through a crash.", FG, 28),
    ("We operate a live copy-trading system where a drawdown breaker", MUT, 26),
    ("saved the account more than once. What if the breaker lived", MUT, 26),
    ("in a contract instead?", MUT, 26),
], "Today, an agent's risk controls live in the agent's own code. If the agent is compromised, buggy, or just wrong, nothing stops it. We asked: what if the breaker lived in a contract?")

slide(3, "Architecture", [
    ("Owner (cold)  ->  AgentVault  <-  Agent (hot wallet)", FG, 26),
    ("- Position cap: max 25% of equity per entry", ACC, 27),
    ("- Drawdown breaker: -10% day / -20% peak -> entries blocked", ACC, 27),
    ("- Router + token whitelists", ACC, 27),
    ("- Kill switch (owner only)", ACC, 27),
    ("- Equity = sum(balance x oracle price, computed on-chain", ACC, 27),
    ("- Every trade emits an auditable event", ACC, 27),
], "The agent can only trade through the AgentVault contract. The vault enforces the cap, the breaker, whitelists, and a kill switch. Equity is computed on-chain, and every trade is auditable.")

slide(4, "Live demo — the cap holds", [
    ("Step 1: buy mWETH with 20,000 mUSDT (inside 25% cap)", FG, 27),
    ("  [OK]  tx 0x49a9a790…", ACC, 24),
    ("Step 2: try 30,000 mUSDT entry (over cap)", FG, 27),
    ("  [REVERTED] by vault — PositionTooLarge", BAD, 24),
    ("The agent cannot over-size, even if it wants to.", MUT, 26),
], "On HSK Chain testnet, the agent buys inside its cap — fine. It tries a 30,000 entry — the vault reverts it. The agent cannot over-size, even if it wants to.")

slide(5, "Live demo — the breaker trips", [
    ("Step 3: price crashes $3,000 -> $1,200 (-60%)", FG, 27),
    ("  breakerTripped = true", WARN, 24),
    ("Step 4: new entry while tripped", FG, 27),
    ("  [REVERTED] — BreakerActive", BAD, 24),
    ("Step 5: exit full position during breaker", FG, 27),
    ("  [OK]  tx 0x78391f0c…  (exits always allowed)", ACC, 24),
    ("Step 6: owner resets breaker  [OK]", FG, 27),
], "The price crashes 60%. The vault trips the breaker: new entries are blocked at the contract level, but exits stay open so the agent can always de-risk. Only the owner can reset.")

slide(6, "Verifiable. Next: mainnet.", [
    ("Live dashboard reads equity, breaker state and parameters", FG, 27),
    ("straight from HSK Chain testnet RPC.", FG, 27),
    ("Roadmap: HSKSwap pools · production price feed ·", MUT, 26),
    ("separate cold owner / hot agent wallets · mainnet deploy.", MUT, 26),
    ("Let the agent be smart. Let the contract be strict.", ACC, 30),
], "Everything is verifiable on-chain, live from the HSK testnet RPC. Next: HSKSwap pools, a production price feed, and mainnet deployment. GuardAgent — let the agent be smart; let the contract be strict.")
