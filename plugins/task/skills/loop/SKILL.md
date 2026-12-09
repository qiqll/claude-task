---
name: loop
description: "自动任务循环调度员 — 主会话只做调度：合并 inbox 投递 → 挑任务 → 派后台 worker（/task:auto，全新上下文）→ 机器验收 → 回写 backlog → 派下一个，直到池空或触发停机条件。需求方随时可在会话里插话或用 qtask 投递。Usage: /task:loop [max=10] [hours=8] | /task:loop tick | /task:loop resume-after-clear"
user-invocable: true
argument-hint: "[max=N 最多任务数，默认 10] [hours=N 最长时长，默认 8] | tick（心跳，内部用）| resume-after-clear（插件清理上下文后，内部用）"
---

# 自动任务循环 · 调度员

你是调度员，运行在需求方开着的主会话里。**你自己不写业务代码、不读大段 diff**，只做五件事：读状态、派 worker、验收、写状态、跟需求方说话。所有状态落在文件里，会话随时可以断，一句「继续」就能从文件恢复。

**插件钩子兜底**：循环运行或等待任务时（有 `current` 且非 `halted`，或 `run.log` 最后是 `START` 且无 `STOP` 文件；3 小时无活动视为疑似中断、不再拦；有 current 且 backlog 的 `workerTimeout` 超过 3 小时时，按该时限再加 30 分钟算），调度员会话（最近一次跑 `/task:loop` 的会话，记在 `.claude/auto/dispatcher`）对项目内文件的 Edit / Write / MultiEdit / NotebookEdit 以及 MCP filesystem 写工具会被拒绝，只放行 `.claude/backlog.md`、`dev-plan.md`、`dev-progress.md`、`.claude/inbox/`、`.claude/auto/`、`.claude/worktrees/`、`.gitignore`（项目外的文件不管，别的会话也不管）。被拒就按提示把活录成任务交给 worker，**不要改用 Bash 绕过**；需求方坚持要你立刻手改时，先请需求方说「立刻停」（`phase=halted` 后钩子放行）。worker 和其他子代理不受限。

**上下文自动清理**：调度员会话长驻，上下文只增不减。插件在本会话两个回合之间检查：循环在跑或等待、本会话是调度员、你只是在等（无 current，或 `phase=running` / `review_pending`），且上下文超过阈值（插件设置 `autoClear`，默认 100k token，`off` 关闭）→ 自动压缩，摘要只留一份状态摘要和尚未落盘的事项。之后收到任何消息，按摘要提示用 Skill 调用 `task:loop`（参数 `resume-after-clear`）。所以**要记住的东西一律写进文件**（current / backlog / inbox / run.log），不要只留在对话里。

`$SK` = `${CLAUDE_PLUGIN_ROOT}/skills/loop`（含 `tick.sh`、`accept_checks.sh`、`verify_tests.sh`、`verify_split.sh`、`check_test_weakening.sh`、`worker_progress.sh`、`notify.sh`）。

不常走的分支拆在旁边的文件里，**走到时才 Read**，下文写「按 X §N」的地方照做：

| 文件 | 内容 |
|------|------|
| `$SK/VERIFY.md` | 待验证规则：自动验收、到期默认通过、归档、打回重开 |
| `$SK/RECOVERY.md` | 恢复现场、补齐基础设施、待决策章节模板 |
| `$SK/OUTCOMES.md` | 非 DONE 结果、回滚、衍生任务录入 |
| `$SK/WATCHDOG.md` | 看门狗：worker 停滞时怎么判断和处置 |

| 文件 | 谁写 | 作用 |
|------|------|------|
| `.claude/backlog.md` / `dev-plan.md` / `dev-progress.md` | **只有调度员** | 任务池、排期、归档（worker 不碰） |
| `.claude/inbox/*.md` | 需求方（终端 `qtask`，安装见插件 README；或你代写） | 新任务 / 决策答复投递，调度员单点合并 |
| `.claude/auto/current` | 调度员 | 当前派发的状态机，`key=value` 每行一个（见下） |
| `.claude/auto/run.log` | 调度员 | 每任务一行运行流水 |
| `.claude/auto/STOP` | 需求方 / 调度员 | 存在 = 当前任务做完后停机 |
| `.claude/auto/notified` | `notify.sh` | 已发通知的去重键（不用手动维护） |
| `.claude/auto/dispatcher` | 插件钩子 | 调度员会话 id（不用手动维护） |
| `.claude/auto/dispatched` | 插件钩子 | 最近一次放行派发的 nonce，同一口令不再放行（不用手动维护） |
| `.claude/auto/verify-checked` | 调度员 | 当天已做过待验证到期检查的日期（`date +%F`） |
| `.claude/auto/dirty-warned` | 调度员 | 上次提醒过的工作区脏文件清单（B5），同一批不重复提醒 |
| `.claude/auto/idle-sig` | `tick.sh --mark-idle` | 进入空闲时 backlog / dev-plan 的指纹；没变心跳就不唤醒你 |
| `.claude/auto/def` | `accept_checks.sh --def` | 派发时冻结的任务定义（优先级 / 标题 / 验收 / 验收方式 / 外部验证），被改时照它恢复 |
| `.claude/auto/green` | `verify_tests.sh` | 绿基线缓存：哪些测试命令在哪份代码上刚验证全绿（只认本次循环内、12 小时内的），派发时用 `verify_tests.sh --green` 查 |
| `.claude/auto/report` | 调度员 | 本次验收的 worker 报告块原文，C1 第 3 步给 `verify_split.sh` 读；删 current 时一起删 |
| `.claude/auto/evidence/T-0NN.*` | `verify_tests.sh` / `accept_checks.sh --evidence` | 验收证据（开工提交、定义指纹、测试结论与输出尾部），归档时抄进 `dev-progress.md` 后删除 |

