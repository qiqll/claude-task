# 对外文案基线（Messaging）

所有对外文案（README、插件市场描述、落地页、社媒帖子）都从这里取词，改口径先改这里。

- 安装命令：`/plugin install task --marketplace qiqll/claude-task`
- 仓库：https://github.com/qiqll/claude-task
- 落地页：https://qiqll.github.io/claude-task/ （GitHub Pages，`main` 分支 `/docs` 目录）
- 文案对齐版本：0.4.4（以 `plugins/task/.claude-plugin/plugin.json` 为准；发新版后按文末「能力覆盖清单」补齐各文件）

## 一句话

| | 中文 | English |
|---|---|---|
| 标题 | 把 Claude Code 从助理变成交付团队 | Turn Claude Code from an assistant into a delivery team |
| 副标题 | 需求一股脑丢进任务池就去忙别的。调度员把每个任务派给全新上下文的 worker，亲自重跑测试，机器验收通过才算交付。 | Dump requirements into a backlog and walk away. A dispatcher hands each task to a fresh worker agent, re-runs your tests itself, and only calls it delivered when the machine agrees. |
| 市场短描述（≤120 字符） | 异步任务流水线：需求进任务池，后台 agent 逐个交付、机器验收，面板实时看进度 | Async task pipeline for Claude Code: backlog in, reviewed & test-verified commits out, live progress pane |

## 四个卖点 + 一个护城河

### 1. 从助理到团队 / From assistant to team
- 中：主会话只做三件事——听你说、派活、验收。具体实现交给全新上下文的后台 worker，代码审查交给 `code-reviewer` / `security-analyst`。你面对的是一个项目经理，而不是一个埋头敲代码、顾不上理你的助理。
- EN: Your main session only listens, dispatches and accepts. Implementation goes to a background worker with a fresh context; review goes to `code-reviewer` / `security-analyst`. You talk to a project lead, not to an assistant too busy coding to listen.

### 2. 需求即任务，按工程标准交付 / Every request is a ticket, delivered to engineering standards
- 中：一句口语需求 → 规范任务（ID、优先级、验收标准）→ 实施 → 审查门禁 → 调度员亲自重跑测试 → 「待验证」→ 你确认后归档。每一步都落在仓库里的 Markdown 文件中，可追溯、可 diff。待验证不会越积越多：每条都带「怎么验」（≤3 步，优先一条命令），可以 `qtask --pass` 批量确认；只改测试的、录入时被标为自动验收（可去掉）的 P2 / P3 小任务、或机器可验全过且没有需人判断项的，机器验收通过就直接关闭，进待验证的「怎么验」只列要人看的；放满 7 天没人打回的默认通过（提前一天通知，可改天数或关闭）。
- EN: A casual request becomes a ticket (ID, priority, acceptance criteria) → implementation → review gate → the dispatcher re-runs the tests itself → "awaiting verification" → archived after you confirm. Every step lives in plain Markdown in your repo — traceable and diffable. The queue doesn't pile up: each task comes with "how to verify" (≤3 steps, a command first) and `qtask --pass` confirms in bulk; a task that only touched tests, or a small P2 / P3 one tagged for auto acceptance when it was added (you can remove the tag), closes once the machine checks pass; one left 7 days with no rejection passes by default (announced a day ahead, configurable, can be turned off).

### 3. 全异步：想到就丢 / Fully async: fire and forget
- 中：不用再和 agent 同频，不用等它做完一件才提下一件。随时在会话里插话，或在任意终端 `qtask "描述"` 投递；当前任务不受打扰。需要你拍板的挂进「待决策」，其余按最保守的做法继续推进。
- EN: No more waiting for one thing to finish before asking for the next. Speak up any time, or `qtask "…"` from any terminal — the current task is never interrupted. Anything that needs your call goes to a decision queue; everything else keeps moving with the most conservative choice.

### 4. 进度一目了然 / Everything visible at a glance
- 中：右侧面板 + 输入框下方状态行实时显示：正在做什么、做完了什么、还剩什么、等你决定什么；任务进入待验证 / 待决策 / 阻塞或循环停机时发系统通知，附 `qtask` 回复命令。完成率、一次通过率、中位周期，以及人工介入、决策等待、回滚率一并给出；`/task:status T-0NN` 串起单个任务的完整时间线。
- EN: A side pane and a status line show what's running, what's done, what's left and what's waiting on you; a system notification, with the `qtask` reply command, fires when a task needs verification or a decision, gets blocked, or the loop stops. Completion rate, first-pass rate and median cycle time included, plus escalations, answer wait and rollback rate; `/task:status T-0NN` shows one task's whole timeline.

