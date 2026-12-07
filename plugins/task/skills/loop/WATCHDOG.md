# 看门狗：worker 还在推进吗（loop 调度员：心跳 `ACT watchdog*` 时 Read）

上级规则在 `SKILL.md`；`$SK`、`current` 字段同那里。

进程活着不等于有进展：worker 可能卡在一个挂起的命令上，也可能反复试同一个修法。每次心跳由 `tick.sh` 跑 `bash $SK/worker_progress.sh .claude/auto/current`（只看文件时间戳，不读 transcript）：

| 输出 | 含义 |
|------|------|
| `OK …` | output 在增长、工作区在变 |
| `IDLE …` | output ≥ 30 分钟没写入：卡在某一步或已挂 |
| `SPIN …` | output 在写，但工作区 ≥ 60 分钟没变（无新提交、无文件改动）：可能原地打转 |
| 退出码 2 | current 字段坏了 |

不用你动手的情况 `tick.sh` 已经处理掉，输出 `NOOP`：`OK`（并删掉 `nudged` / `watch_ok` 行，下次停滞重新计数）、current 有 `watch_ok` 且距今 < 60 分钟（上次已判定为正常的长步骤）、已有 `nudged` 但距今不足宽限时间（backlog 的 `watchdogGrace`，缺省 40 分钟）、检测失败已记过。走到这里只有三种：

- **`ACT watchdog`**（`IDLE` / `SPIN`，还没催促过）→ 跑 `bash $SK/worker_progress.sh --recent <output>`（摘出最近 15 条动作，**不要直接 tail / Read output**，那是整份 JSONL transcript），判断：
  - 正常的长步骤（例如测试套件在跑、读大文件、子 agent 审查中）→ current 写 `watch_ok=<now>`，静默。
  - 在重复同一类工具调用 / 同一个报错，或在做与任务无关的事 → SendMessage 给 `worker-T-0NN`：「看门狗：你已 <out/tree 分钟> 没有实质进展，最近在 <一句话概括>。换个思路；若确实做不下去，按 /task:auto 返回 `BLOCKED` 或 `NEEDS_DECISION` 报告（同一口令）。」current 写 `nudged=<now>`。
  - 两种情况都在 `run.log` 追加 `<时间> | T-0NN | WATCHDOG | <脚本输出> | <正常/已催促>`。
- **`ACT watchdog-stop`**（已催促，距今 ≥ 宽限时间仍是 `IDLE` / `SPIN`）→ TaskStop 该 worker，按 `FAILED（停滞：<脚本输出>）` 进 C。
- **`ACT watchdog-error`**（退出码 2）→ `run.log` 追加 `<时间> | T-0NN | WATCHDOG | 检测失败：<原因> | 等超时兜底`，`<原因>` 原样照抄 tick.sh 输出里「检测失败：」之后的内容（tick.sh 靠这行判断同一任务同一原因已记过，只记一次）。然后静默，等硬超时兜底（backlog 的 `workerTimeout`，缺省 3 小时）。

两个时限在 backlog 头部配置，单位分钟、1–1440 的整数：`**watchdogGrace：** 40`、`**workerTimeout：** 180`。缺行或写法不认（字母、0、小数、`2h`、「3 小时」等）一律按缺省；只认 backlog 第一条 `---` 之前的头部，同一个键写了多行取第一行。`bash $SK/worker_progress.sh --limits` 输出当前生效的秒数，不认的键列在 `bad=`。两个时限都在到期后的下一次心跳才生效（心跳每 20 分钟一次），所以实际会晚到最多 20 分钟。