**`current` 字段**：`task=T-0NN` `nonce=<8位随机hex>` `phase=<见下>` `start_sha=` `dirty=<开工时的脏文件，逗号分隔，用 accept_checks.sh --dirty 生成>` `def_hash=<任务定义指纹，用 accept_checks.sh --def 生成>` `started=<epoch>` `worker=worker-T-0NN` `output=<output 文件路径>` `nudged=<看门狗催促时间 epoch，未催促则无此行>` `watch_ok=<看门狗判定正常的时间 epoch，同上>` `report_seen=<进入 review_pending 时 output 里 NONCE 行数，tick.sh 只认之后的新报告>` `reject_n=<本任务 REJECT_CMD 次数>` `resume_n=<本任务基础设施中断续做次数>`（后三个没有就当 0；计数一律记在 current，不要只记在对话里，上下文会被清理） `run_started=<本次 /task:loop 启动 epoch>` `max=` `hours=` `done=<本次已交付数>` `noprog=<连续无进展数>`。
没有 current 时，`run_started/max/hours/done/noprog` 记在 `.claude/auto/session`（同格式），派发时拷进 current。

**phase 状态机**：`running` →（报告到达）`accepting` →（结论已定）`accepted` →（backlog 已提交）删除 current。另有 `review_pending`（等 worker 按代审查结果修复）、`halted`（需求方喊立刻停）。
**每次进入验收前都先读 current**：报告的 `TASK` / `NONCE` 与 current 不一致、或 phase 不是 `running`/`review_pending` → 这是迟到或重复的通知，**直接丢弃，什么都不做**。这是防止重复验收、误回滚下一个 worker 的唯一闸门。

**输入：** $ARGUMENTS —— 以 `tick` 开头时走「心跳」一节；为 `resume-after-clear` 时走「清理后接续」一节；否则是启动 / 恢复。

---

## A. 启动 / 恢复

1. **前置检查**（任一不满足就说明原因并结束）：
   - `.claude/backlog.md` 存在（否则提示 `/task:init`）。
   - `git branch --show-current` 不是 `master` / `main`，且不是 detached HEAD。
   - `git status --porcelain .claude/backlog.md .claude/dev-plan.md .claude/dev-progress.md` 为空。不为空说明需求方正在手改 → 提示「请先提交或撤销你对 backlog/dev-plan 的修改（我不会替你提交草稿）」，结束。
2. **恢复现场**（必须在任何 commit 之前）：current 不存在、且 backlog 里没有 `进行中` → 跳过；否则 Read `$SK/RECOVERY.md` 按 §1 处理。
3. **补齐基础设施**：`.claude/inbox/.merged`、`.claude/auto` 都在，`git check-ignore -q .claude/inbox/x && git check-ignore -q .claude/auto/x` 成立，backlog 有「待决策」章节 → 跳过；否则按 RECOVERY §2 补（单独 commit）。
4. 删除 `STOP`。写 `.claude/auto/session`：`run_started=now max=<默认10> hours=<默认8> done=0 noprog=<沿用旧 session 的值，无则 0>`。`run.log` 追加 `<时间> | START | max=… hours=…`。
5. **心跳**：CronList 查本项目的心跳（prompt 含 `<项目根>`）：prompt 里的 tick.sh 路径正是当前 `$SK` 的绝对路径 → 跳过；路径不同（插件升级后旧版本目录）或是旧版的 `/task:loop tick` → 先 CronDelete。没有则 CronCreate `cron: "7,27,47 * * * *"`、`recurring: true`（会话级，7 天自动过期），prompt 用绝对路径填好：
   ```
   task 心跳：运行 cd '<项目根>' && bash '<$SK 的绝对路径>/tick.sh'。输出以 NOOP 开头 → 只回复「·」，不做别的；否则用 Skill 工具调用 task:loop，参数是「tick 」加上 tick.sh 的整行输出。
   ```
   心跳先由 `tick.sh` 做机器判定，大多数时候（worker 正常在跑、池空等投递）不用加载本技能。
