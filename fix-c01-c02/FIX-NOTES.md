# C-01 / C-02 修复说明（2026-12-01，agy claude-opus-5-5-high 产出，本地 forge 验收）

## C-01 修复
- 删除 `executeTrade` 的 `bool isExit` 参数；新增 `address public immutable quoteToken`（constructor 第 3 参数，零地址 revert `ZeroAddress()`）。
- 合约内计算 `bool isExit = (tokenOut == quoteToken && tokenIn != quoteToken)`（src/AgentVault.sol L211）；熔断与仓位上限检查仍只在 `!isExit` 时执行，逻辑不变。
- `TradeExecuted` 事件签名不变（emit 合约计算的 isExit）。

## C-02 修复
- 新增 `maxSlippageBps`（默认 100=1%）、`maxTradeLossBps`（默认 200=2%），owner 可调 `setTradeLimits()`（带 `TradeLimitsUpdated` 事件；>10_000 revert `InvalidLimits()`，为 agy 额外加的范围检查）。
- 滑点下限：`expectedOut = amountIn * price(tokenIn) / price(tokenOut)`，强制 `minAmountOut >= expectedOut * (10_000 - maxSlippageBps) / 10_000`，否则 revert `SlippageTooHigh`（L242–246）。
- 余额差额校验：swap 前后记录 tokenIn/tokenOut 余额，`received < minAmountOut` revert `InsufficientReceived`，`spent > amountIn` revert `Overspent`；返回实际 received，不信 router 返回值（L251–272）。agy 额外在 swap 后清零残留授权（`approve(router, 0)`，顺带覆盖报告 M-06 的一部分）。
- 交易后损失检查：`equityAfter < equityBefore * (10_000 - maxTradeLossBps) / 10_000` revert `TradeLossExceeded`，检查通过后才 `reportEquity()` 并 emit（L274–278）。
- 附带：`tokenIn == tokenOut` revert `SameToken()`（差额校验正确性所需，顺带关掉报告 I-03）。
- 报告 C-02 第 4 条「exit 单笔上限」本轮未做：滑点下限+交易后损失上限已约束单笔 exit 的最大损失，硬性 exit 额度上限会卡住 >上限仓位的全量退出、与演示流程冲突，留待 Yang 定。

## 测试（VM 本地 forge，Solc 0.8.37）
13 过 0 挂：原 7 项（签名适配后同场景回归）+ 新增 6 项：
- test_forgedExitBlockedByBreaker（伪造 exit 开仓被熔断拦）
- test_zeroMinAmountOutReverts、test_minAmountOutBelowFloorReverts（下限校验，带参数 expectRevert）
- test_exitStillWorksWithFloor（正常开仓+exit 带下限仍通过）
- test_badRouterFillRevertsOnLossCheck（90% 成交触发 TradeLossExceeded）
- test_badRouterUnderfillReverts（80% 成交触发 InsufficientReceived）

## Diff 规模
- AgentVault.sol：200 → 278 行（patch 164 行）
- AgentVault.t.sol：105 → 231 行（patch 240 行）
- Mocks.sol 未改（原样复制）。

## 推送时需连带改的（本轮未动）
- contracts/script/Deploy.s.sol L24：`new AgentVault(deployer, oracle)` 需加第 3 参数 `address(usdt)`（quoteToken）。agent/ 目录与 dashboard 若有 executeTrade 调用（带 isExit 参数）需同步去掉该参数并按新下限传 minAmountOut —— 推送前需全仓 grep 确认。

## H-01（未修，待确认）
合约仍假设所有代币 18 位小数（computeEquity 与 expectedOut 均按 1e18 刻度）。演示代币 MockERC20 为 18 位无碍；若演示/上主网要用真实 6 位 USDT/USDC，必须先修 H-01（setTokenAllowed 时缓存 decimals 归一化）。HSK 测试网 USDT 位数待确认。

## 状态
未推 GitHub、未提交 BUIDL。原 contracts/ 文件未改动，补丁只在 fix-c01-c02/（含 agy 原始输出 agy-raw-output.txt、两份 .patch）。