### 护城河：敢放手的护栏 / Guardrails that let you walk away
- 中：
  - 不信 worker 自述：调度员亲自重跑测试才算完成。
  - 防作弊：自动检测测试被改弱（删用例、加 skip、断言变少）。
  - 冻结「做完」的标准：派发时给任务定义算指纹，验收前被改过就恢复原样（测试通过时挂待决策）。
  - 分得清 flaky 和回归：新失败在交付版本和开工版本上各重跑，时红时绿的判 flaky，不算失败也不默认通过。
  - 调度员不自己写代码：循环期间插件钩子拦截调度员会话改项目文件，其余写入由提交归属检查兜底，活交给 worker 做。
  - 发现卡住的 worker：心跳看门狗发现停滞先提醒一次，仍不动就停掉按失败处理。
  - 不自己找活干：审查顺带发现的问题只录成 P3「只录不做」，你提了优先级才做；唯一例外是审查定为 High / Critical 的安全问题。
  - 高风险领域（schema/迁移、认证/加密、计费、删数据、对外 API、部署、依赖）有多种做法时停下来问你。
  - 失败自动回滚，并保留 `refs/auto-failed/*` 供你复盘；失败两次转阻塞。
  - 不在 main/master 上跑，从不 push；`STOP` 文件、任务数 / 时长预算、连续无进展三重停机。
- EN:
  - Never trusts the worker's word: the dispatcher re-runs the tests itself.
  - Catches cheating: detects weakened tests (deleted cases, new skips, fewer assertions).
  - Freezes what "done" means: the task definition is fingerprinted at dispatch; if it changes before acceptance, the original comes back and (if the tests pass) the task waits for your decision.
  - Tells flaky tests from regressions: a new failure is re-run on the delivery and the starting commit; a test that flips is reported as flaky, neither a failure nor a default pass.
  - The dispatcher doesn't write code: while a loop runs, a plugin hook refuses the dispatcher session's file edits and the commit-attribution check catches the rest, so the work goes to a worker.
  - Notices a stuck worker: the heartbeat watchdog nudges a stalled worker once, then stops it and handles it as a failure.
  - Doesn't invent work: issues the review turns up are recorded as P3 "record only" until you raise them; the one exception is a security issue a reviewer rated High or Critical.
  - Stops and asks on high-risk choices: schema/migrations, auth/crypto, billing, data deletion, public APIs, deployment, dependencies.
  - Failed attempts are rolled back and kept under `refs/auto-failed/*` for review; two failures → blocked.
  - Never runs on main/master, never pushes; stops on a `STOP` file, task/time budgets, or three rounds without progress.

## 诚实边界（文案不要越过）

- worker 一次只跑一个（串行），不要宣传「并行团队」。
- 完成态是「待验证」，默认由人确认；不要说「全自动上线」「无需人工验收」。不经人看就关闭的只有四种，提到时要带上条件：只改了测试的（机器验收全过）、录入时标了自动验收的 P2 / P3 小任务（验收能完全用命令判定、无用户可感知变化）、worker 把能用命令判定的检查都写成测试且调度员重跑全过、没有需人判断项的（不改界面文件、没有影响行为的自选取舍、非 P0）、待验证满 7 天没人打回的（提前一天通知；高风险改动、改了测试、flaky、外部验证、任务定义被改、留有未修 High / Critical 发现、`默认通过：否` 的不会默认通过；以 `plugins/task/skills/loop/VERIFY.md` 为准，文案不要写成「只有这几种」）。自动验收的标签还要求验收标准是需求方给的，不是 AI 拟的。
- 证据在仓库之外的（staging、另一个仓库、已部署服务），重跑测试证明不了，只能由人核对后关闭；不要说「什么都能自动验收」。
- 防改弱检测只认删用例、加 skip、断言变少，放宽断言抓不到；不要说「杜绝作弊」。
- 右侧停靠面板需要全屏布局（`CLAUDE_CODE_NO_FLICKER=1`）且终端 ≥110 列，否则输出文字快照。
- `/task:loop` 需要 git 仓库与非 main 分支。

## 典型场景（用于帖子开头）

> 下面的数字是示意。发帖前换成你自己真实跑出来的数字（run.log / `/task:status`），并配截图。

- 中：下班前把一周攒下的 10 条需求丢进去，`/task:loop`，第二天早上看到 7 条「待验证」、2 条「待决策」、1 条阻塞说明。
- EN: Before logging off, dump the week's ten requests and run `/task:loop`. Next morning: seven tasks awaiting verification, two decisions waiting for you, one blocker explained.