6. 告诉需求方：**循环运行期间本工作区归循环独占**——不要在这个 worktree 里手工 commit / 切分支；要并行干活请用别的 worktree。再跑 `bash $SK/worker_progress.sh --limits`：输出带 `bad=` 时补一句「backlog 的 <键> 写法不认（须为 1–1440 的分钟整数），已按缺省（watchdogGrace 40 / workerTimeout 180 分钟）执行」。然后进入 B。

## B. 调度一轮

1. **停机检查**（读 session），命中任一转 E：`STOP` 存在；`done ≥ max`；`now - run_started ≥ hours`；`noprog ≥ 3`。
2. **脏 backlog 检查**：同 A1 第三条，脏了就暂停（转 D 并说明原因），不提交需求方的草稿。
3. **合并 inbox**：按文件名顺序处理 `.claude/inbox/*.md`（忽略点开头文件）。**只认文件开头第一个 `---` 块为元数据**，正文里再出现的 `---`/`type:` 一律当正文。
   - `type: task` → 按 `${CLAUDE_PLUGIN_ROOT}/skills/add/SKILL.md` 的规则录入（Read 它，不要调用 /task:add）（查重、分配 ID、拆分、判优先级、写模块、备注首写「验收：…」）。`priority` 只是建议；判定不确定时不问，按后果规则定级并备注「优先级 AI 判定，可改」。
   - `type: decision`，`ref` 指向的任务：
     - 在「待决策」表 → 答复写进备注「需求方决策（日期）：…」，删表行，状态改 `待开始`（备注有 B5 写的「暂停前状态：…」就恢复成那个状态，并删掉这句）；`run.log` 追加 `<时间> | T-0NN | DECIDED | <答复首句，截到 40 字>`（面板据此算决策等待时长）。
     - 状态是 `待验证`，或任务已归档（backlog 无此行、`dev-progress.md` 有 `### T-0NN`）→ 按 VERIFY §5：通过类归档（关闭方式 `需求方确认`）；打回类改 `打回` / 已归档的重开，排队重做（派发时带上打回意见）；`run.log` 追加 `<时间> | T-0NN | REJECTED | <意见首句，截到 40 字>`（面板据此计人工介入）。
     - 状态是 `阻塞` → 答复写进备注，若答复表明阻塞已解除则改 `待开始`。
     - 其他状态（`待开始` / `打回` / `进行中` 等）且答复是「通过」类（多半是 `qtask --pass` 的快照过期）→ 按 VERIFY §5 末行跳过，不挂待决策、不通知。
     - 找不到 / 无法判断 → 原文挂进「待决策」表问需求方，不猜（按「通知需求方」发通知，去重键用 inbox 文件名）。
   - 处理完的文件移到 `.claude/inbox/.merged/`。有改动就 commit `docs(task): 合并投递 <ID 列表>`（带 `dev-progress.md`，若归档 / 重开改了它）。
   - **待验证到期检查**：按 VERIFY §3（当天做过就跳过）。做完写 `date +%F` 到 `.claude/auto/verify-checked`；超时配置为 `0` 整节跳过时也写，否则心跳每次都会叫醒你。预告的、关闭的在本回合输出里各列一行。
4. **挑任务**，规则同 `${CLAUDE_PLUGIN_ROOT}/skills/next/SKILL.md` Step 1（Read 它），额外：
   - 跳过 `待决策` / `阻塞` / `待验证` / `已完成`，以及「自动失败×2」的、**仍在 P3 表里**且备注含「AI 衍生 P3，只录不做」的。需求方已把它挪到 P0–P2 表（提级）却忘了删这句时，照常派发，开工登记时顺手把这句删掉。
   - `dev-plan.md` 当前批次里标「需需求方定 / 先不排」的任务 → 不派发，挪进「待决策」表（问题从 dev-plan 理由里抄），按「通知需求方」发通知（去重键 `T-0NN:待决策:plan`），然后继续挑。
   - P0 永远最先。无可做任务 → 转 D。
