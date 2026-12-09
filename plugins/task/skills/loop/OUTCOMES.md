# 非 DONE 结果、回滚、衍生任务（loop 调度员：C2 / C3 时 Read）

上级规则在 `SKILL.md`；`$SK`、`current` 字段、「通知需求方」同那里。

## 1. 其他结果（C2：`RESULT` 不是 `DONE`）

| RESULT | 处理 |
|--------|------|
| `NEEDS_DECISION` | 结论 `待决策`，`DECISION` 原文写进待决策表 |
| `BLOCKED` | 结论 `阻塞`，依赖列写原因；需人工操作的在「人工阻塞事项」开 `H-NNN` |
| `BASELINE_RED` | 结论 `阻塞`（基线红：用例名）；把「修复基线 <用例>」按 §3 录入：P3 只录不做；不受层级上限约束，但仍要查重，命中已有条目时用那条的 ID。本任务的依赖列写这个 ID。然后挂待决策「基线红：<用例>，修复任务 T-x 是否提级」，按「通知需求方」发通知（去重键 `BASELINE:T-x`）。**不计 noprog**：同一个红基线连续卡住几个任务，原因只有一个，等需求方拍板即可，不该因此停机 |
| `FAILED` / 超时 / 停滞 / 无报告 | **先分辨是不是基础设施中断**：worker 以 API 错误 / 连接重置 / 限流等 `failureReason` 停下且没交报告 → 不算任务失败：核对 `<start>..HEAD` 与遗留文件后，删掉 current 的 `nudged` / `watch_ok` 行，`resume_n` 加 1；加完 ≤ 2 → 用 SendMessage 让同一个 worker 从断点续做（同一 nonce），`phase` 保持 `running`；加完 ≥ 3（第 3 次仍中断）才按 FAILED 处理。其余情况见 §2「回滚」。备注追加「自动失败×N：原因」；N≥2 → `阻塞`，否则回 `待开始`（下次派发带上失败原因）。noprog+1 |
| `GATE_PENDING_REVIEW` | worker 派不了子 agent：写 `phase=review_pending` 和 `report_seen=$(grep -c "NONCE: <nonce>" <output>)`（旧报告还在 output 里，心跳只认之后的新报告），你**前台**派 `code-reviewer`（prompt 按 `${CLAUDE_PLUGIN_ROOT}/shared/REVIEW.md`「给审查者的要求」写；没有该 agent 时用 `general-purpose` 子 agent 做只读审查；前台等它返回，结果才不会因上下文清理丢失）审 `<start>..HEAD`，把发现用 SendMessage 发给 `worker-T-0NN`，让它按 /task:auto Step 4 第 2 步继续并重新返回报告（同一 nonce）。结束回合等通知 |

## 2. 回滚（只在 FAILED 类结论时）

1. 核对提交归属与遗留：`bash $SK/accept_checks.sh .claude/auto/current '<报告 COMMITS；没有报告写 —>'`。`ATTRIB FOREIGN`（区间里有任何不属于本任务的提交）→ **不回滚**，挂待决策，转 E。这里只看 `ATTRIB` 与 `LEFTOVER`，其余结论行（`DEF`、`WEAKEN`、`RISK` 等）忽略。
2. `LEFTOVER` 列出的 worker 遗留未提交文件，挂待决策「失败任务的遗留文件：<列表>，请决定去留」——**不自动删**。
3. `git update-ref refs/auto-failed/T-0NN-<N> HEAD`，然后 `git reset --keep <start>`。`--keep` 报错就停手，转 E 并报告原样错误。两步都成功后 `run.log` 追加 `<时间> | T-0NN | ROLLBACK | refs/auto-failed/T-0NN-<N>`（面板据此算回滚率；没回滚的不写）。

## 3. 衍生任务（C3：报告 `DERIVED` 不是 `—` 时；来自 `DERIVED`，由你录入，不是 worker）

- 层级 = 父任务备注里的「衍生层级」+1（无则父为 0）。**层级 > 2 不录**，只在简报里提一句。
- 每个父任务最多录 3 条；先和 backlog 查重（同文件 + 同类问题），重复的追加到已有条目备注。
- **优先级一律 P3**，备注「AI 衍生 P3，只录不做」：不排队、不派发。需求方想做时自己改优先级、删掉这句就行。worker 建议的优先级忽略。
- **唯一例外：审查判定的 High / Critical 安全问题**。条件是条目的 `级别` 为 `安全 High` 或 `安全 Critical`，`来源` 是某条审查发现的编号（如 `security-analyst H2`、`review C1`），**并且**条目带了 `审查原文`，原文里写明了这个级别、问题也属于安全类。三条有一条对不上，就按 P3 录，并在简报里说明为什么不按例外处理。这类任务正常排队，优先级取 worker 建议，但不得高于父任务；备注加「安全衍生（High|Critical），排队」。没有审查编号的（worker 自己评的、同类缺陷推断出来的）一律按 P3 录。
- 备注写「来源：衍生自 T-0NN（第 N 层）；衍生层级：N；验收：…」。状态 `待开始`。
