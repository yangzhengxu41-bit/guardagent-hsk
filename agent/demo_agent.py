#!/usr/bin/env python3
"""GuardAgent demo agent: runs a scripted trading scenario against AgentVault
on HSK Chain testnet and records every transaction as evidence.

Scenario:
  1. Agent buys mWETH with 10k mUSDT (inside the 25% position cap)
  2. Agent tries a 30k entry -> vault reverts (PositionTooLarge)
  3. Oracle price crashes 60% -> reportEquity trips the drawdown breaker
  4. Agent tries a new entry -> vault reverts (BreakerActive)
  5. Agent exits the full position (allowed while breaker is tripped)
  6. Owner resets the breaker
"""
import json, subprocess, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
CAST = str(pathlib.Path.home() / ".foundry/bin/cast")
RPC = "https://testnet.hsk.xyz"

def load_key():
    for line in (ROOT / "keys/testnet-wallet.txt").read_text().splitlines():
        if line.startswith("private_key="):
            return line.split("=", 1)[1].strip()
    raise SystemExit("key not found")

def cast(*args, expect_fail=False):
    cmd = [CAST, *args, "--rpc-url", RPC]
    r = subprocess.run(cmd, capture_output=True, text=True)
    out = (r.stdout + r.stderr).strip()
    if r.returncode != 0 and not expect_fail:
        print(f"CAST FAILED: {cmd[1]} {cmd[2] if len(cmd)>2 else ''}\n{out}")
    return r.returncode, out

def send(pk, to, sig, *args, expect_fail=False):
    rc, out = cast("send", to, sig, *args, "--private-key", pk, "--json", expect_fail=expect_fail)
    tx = None
    try:
        tx = json.loads(out).get("transactionHash")
    except Exception:
        pass
    return rc, tx, out

def call(to, sig, *args):
    rc, out = cast("call", to, sig, *args)
    return out.split()[0] if out else ""

def min_out(oracle, token_in, token_out, amount_in):
    """C-02: vault enforces minAmountOut >= 99% of oracle-expected output.
    Mirror the contract: expected = amountIn * price(in) / price(out);
    pass 99.5% of expected (same convention as the Foundry tests)."""
    p_in = int(call(oracle, "getPrice(address)(uint256)", token_in))
    p_out = int(call(oracle, "getPrice(address)(uint256)", token_out))
    expected = amount_in * p_in // p_out
    return str(expected * 995 // 1000)

def main():
    pk = load_key()
    d = json.loads((ROOT / "deployments.json").read_text())
    vault, router, usdt, weth, oracle = d["VAULT"], d["ROUTER"], d["USDT"], d["WETH"], d["ORACLE"]
    log = []
    def note(s):
        print(s); log.append(s)

    note(f"# GuardAgent demo evidence (HSK Chain testnet, chain 133)")
    note(f"Vault: {vault}\nRouter: {router}\nmUSDT: {usdt}\nmWETH: {weth}\nOracle: {oracle}\n")

    eq = call(vault, "computeEquity()(uint256)")
    note(f"Initial equity (quote units): {eq}")

    note("\n## Step 1: agent buys mWETH with 20,000 mUSDT (inside 25% cap)")
    rc, tx, _ = send(pk, vault, "executeTrade(address,address,address,uint256,uint256)",
                     router, usdt, weth, str(20_000 * 10**18), min_out(oracle, usdt, weth, 20_000 * 10**18))
    note(f"result: {'OK' if rc == 0 else 'FAILED'} tx={tx}")

    note("\n## Step 2: agent tries 30,000 mUSDT entry (over cap, must revert)")
    rc, tx, out = send(pk, vault, "executeTrade(address,address,address,uint256,uint256)",
                       router, usdt, weth, str(30_000 * 10**18), min_out(oracle, usdt, weth, 30_000 * 10**18), expect_fail=True)
    note(f"result: {'REVERTED as designed' if rc != 0 else 'UNEXPECTED SUCCESS'}")
    note(f"revert detail: {out[:300]}")

    note("\n## Step 3: oracle crashes mWETH price $3,000 -> $1,200 (-60%)")
    rc, tx, _ = send(pk, oracle, "setPrice(address,uint256)", weth, str(1200 * 10**18))
    note(f"setPrice tx={tx}")
    rc, tx, _ = send(pk, vault, "reportEquity()")
    note(f"reportEquity tx={tx}")
    tripped = call(vault, "breakerTripped()(bool)")
    note(f"breakerTripped = {tripped}")

    note("\n## Step 4: agent tries new entry while breaker tripped (must revert)")
    rc, tx, out = send(pk, vault, "executeTrade(address,address,address,uint256,uint256)",
                       router, usdt, weth, str(1_000 * 10**18), min_out(oracle, usdt, weth, 1_000 * 10**18), expect_fail=True)
    note(f"result: {'REVERTED as designed' if rc != 0 else 'UNEXPECTED SUCCESS'}")

    note("\n## Step 5: agent exits full mWETH position (allowed during breaker)")
    agent_addr = call(vault, "agent()(address)")
    weth_bal = call(weth, "balanceOf(address)(uint256)", vault)
    note(f"vault mWETH balance: {weth_bal}")
    rc, tx, _ = send(pk, vault, "executeTrade(address,address,address,uint256,uint256)",
                     router, weth, usdt, weth_bal, min_out(oracle, weth, usdt, int(weth_bal)))
    note(f"result: {'OK' if rc == 0 else 'FAILED'} tx={tx}")

    note("\n## Step 6: owner resets breaker")
    rc, tx, _ = send(pk, vault, "resetBreaker()")
    note(f"resetBreaker tx={tx}")
    note(f"breakerTripped = {call(vault, 'breakerTripped()(bool)')}")
    note(f"final equity: {call(vault, 'computeEquity()(uint256)')}")

    (ROOT / "demo-evidence.md").write_text("\n".join(log) + "\n")
    print("\nEvidence written to demo-evidence.md")

if __name__ == "__main__":
    main()