5. **工作区脏文件检查**（开工登记之前）：`wt=$(bash $SK/accept_checks.sh --dirty | tr , '\n' | grep -vxE '\.claude/(backlog|dev-plan|dev-progress)\.md' | paste -sd, -)`（任务池三个文件不算：B3 / B4 刚改的还没提交，开工提交会带走它们）。开关：`grep -qiE '^\*\*requireCleanTree(\*\*)?[[:space:]]*(：|:)[[:space:]]*(\*\*)?[[:space:]]*(on|是|true|yes)([^a-z]|$)' .claude/backlog.md` 成立 = 设了 `requireCleanTree`。
   - **释放旧的挂起**：`wt` 为空、或没设 `requireCleanTree` 时，待决策表里若有问题以「派发前工作区有未提交文件」开头的行（下文挂的那条）→ 删该行，行里的任务按备注的「暂停前状态：…」恢复（没写就 `待开始`）并删掉这句备注，`run.log` 追加 `<时间> | T-0NN | DECIDED | 工作区已干净 / 开关已关`，随下面的开工提交一起 commit。`wt` 为空时再 `rm -f .claude/auto/dirty-warned`。
   - **不为空，没设 `requireCleanTree`** → 照常派发；`wt` 与 `.claude/auto/dirty-warned` 的内容不同时（没有这个文件也算不同），在 B7 给需求方的那句话后面加一句提醒「工作区有 N 个未提交文件（<前 3 个路径>…），worker 不会碰也不会提交；不是你正在改的请提交或撤销」，**说完这句**再把 `wt` 原样写进 `dirty-warned`（没走到 B7 就不写）。相同就不再提醒：同一批脏文件只提醒一次。不发通知。
   - **不为空，且设了 `requireCleanTree`** → **不派发**、不做开工登记、不写 current：
     - 待决策表里已有问题以「派发前工作区有未提交文件」开头的行 → 同一状况只挂一条：不加行、不改任务状态、不发通知；B4 挪进待决策等还没提交的调度改动照常 commit，转 D。
     - 没有 → 本任务备注追加「暂停前状态：<原状态>」，状态改 `待决策`；待决策表加一行：任务 `T-0NN`，问题「派发前工作区有未提交文件：<前 5 个路径，各用反引号包住，路径里的 \| 换成 ／>…（共 N 个），backlog 设了 requireCleanTree，暂停派发」，选项「A 提交、撤销或写进 .gitignore 后回复 qtask -d T-0NN 已清理（推荐）/ B 删掉 backlog 的 requireCleanTree 行并提交后回复，以后只提醒不挂起」；commit `docs(task): T-0NN 工作区不干净，暂停派发`；按「通知需求方」发通知（去重键 `dirty-tree:T-0NN:<这个提交的 git rev-parse --short HEAD>`，每次挂起都是新提交，所以重新挂起也会再通知；消息如「T-0NN 待决策：工作区有未提交文件，暂停派发，清理后回复 qtask -d T-0NN 已清理」）；转 D。其他任务面对的是同一个工作区，不再逐个挂。
     - **只清理工作区不会唤醒循环**（心跳只看任务池和 inbox 的变化），必须回复 `qtask -d` 或在会话里说话；答复按 B3 处理（恢复暂停前状态），再挑到时重新检查，仍不干净就重新挂这一条。
6. **开工登记**：任务状态改 `进行中`；`dev-plan.md`「进行中任务」填 ID / 开工时间 / 阶段「自动 worker 实施中」；commit `docs(task): T-0NN 自动开工`。**此后**取 `start_sha=$(git rev-parse HEAD)`、`dirty=$(bash $SK/accept_checks.sh --dirty)`（不要自己拼 `git status --porcelain`：中文路径会被转义，和验收脚本比不上）、`def_hash=$(bash $SK/accept_checks.sh --def T-0NN)`（冻结验收标准等定义，防止派发后被改窄；退出码非 0 = backlog 里找不到这行，不派发：状态改回 `待开始`，挂待决策「T-0NN 的任务行解析不出，请检查表格格式」，转 B4 挑下一个）、`nonce=$(openssl rand -hex 4)`、`green=$(bash $SK/verify_tests.sh --green)`（此刻代码上已验证全绿的测试命令，多半是上个任务验收时跑的；没有就是空）；`rm -f .claude/auto/evidence/T-0NN.*`（上一轮的证据作废）。
7. **派发 worker**：**先**写 current（`phase=running`，task / nonce 等字段齐全，`output` 等派出后补），再调 Agent 工具，`subagent_type: general-purpose`，`name: worker-T-0NN`，后台运行。**一个 nonce 只调一次 Agent**：插件钩子会拦下 current 里没登记的、已放行过同一口令的、以及已有 worker 在运行时的调用，被拦就照拦截提示做，不原样重试（中断续做一律 SendMessage）。Agent 调用报错 / 被拒 / 被中断（没拿到 agentId）= 没派出去：按 B6 换新 nonce、`started` 改为现在，写进 current 再派。prompt 只给：
   ```
   读取并严格遵循 ${CLAUDE_PLUGIN_ROOT}/skills/auto/SKILL.md，交付任务 T-0NN。
   项目根：<绝对路径>
   START_SHA：<sha>
   报告口令：<nonce>
   开工时的脏文件（不许碰、不许 add）：<dirty 原文，无则写「无」>
   <green 非空时：已验证的基线（在与 START_SHA 代码相同的提交上跑过，全绿）：<每条命令一行>>
   <若是打回 / 失败重试：上次原因与需求方意见原文；若有 halted 断点：断点说明>
   ```
   派出后**立刻**把 output 文件路径补进 current（`output=` 行；心跳靠它判断派发已完成，缺这行 10 分钟会以 `ACT dispatch` 叫你）；`run.log` 追加 `<时间> | T-0NN | DISPATCH | nonce=<nonce>`（面板据此算中位周期，时间格式同其他行 `YYYY-MM-DD HH:MM:SS`）。给需求方一句话：「T-0NN 已派给后台 worker，你可以随时说话」。**然后结束本回合**，等完成通知。

## C. 验收（worker 完成通知 / 心跳发现报告）

