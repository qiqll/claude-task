# 恢复与补齐（loop 调度员：A2 / A3 时 Read）

上级规则在 `SKILL.md`；`$SK`、`current` 字段、phase 状态机的含义同那里。

## 1. 恢复现场（A2，必须在任何 commit 之前）

- current 不存在 → 跳过。
- `phase=accepted` → 验收结论已定只差落盘：按 C4 补完（backlog 已含结论就只删 current、`.claude/auto/report`、`.claude/auto/checks` + 写 run.log；结论是 `已完成` 时「已含」按 VERIFY §4 末尾判定）。
- `phase=halted` → 上次被叫停：向需求方复述断点与半成品文件清单，问是继续这个任务还是放回队列。**不回滚**。继续 = 保留 current 的 `start_sha` / `dirty` / `def_hash` / `halt_note`（验收区间要含叫停前的提交），换新 `nonce=$(openssl rand -hex 4)`，`started` 改为现在，删掉 `output` / `nudged` / `watch_ok` 行，`phase=running`，按 B7 派发（prompt 带断点说明）。**不要沿用旧 nonce**：钩子会当重复派发拦下。
- `phase=accepting` → 上次验收没做完：先把 phase 改回 `running`（C0 才放行），再按下一条处理。若 `run.log` 里本次 DISPATCH 之后已有本任务的 `ROLLBACK` 行、HEAD 等于 `start_sha`，说明回滚已做完：直接按 FAILED 落盘，不要再回滚。
- `phase=running` 且 current **没有 `output=` 行** → 看 `.claude/auto/dispatched`（插件钩子在派出成功后写）：`nonce=` 等于 current 的 → 已派出，把它的 `agent=` / `output=` 抄进 current，按下一条处理；不等于 → 没派出去（Agent 调用被拒 / 中断）：`started` 改为现在，用**同一 nonce** 按 B7 重派。不算失败、不计 noprog、不回滚。
- `phase=running`/`review_pending` → 若该 worker 在本会话仍在运行（ListAgents 能看到且 busy），等它；否则在 output 文件里找本 nonce 的报告（`grep -c "NONCE: <nonce>" <output>`，提取方式同 C 第 1 步「取报告」），有就进 C，没有就按 `FAILED（中断）` 进 C。
- backlog 里有 `进行中` 但没有 current → 改回 `待开始`，备注追加「自动循环接管」。

## 2. 补齐基础设施（A3，缺什么补什么，单独 commit）

- `mkdir -p .claude/inbox/.merged .claude/auto`；`git check-ignore -q .claude/inbox/x && git check-ignore -q .claude/auto/x` 不成立 → 向 `.gitignore` 追加两行，commit `chore: 忽略自动循环运行目录`。
- backlog 若没有「待决策」章节 / 状态，按 §3 模板补，commit。

## 3. 待决策章节模板

```markdown
## 待决策

> 自动循环遇到需要你拍板的问题时挂在这里，然后跳去做别的任务。回答方式：在调度会话里直接说「T-0NN 选 A」，或终端 `qtask -d T-0NN "选 A，理由…"`（需先按 README 安装 qtask）。你答复后任务自动回到排队。

| 任务 | 问题 | 选项（推荐在前） | 挂起时间 |
|------|------|-----------------|---------|
| — | 暂无 | | |
```

状态机表补一行：`| 待决策 | 自动循环遇到需你拍板的问题，已挂到「待决策」表，答复后回到待开始 | AI |`