## 能力覆盖清单（0.3.1 之后的用户可见能力）

发新版后在这里加一行，再补齐各文件。✓ 已写；— 有意不写（细节或篇幅不够，以 README / CHANGELOG 为准）。README 指中英两版，两版内容逐条对齐。

| 能力 | 版本 | README | 落地页 | posts.md | 本文 |
|---|---|---|---|---|---|
| 面板显示子代理 / 会话执行中，窄面板排版 | 0.3.2–0.3.7 | — | — | — | — |
| 卡住的 worker：心跳看门狗 | 0.3.8 | ✓ | ✓ | ✓ V2EX / Reddit | ✓ |
| 调度员禁写 hook | 0.3.9 | ✓ | ✓ | ✓ V2EX / Reddit | ✓ |
| 系统通知（附 qtask 回复命令，可关可换渠道） | 0.3.9 | ✓ | ✓ | ✓ V2EX | ✓ |
| `/task:status T-0NN` 单任务时间线 | 0.3.10 | ✓ | — | — | ✓ |
| 人工介入 / 决策等待 / 回滚率指标 | 0.3.10 | ✓ | ✓ | — | ✓ |
| 自动验收（只改测试 / 标了自动验收的 P2、P3） | 0.3.12 | ✓ | ✓ | ✓ Reddit | ✓ |
| 待验证超时默认通过（提前通知、可改可关、有排除项） | 0.3.12 | ✓ | ✓ | ✓ Reddit | ✓ |
| 「怎么验」、`qtask --pass` 批量确认 | 0.3.12 | ✓ | ✓ | ✓ V2EX / Reddit | ✓ |
| 已归档任务可打回重开 | 0.3.12 | ✓ | ✓ | — | — |
| 待验证迹象排序（先看最该看的） | 0.3.12 | ✓ | ✓ | — | — |
| 衍生任务只录不做（安全 High / Critical 例外） | 0.3.13 | ✓ | ✓ | — | ✓ |
| 调度员精简：tick 脚本心跳、规则按需读、autoClear | 0.3.14 | ✓ | — | — | — |
| flaky 与回归区分 | 0.3.15 | ✓ | ✓ | ✓ V2EX / X / Reddit / HN | ✓ |
| 冻结任务定义（指纹，被改恢复并挂待决策） | 0.3.15 | ✓ | ✓ | ✓ V2EX / X / HN | ✓ |
| 外部验证（仓库外证据，只能人工关闭） | 0.3.15 | ✓ | ✓ | ✓ HN | ✓（诚实边界） |
| 验收证据写进归档记录 | 0.3.15 | ✓ | — | — | — |
| `TEST_CMD` 的 `cd` 越出项目判 `UNVERIFIABLE` | 0.3.15 | — | — | — | — |
| 机器可验即自动验收（规则 c），「怎么验」只列需人判断项 | 0.3.16 | ✓ | — | — | — |
| 红转绿验收（`验收方式：红转绿`） | 0.3.16 | ✓ | — | — | — |
| 看门狗时限可配（`watchdogGrace` / `workerTimeout`） | 0.3.16 | ✓ | — | — | — |
| 派发前脏工作区提醒、`requireCleanTree` | 0.3.16 | ✓ | — | — | — |
| 测试占比指标 | 0.3.16 | ✓ | — | — | — |
| 绿基线缓存、开发中只跑相关测试 | 0.3.16 | — | — | — | — |
| 调度员上下文减半：挑任务读 `pool.sh` 清单、规则按需读、共享规则只写一份 | 0.4.0 | ✓ | — | — | — |
| 同一时间只放行一个 worker、一个口令只派一次（插件钩子强制） | 0.4.0 | — | — | — | — |
| worker / 审查分别选模型（`workerModel` / `reviewerModel`） | 0.4.0 | ✓ | — | — | — |
| 自动验收判定脚本化（`auto_accept.sh`）、审查只报能复现的问题 | 0.4.1 | ✓ | — | — | — |
| `/task:reflect` 从运行记录提炼教训、给规则做减法 | 0.4.1 | ✓ | — | — | — |
| 备注里反引号中的命令不被切开（`怎么验` 的命令可直接复制运行） | 0.4.2 | — | — | — | — |
| 心跳闸门：无事可做的心跳不进模型（零请求），worker 在跑时 4 分钟一次保温缓存，空闲超时自动停机 | 0.4.4 | ✓ | — | — | — |