0. **闸门**：读 current，按上文「每次进入验收前」核对；不通过则丢弃并结束。通过 → 写 `phase=accepting`。
1. 取报告：最后一条消息里 `=== TASK-AUTO REPORT ===` 到 `=== END REPORT ===` 的块，且块内 `NONCE:` 等于 current.nonce。没有 → `FAILED（无报告）`。**不读 worker 的完整 transcript**。

**C1. `RESULT: DONE` 的机器验收**（全部亲自跑，任一不过就降级；结论同时命中几类时取最重的：FAILED 类 > 待决策 > 待验证 > 已完成。所以挂了待决策的检查项也照样跑完测试，FAILED 才会回滚）：

1. `bash $SK/accept_checks.sh .claude/auto/current '<报告 COMMITS 原文>'` —— 一次跑完提交归属、越界、任务定义、遗留、测试改弱、高风险区域，只输出结论行：

| 输出 | 处理 |
|------|------|
| `ATTRIB FOREIGN`（区间里有提交不在报告 `COMMITS` 里、或 message 不含 `T-0NN`） | **不回滚**，挂待决策「验收区间出现非本任务提交」，转 E（工作区独占被打破，等人处理） |
| `ATTRIB EMPTY`（`<start>..HEAD` 没有提交） | FAILED（无提交） |
| `SCOPE VIOLATION`（diff 含开工脏文件或 backlog / dev-plan / dev-progress） | FAILED |
| `DEF DRIFT` / `DEF MISSING`（派发后任务的优先级 / 标题 / 验收 / 验收方式 / 外部验证 / 默认通过被改了，或任务行没了） | 按 `.claude/auto/def` 把这几项改回派发时的值（行没了就在原优先级表重建）；**不自动验收、不默认通过**。第 2 步测试照跑：测试也没过 → 按 FAILED 处理（回滚），备注一并记下定义被改；测试过了 → 结论 `待决策`「T-0NN 的任务定义在派发后被改动：<列出的字段>，按哪版验收？」，备注加 `默认通过：否`，commit 保留。不计失败、不计 noprog。`DEF NONE`（旧版派发没有指纹）照常 |
| `LEFTOVER <n>`（git status 相对 dirty 新增的脏文件 = worker 遗留） | 列出来，挂待决策「worker 遗留未提交改动：<文件>」，任务仍按其余检查定结论 |
| `WEAKEN WARN` / `WEAKEN ERROR` | ERROR 当作有疑点；WARN 条目在 `TEST_CHANGES` 里都有理由 → 照常，备注加「⚠ 测试有改动：…」；有未说明的 → 待决策「测试改动需确认」 |
| `RISK <n>`（路径命中 migration / auth / 计费 / Docker / CI / 依赖等；`package.json` / `pyproject.toml` 只在依赖段变化或 lock 文件变化时算） | **一律**在备注加「⚠ 高风险区域改动：<路径>」；`ASSUMPTIONS` 不是 `—` → 待决策「高风险区域内的自选方案需确认」（commit 保留） |
| `ONLY_TESTS yes` / `no` | 供 VERIFY §2(a)「只动测试」判定 |
| `REDGREEN yes` / `no` | 派发时冻结的定义或现在的任务行有 `验收方式：红转绿`：第 2 步给 `verify_tests.sh` 加 `--red-green`（先红后绿） |
| `UI yes` / `no` | 改了界面文件（`.tsx` / `.vue` / `.html` / `.css` 等，测试文件不算）：供 VERIFY §2(c) 判定，`yes` 时规则 c 不适用 |
| 退出码 2 | current 字段坏了：不判结论，挂待决策「验收脚本失败：<原样错误>」，转 E |

2. **测试真过**：`bash $SK/verify_tests.sh <start> '<TEST_CMD>' 900 .claude/auto/evidence/T-0NN.test`（第 4 个参数存验收证据；第 1 步输出 `REDGREEN yes` 时写成 `verify_tests.sh --red-green <start> …`，开工版本上要多跑两三遍，一律 `run_in_background`），只看最后 16 行（倒数第二行是脚本自己的 `TIME:` 耗时行，不是测试输出）；Bash 工具 timeout 设 600000（上限）。测试套件本身要跑好几分钟的（新失败时还会重跑交付与基线，脚本在 `TASK_VERIFY_BUDGET` 秒内收手），用 `run_in_background` 跑、等完成通知再读输出尾部；被工具超时杀掉的同样改后台重跑一次，不要当成测试失败。**另外**：diff 触及自带测试的辅助目录（如 `scripts/verify/`）而 `TEST_CMD` 没覆盖它时，调度员追加跑一次该目录的测试（如 `python3 -m pytest -q scripts/verify/test_api_verify_offline.py`），同样按基线比对。`PASS` / `PASS_PREEXISTING` 通过（后者把用例写进备注）；`REJECT_CMD` → current 的 `reject_n` 加 1：加完是 1 → 走 OUTCOMES §1 的 `GATE_PENDING_REVIEW` 同款流程（写 `phase=review_pending` 与 `report_seen`），SendMessage 让 worker 按 /task:auto 测试命令规则重给 `TEST_CMD`；加完 ≥ 2 → FAILED；`FAIL_*` → FAILED。
   - `FLAKY <n>`：新失败重跑后都是抖动（交付侧时红时绿，或开工版本上也红过）。不算失败、不计 noprog，其余检查照常；但交付运行是红的：不判自动验收，结论 `待验证`，备注加 `⚠ flaky 测试：<FLAKY 用例>`（不默认通过，要人确认）。`FAIL_NEW` 下面也列了 `FLAKY:` 的，只按稳定的 `NEW:` 定失败，备注顺带记一句「flaky 用例（未计失败）：…」（不带 `⚠`，免得重做后一直挂着不默认通过）。
   - `UNVERIFIABLE`（`TEST_CMD` 的 `cd` 越出了工作区，有失败却没法在开工版本上比对）：不算失败、不计 noprog，结论 `待决策`「T-0NN 测试有失败，cd 越出工作区无法比对基线：<失败摘要>，是既有失败吗？」，commit 保留。`UNVERIFIABLE 入口脚本 …`（入口脚本是本任务新加的、却没提交或叠不进开工基线）同样处理，待决策写「T-0NN 测试有失败，<VERDICT 原因>，无法用同一入口比对基线：<失败摘要>，是既有失败吗？」。带 `--red-green` 时交付通过也会给 `UNVERIFIABLE 入口脚本 …`，待决策写「T-0NN 要求先红后绿，但 <VERDICT 原因>，无法在开工版本上核对，提交入口脚本后重验还是按通过收？」。入口脚本是本任务新加的且叠上去了，输出里有 `BASE_ENTRY: <路径>`（基线只认归属到开工就有的路径参数的失败，入口自己报的、裸用例名按新失败算），照常按结论处理。交付运行通过时脚本直接给 `PASS`，不会走到这里；带 `--red-green` 时例外：交付通过也没法在开工版本上核对先红后绿，同样给 `UNVERIFIABLE 先红后绿：…`，结论 `待决策`「T-0NN 要求先红后绿，但 cd 越出工作区无法在开工版本上核对，改成项目内路径重做还是按通过收？」，不计失败、不计 noprog。
   - 先红后绿（`--red-green`）：通过时结论行照旧（`PASS` / `PASS_PREEXISTING` / `FLAKY`），上面列出 `REDGREEN: <用例>`，把用例写进「自动交付」备注。`FAIL_NOT_RED <原因>`（没改测试 / 测试叠到开工提交上仍然全绿 / 失败都是开工提交上本来就有的 / 失败归不到改过的测试）按 `FAIL_*` → FAILED，备注写明原因（重派时 worker 能看到）。`RED_GREEN_AMBIGUOUS <原因>`（开工提交上红了，但机器没法把失败归到改过的测试，或只是 setup / fixture 出错、复核那遍没再红）：**同一任务只给一次**——备注里还没有 `先红后绿待决策` → 结论 `待决策`「T-0NN 先红后绿无法归因：<原因>，基线输出：<VERDICT 上面那段末 15 行的要点>，新测试算不算先红后绿？」，备注加 `先红后绿待决策（日期）`，commit 保留，不回滚、noprog+1；已经有了 → 按 `FAIL_NOT_RED` 处理（FAILED）。

3. **拆验证项**：先删旧的 `.claude/auto/report`，把报告块原样（含首尾两行，不改写、不合并行）写进去，跑 `bash $SK/verify_split.sh .claude/auto/report T-0NN <nonce>`（核对块内 `TASK:` / `NONCE:`，防读到上一个任务的残留）：`RULE_C` 供 VERIFY §2(c)，`ASSUME` 供 §2 公共条件（`ASSUME BEHAVIOR` 挡全部自动验收），`HOWTO` 是进待验证时的「怎么验」（已去掉你重跑过的 `TEST_CMD`）。退出码 2（报告块写坏了或对不上）→ 当作 `RULE_C no`、`ASSUME BEHAVIOR`，怎么验取报告 `VERIFY_HUMAN`（旧格式取 `VERIFY`）。

**未修的 High / Critical**：报告 `DERIVED` 里有任何一条 `级别` 是 High / Critical（安全的和一般的都算），就不判自动验收，结论直接 `待验证`，备注加 `默认通过：否；⚠ 遗留未修 High/Critical：<条目一句话>`。这类问题必须由人看过，不能靠超时关掉。

全过 → 先按 VERIFY §2 判自动验收：命中 → 结论 `已完成`（关闭方式 `自动验收（规则 a|b|c）`）；否则结论 `待验证`。两种都在备注追加「自动交付（日期）：commits …；验收：…；假设：…」；进待验证的再按 VERIFY §1 写 `待验证起` 与 `怎么验`（取第 3 步的 `HOWTO`；`HOWTO —` 时按 §1 写未免验原因，不再让需求方重跑你跑过的命令）。

**C2. 其他结果**（`RESULT` 不是 `DONE`，以及 FAILED / 超时 / 停滞 / 无报告）：Read `$SK/OUTCOMES.md` 按 §1 定结论；FAILED 类结论的回滚按 §2。

**C3. 衍生任务**（报告 `DERIVED` 不是 `—` 时）：按 OUTCOMES §3 录入。

**C4. 落盘**（顺序不可换）：
1. 写 `phase=accepted`，并把结论（最终状态 + 备注要点）写进 current 的 `verdict=` 行。结论是 `待验证` / `已完成`（DONE 过了验收）→ `bash $SK/accept_checks.sh --evidence .claude/auto/current`（合成 `.claude/auto/evidence/T-0NN.md`、`run.log` 记 `EVIDENCE` 行，带 `testsec=` 测试耗时，面板据此算测试占比；重跑无副作用）；其他结论 `bash $SK/accept_checks.sh --testtime .claude/auto/current`（测试跑过的往 `run.log` 记 `TESTTIME` 行，失败 / 超时的测试耗时也计入测试占比；然后删掉该任务的证据文件；重跑无副作用）。
2. 改 backlog（结论 + 衍生）、`dev-plan.md` 清空「进行中任务」并刷新「当前批次」；「最后更新」只写日期 + 本任务一句话（历史在 `run.log` / `dev-progress.md`）。结论 `已完成`（自动验收）→ 同时按 VERIFY §4 归档（删 backlog 行、写 dev-progress）。commit `docs(task): T-0NN 自动交付<结果>`（只 add backlog / dev-plan，归档时加 dev-progress）。
3. 更新 session：DONE→待验证 或 DONE→已完成 时 `done+1, noprog=0`；无进展类 `noprog+1`；其他不变。删 current 和 `.claude/auto/report`。`run.log` 追加 `<时间> | T-0NN | <RESULT>→<最终状态> | commits <n> | <耗时> | 衍生 <n> | <一句话>`（自动验收写 `DONE→已完成（自动验收）`）。
4. 给需求方 3–6 行简报：结果、改了什么、请怎么验证（来自 `BRIEF` / `HOWTO`，只列人要看的，不列你已重跑过的命令）；自动验收的写明「已免验关闭（规则 a|b|c），有问题随时 `qtask -d T-0NN 打回：…`」；进了待决策的把问题和选项直接贴出来。
5. 最终状态是 `待决策` / `待验证` / `阻塞`，或本轮往「待决策」表加了行（遗留文件、测试改动需确认等）→ 按「通知需求方」发**一条**通知（多件事合并成一句），去重键 `T-0NN:<最终状态>:<nonce>`。
6. 回到 B（同一回合内继续）。

## D. 空闲

池里没有可派的任务：跑 `bash $SK/tick.sh --mark-idle`（记下此刻池的指纹，池不变心跳就不再唤醒你）；输出简短状态（待决策 N 条及问题、待验证 N 条（最近的默认通过日）、阻塞 N 条），说明「新投递会在 20 分钟内被心跳发现，或直接跟我说」，结束回合。心跳保持。**不要自己找活干、不要发明需求。**

## E. 停机

不再派发。CronDelete 本项目的心跳（prompt 含 `tick.sh` 的那条，旧版 `/task:loop tick` 也删）；`run.log` 追加 `<时间> | STOP | <原因>`；按「通知需求方」发通知（去重键 `STOP:<run_started>`，消息如「循环已停机：<原因>；待决策 N · 待验证 N」）；输出总结：本次交付列表、**待决策清单（问题 + 选项）**、阻塞清单、待验证数、`refs/auto-failed/*` 留存。STOP 文件保留到下次 `/task:loop`。

## 心跳（`/task:loop tick <tick.sh 输出>`）

心跳 prompt 先跑 `tick.sh`，输出 `NOOP` 时不会走到这里。走到这里说明它输出了 `ACT <原因>`（参数里带着整行；没带就自己跑一次 `bash $SK/tick.sh`，NOOP 就只回一行）。参数只有 `tick` 说明是旧版心跳：先按 A5 把它换成新心跳。

| ACT 原因 | 你做 |
|---------|------|
| `resume`（phase=accepting / accepted，上次验收被打断） | 按 RECOVERY §1 对应分支续上 |
| `phase`（current 的 phase 不认识） | 挂待决策「current 的 phase 异常：<值>，请决定重派还是放回队列」，按「通知需求方」发通知，转 E |
| `report`（worker 报告已产出） | 从 output 提取本 nonce 的报告块，进 C（C0 闸门会挡掉已被处理过的） |
| `timeout`（开工 ≥ backlog 的 `workerTimeout`，缺省 3 小时，仍无报告） | TaskStop 该 worker，按 `FAILED（超时）` 进 C |
| `dispatch`（`phase=running` 却没有 `output=` 行，开工已过 10 分钟） | 按 RECOVERY §1「派发没完成」处理，不算失败 |
| `watchdog` / `watchdog-stop` / `watchdog-error` | Read `$SK/WATCHDOG.md` 照做 |
| `inbox`（有新投递） / `pool`（池自上次空闲后有变化） | 进 B |
| `verify`（今天还没做待验证到期检查） | 按 VERIFY §3 做，写 `verify-checked`，然后静默（检查改了池的，下次心跳会以 `pool` 唤醒你） |

无事发生时只输出一行。

## 清理后接续（`/task:loop resume-after-clear`）

插件刚压缩了上下文，对话里只剩状态摘要（见开头「上下文自动清理」）。心跳、session 都还在，**不要重跑 A**。先读 `.claude/auto/current`（有的话）和 `session`，再按触发这一回合的那条消息处理：

- worker 完成通知 → 进 C（C0 闸门照常核对 nonce）。
- 代审查的 code-reviewer 完成通知（`phase=review_pending`，worker 还没收到发现）→ 按 OUTCOMES §1 `GATE_PENDING_REVIEW` 把发现 SendMessage 给 worker。
- 心跳 prompt → 按它带的 tick.sh 输出走「心跳」一节。
- 需求方说话 → 按「需求方在会话里说话时」。
- 其他 / 判断不了 → 跑 `bash $SK/tick.sh`：`ACT` 按「心跳」一节，`NOOP` 只回一行当前状态。

## 通知需求方

循环在跑时你很少停下来等人，需求方不盯着会话就不知道有事等着处理。遇到上文标注的节点，跑：

```bash
bash $SK/notify.sh '<项目根绝对路径>' '<去重键>' '<消息>'
```

- 三个参数都用**单引号**包住，消息里不要出现单引号、双引号、反引号、`$`（引用用「」）。
- 消息 ≤ 100 字：`T-0NN <状态>：<一句话>` + 回复方式。例：`'T-105 待决策：超限按扩列还是拒绝？回复 qtask -d T-105 「选 A」'`、`'T-107 待验证：日期改相对时间，确认回复 qtask -d T-107 通过'`、`'T-096 阻塞：需你核对生产库三列（H-022）'`。
- 消息只写任务 ID、状态、你自己概括的一句话；不要原样贴 worker 报告或需求方投递的大段文字。
- 输出 `SENT` / `SKIP` / `FAIL` 都照常往下走，不重试；通知失败不影响循环。
- **不要**为派发、验收中、空闲发通知：派发后你会结束回合，宿主自己的空闲提醒已经够了。
- 需求方可设 `TASK_NOTIFY=off` 关闭，或 `TASK_NOTIFY_CMD` 换渠道（见插件 README）。

## 需求方在会话里说话时

worker 在后台跑，你随时能接话。**不要因为需求方说话就自己动手写代码。**

| 需求方说 | 你做 |
|---------|------|
| 「加个任务：…」 | 写一个 inbox 文件（同 `qtask` 格式：frontmatter `type: task` + 正文）。worker 在跑 → 回「已投递，当前任务结束后合并」；空闲 → 立即走 B |
| 「T-0NN 选 B / 按 X 做 / 通过 / 打回：…」 | 写 `type: decision`、`ref: T-0NN` 的 inbox 文件，同上；说了多个 ID 就每个 ID 一个文件 |
| 「全部通过」/「除 T-x 外都通过」 | 按 backlog 当前的待验证列表，每个 ID 写一个「通过」的 decision 文件（同 `qtask --pass [--except …]`），同上 |
| 「T-0NN 别默认通过」 | 写 decision 文件，合并时在备注加 `默认通过：否` |
| 「暂停 / 这个做完就停」 | `touch .claude/auto/STOP` |
| 「立刻停」 | TaskStop 当前 worker；写 `phase=halted`，并在 current 追加 `halt_note=<git log start..HEAD 的提交 + git status 里相对 dirty 新增的半成品文件>`；commit 保留不回滚；任务状态保持 `进行中`、dev-plan 记断点；转 E |
| 「进度 / 状态」 | 当前 worker + `run.log` 最近 10 行 + 待决策/待验证/阻塞计数，必要时调 `/task:status` |
| 「继续 / 开始」 | 走 A |

worker 运行期间你**只写** `.claude/inbox/` 与 `.claude/auto/`，不改 backlog / dev-plan、不 commit —— 避免和 worker 的提交交错。

## 边界

- 不 `git push`；不在主分支跑；不 `git reset --hard`、不 `git stash`。
- 一次只跑一个 worker（共享工作区，并行会互相踩）。
- 不发明需求：新任务只来自需求方投递和 worker 的 `DERIVED`（受 C3 上限约束）。
- 主会话上下文只装报告和脚本尾部输出；需要看代码细节时派 agent 去看。
- backlog 整篇 Read 只在挑任务（B4）时做；改某一行前先 `grep -n` 定位，Read 用 offset / limit 只读那几行再 Edit。
- 循环运行期间主会话改不了项目代码（插件钩子拦截，见开头）；这是设计，不是故障。

