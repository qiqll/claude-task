<div align="center">

# claude-task

**把 Claude Code 从助理变成交付团队**

需求一股脑丢进任务池就去忙别的。调度员把每个任务派给全新上下文的 worker，亲自重跑测试，机器验收通过才算交付。

[English](README.md) · [项目主页](https://qiqll.github.io/claude-task/) · [更新日志](CHANGELOG.md)

```text
/plugin install task --marketplace qiqll/claude-task
```

<img src="docs/promo/assets/x-zh-1-hero.png" alt="claude-task：需求进任务池，交付经过审查和测试验证的提交" width="820">

<!-- Uncomment after adding docs/assets/demo.gif / 加入 GIF 后取消注释
<img src="docs/assets/demo.gif" alt="claude-task 演示：录入需求、自动循环、面板实时更新" width="820">
-->

</div>

## 为什么用它

**1. 从助理到团队。** 主会话只做三件事：听你说、派活、验收。具体实现交给全新上下文的后台 worker，代码审查交给 `code-reviewer` / `security-analyst`。你面对的是项目经理，而不是一个埋头写代码、顾不上理你的助理。

**2. 需求即任务，按工程标准交付。** 一句口语需求会变成规范任务（ID、优先级、验收标准），然后依次经过实施、审查门禁、调度员亲自重跑测试，进入「待验证」，你确认后归档（少数情况按规则自动关闭，见[下文](#待验证不会越积越多)）。每一步都记录在仓库里的 Markdown 文件中，可追溯、可 diff。

**3. 全异步，想到就丢。** 不用和 agent 同频，也不用等它做完一件才提下一件。你可以随时在会话里插话，或在任意终端用 `qtask "描述"` 投递，当前任务不受打扰。需要你拍板的事项挂进「待决策」，其余按最保守的做法继续推进。

**4. 进度一目了然。** 右侧面板和输入框下方的状态行实时显示正在做什么、做完了什么、还剩什么、等你决定什么。任务进入待验证、待决策或阻塞状态，或循环停机时，会发系统通知并附上 `qtask` 回复命令。完成率、一次通过率、中位周期，以及人工介入、决策等待、回滚率也一并给出。

<p align="center"><img src="docs/promo/assets/x-zh-3-flow.png" alt="工作流程：口语需求、规范工单、后台 worker、审查门禁、调度员重跑测试、待验证" width="820"></p>

### 敢放手，是因为有护栏

- **不信 worker 自述**：调度员亲自重跑测试，才算完成。
- **防止测试被改弱**：自动检测删用例、加 skip、断言变少等情况。
- **冻结「做完」的标准**：派发时给任务的优先级、标题、验收标准、免验标记和外部验证算指纹，验收前被改过就恢复原样，挂待决策等你定。
- **可以要求先红后绿**：任务备注写 `验收方式：红转绿`，交付里新增 / 改过的测试还会叠到开工版本上跑，必须是红的。本来就会过的测试证明不了修复，判交付失败。
- **留意工作区脏文件**：派发时工作区有未提交文件，提醒你一次；worker 不碰也不提交它们。backlog 里写 `**requireCleanTree：** on`，就改为暂停派发、只挂一条待决策；清理后回复 `qtask -d T-0NN 已清理` 继续。
- **分得清 flaky 和回归**：出现新失败时，交付版本和开工版本各重跑几次（默认 2 次；`~/.claude/settings.json` 的 `env` 里设 `TASK_FLAKY_PROBE`，`0` 关闭）。时红时绿的判为 flaky：不算任务失败，但要你确认，不会默认通过。
- **调度员不自己写代码**：循环运行期间，插件钩子拒绝主会话改项目文件（任务池与运行目录除外），活只能交给 worker 做；钩子看不到的写入（shell 命令）由提交归属检查兜底。
- **发现卡住的 worker**：心跳检查 worker 是否还在产出、工作区是否还在变化。停滞的 worker 先被提醒一次，仍无进展就停掉按失败处理，不必等满 3 小时超时。两个时限可在 backlog 里改：`**watchdogGrace：** 40`（催促后再等几分钟）、`**workerTimeout：** 180`（开工后几分钟算超时）。
- **不自己找活干**：审查发现、本任务没修的问题只录成 P3「AI 衍生 P3，只录不做」，你提了优先级才会派发。唯一例外是审查者定为 High / Critical 的安全问题，照常排队（优先级不高于父任务）。留有未修 High / Critical 发现的交付，一律不会不经你就关闭。
- **调度员不越跑越重**：心跳先由脚本判定，不常用的规则按需读，上下文超过 `autoClear`（默认 100k token）就在回合之间压缩成状态摘要。详见[下文](#调度员的上下文)。
- **高风险领域先问你**：schema/迁移、认证/加密、计费、删数据、对外 API、部署、依赖，只要有多种做法就停下来让你决定。
- **失败自动回滚**：失败的改动会回滚，并保留在 `refs/auto-failed/*` 供你复盘；同一任务失败两次转为阻塞。
- **不碰 main、从不 push**：遇到 `STOP` 文件、任务数或时长预算用完、连续三轮无进展，任一条件触发就停机。

<p align="center"><img src="docs/promo/assets/x-zh-4-guardrails.png" alt="五道护栏" width="820"></p>

> 一个典型用法：下班前把攒下的需求丢进去，运行 `/task:loop`；第二天早上收一批「待验证」，处理几条「待决策」。

## 安装

在 Claude Code 终端会话的输入框里：

```text
/plugin install task --marketplace qiqll/claude-task
```

提示 `Add marketplace?` 时按 `y`，选择安装范围（推荐 user），然后**新开一个会话**生效。

如果你的 Claude Code 版本不接受这种写法，用等价的两步：

```text
/plugin marketplace add qiqll/claude-task
/plugin install task@claude-task
```

### 上手

新开会话，在 git 仓库里：

```text
/task:init                         # 在项目根建任务池
/task:add 给订单列表加 CSV 导出      # 口语录入，可以一次说好几条
! git switch -c tasks && git add .claude .gitignore && git commit -m "chore: task pool"
/task:loop                         # 开始自动循环
```

第三行的作用是离开 `main` 并提交任务池：循环不在 `main`/`master` 上运行，backlog 文件有未提交改动时也不会启动（它从不替你提交草稿）。`!` 前缀表示在 Claude Code 里直接执行 shell 命令，在你自己的终端里执行也一样。

### 更新

第三方市场默认不会自动更新。获取新版本的方法：

```text
/plugin marketplace update claude-task
```

然后在 `/plugin` 菜单里更新 task 插件（或在 shell 里执行 `claude plugin update task@claude-task`），并新开会话。也可以在 `/plugin` → Marketplaces 里给 `claude-task` 打开自动更新。**自动循环运行期间不要升级**（原因见下文）。

## 命令

| 命令 | 作用 |
|---|---|
| `/task:init` | 在项目根建任务池：`.claude/backlog.md` / `dev-plan.md` / `dev-progress.md` + `inbox/` `auto/` 运行目录 |
| `/task:add <需求>` | 口语化需求 → 规范条目（分配 ID、判优先级、写验收标准），只录入不实施 |
| `/task:next [T-NNN]` | 手动单步：挑一个任务实施 → 审查门禁 → 提交 → 转「待验证」后停下 |
| `/task:loop [max=10] [hours=8]` | 自动循环：主会话只调度，每个任务派后台 worker（`/task:auto`），机器重跑测试验收 |
| `/task:status [T-0NN]` | 全局视图：各优先级计数、待决策、阻塞、下一步建议；带 ID 时看该任务的时间线（派发/交付流水、commit、衍生任务、`refs/auto-failed/*`、决策答复） |
| `/task:reflect [--since YYYY-MM-DD]` | 回看运行流水、git 历史和任务池：找出反复出现的问题，提出结构性修复（脚本检查、测试、钩子，而不是再加文字规则），并列出已被脚本强制、可以删掉的文字规则。只读，你批准的才录成任务 |
| `/task-dash [report [all]\|inline\|off\|on]` | 全屏布局下打开右侧面板，否则把完整快照输出到对话里；`report all` 列出全部任务；`off`/`on` 隐藏或恢复状态行 |
| `qtask "描述"` | 在自己的终端里往运行中的循环投递任务 / 决策（需单独安装，见下） |

状态机：`待开始 → 进行中 → 待验证 → 已完成`，旁路 `阻塞` / `待决策` / `打回`。任务完成态是「待验证」，需求方确认后归档，下面几种情况除外。

### 待验证不会越积越多

- **免验关闭**：机器验收全过，并且只改了测试，或者录入时标了 `验收方式：自动`（只限 P2 / P3、验收能完全用命令判定、没有用户可感知的变化），或者 worker 把能用命令判定的检查都写进了测试、调度员重跑全过、没有需人判断的项（不改界面文件、没有影响行为的自选取舍、不是 P0），就直接归档，不进待验证。
- **只让人看人该看的**：worker 报告把验证拆成「机器可验」（`TEST_CMD` 覆盖了什么，调度员亲自重跑）和「需人判断」（界面、文案、仓库外的状态、替你定下的取舍）。进待验证时「怎么验」只列需人判断的步骤，不再让你重跑调度员已经跑过的命令。
- **超时默认通过**：待验证满 7 天、没人打回，就默认通过并归档。到期前一天会合并成一条通知预告。天数在 backlog 的 `**待验证超时：**` 行里改，写 `0` 表示关闭。早期存量任务第一次检查时，会用提交日期推断开始验证的时间，同样先预告再关闭。高风险改动、测试有改动的、有 flaky 测试的，以及备注写了 `默认通过：否` 的，不会默认通过。
- **证据在仓库之外的**：要看共享 staging、另一个仓库或已部署服务才能判断做没做完的，`/task:add` 会写 `外部验证：<要核对什么>` 并标 `默认通过：否`。在开工提交上重跑测试证明不了这类结果，只能由你核对后关闭，「怎么验」第一步就是这条核对。
- **随时打回**：已经归档的任务，`qtask -d T-0NN "打回：…"` 照样能重开。归档记录里写明了关闭方式（需求方确认 / 自动验收 / 超时默认通过）；自动循环交付的还带验收证据：开工提交、定义指纹、测试结论和测试输出尾部。面板的「免验关闭」格显示有多少任务没经人看过，这些任务不计入一次通过率。
- **确认成本低**：每个待验证任务都带「怎么验」（不超过 3 步，优先给一条命令或一个 URL），面板卡片和 `/task:status` 都会显示。批量确认用 `qtask --pass`（全部通过）、`qtask --pass --except T-x`，或 `qtask -d T-1,T-2 通过`。
- **先看最该看的**：到期预告、`/task:status` 和面板的待验证筛选，把没有使用迹象、且有用户可感知变化的任务排在前面，已经被后续交付用上的（✓）排在最后。迹象只从 git 判断（后续任务改了同样的文件，或依赖它、由它衍生的任务已交付）。只影响顺序，不影响任务是否关闭。

`/task:loop` 需要 git 仓库（记开工 SHA、按提交验收）；`/task:next` 也会提交，同样需要；只有 `/task:add` `/task:status` 不需要 git。自动循环运行期间不要升级本插件（技能路径带版本号，升级会让运行中的循环找不到脚本）。

### qtask（可选）

插件的 `bin/` 只在 Claude 的 Bash 工具里可用，你自己的终端里没有。想在终端投递，装一份到 PATH：

```sh
curl -fsSL https://raw.githubusercontent.com/qiqll/claude-task/main/plugins/task/bin/qtask -o ~/.local/bin/qtask && chmod +x ~/.local/bin/qtask
qtask -h
```

不装也行：在调度会话里直接说「加个任务：…」「T-0NN 选 A」「全部通过，除了 T-0NN」，效果相同。

### 通知

循环在任务进入「待决策」「待验证」「阻塞」或停机时会发一条系统通知（同一事件只发一次，≤100 字，附 `qtask` 回复命令）。派发、空闲这类不需要你处理的时刻不发。默认 macOS 用 `osascript`、Linux 用 `notify-send`；在 `~/.claude/settings.json` 的 `env` 里可以调整：

| 变量 | 作用 |
|------|------|
| `TASK_NOTIFY=off` | 关闭通知 |
| `TASK_NOTIFY_CMD="<命令>"` | 换渠道：命令后面追加 标题、消息 两个参数（如自己的 ntfy / 企业微信脚本）；最多等 10 秒；命令末尾别带 `#` 注释或 `&` |

### 调度员的上下文

worker 每个任务都是全新上下文，做完就丢；调度员会话跟循环一样长，插件让它保持精简：

- **安静的心跳**：每 4 分钟心跳先跑 `tick.sh`，把脚本能做的判断做掉（报告到了没、看门狗、新投递、池有没有变、到期检查做没做）。判定在 prompt 进模型前完成：无事发生时这一轮直接丢掉，不产生模型请求、不占上下文；worker 在跑或刚闲下来时调度员只回一个「·」保住缓存；只有真要动手才加载循环规则。空闲超过 2 小时自动停机（`idleStop` 可改）。
- **规则按需读**：不常走的分支（恢复现场、失败与回滚、衍生任务、看门狗、派发前工作区不干净、少见的测试结论）拆在单独文件里，走到才读。几个技能共用的规则（高风险领域、审查者、挑任务、假设分类）只在 `plugins/task/shared/` 写一份。验收时除跑测试外的检查由 `accept_checks.sh` 一次跑完，每项一行结论。
- **不整篇读 backlog**：挑任务读 `pool.sh` 输出的未完成任务清单（不带备注，约为 backlog 的五分之一）；改某一行时按行号只读那一行。交付备注只留结果里看得出的假设，其余进验收证据，随任务归档。
- **自动清理**：两个回合之间，若循环在跑或等待、本会话是调度员、它只是在等（无任务，或 worker 在跑），且上下文超过 `autoClear` 设置（默认 `100k` token；`/config` 里可选 `60k`、`150k`、`off`），插件把对话压缩成一份状态摘要，外加你交代过、还没写进文件的事项。调度员随后用 `/task:loop resume-after-clear` 重新加载规则，从文件接着干。Claude Code 自己触发的压缩，末尾也会附上同一份摘要。验收进行中、已叫停或别的会话，一律不清理。

## 面板与状态行

**开启方法**

| 想要 | 操作 |
|---|---|
| 右侧停靠的实时面板（竖版） | 用全屏布局启动 `CLAUDE_CODE_NO_FLICKER=1 claude`，终端拉宽到至少 110 列，再运行 `/task-dash` |
| 在对话里输出完整快照（横版） | 普通布局下运行 `/task-dash`；任何布局下都可以用 `/task-dash report`（`report all` 列出全部任务） |
| 不开全屏也要可交互面板 | `/task-dash inline`，`Esc` 关闭 |
| 隐藏 / 恢复状态行 | `/task-dash off` / `/task-dash on` |

全屏布局下停靠在对话右侧：

<p align="center"><img src="docs/promo/assets/dash-dock-zh.png" alt="/task-dash 面板停靠在对话右侧，演示任务池" width="820"></p>

面板本身：当前任务、指标卡、可筛选的任务列表（点开一行看验收标准）、待决策、人工阻塞、Agent、最近流水：

<p align="center"><img src="docs/promo/assets/dash-pane-zh.png" alt="/task-dash 右侧面板，演示任务池" width="480"></p>

不开全屏时，`/task-dash` 把同样的内容以横版文字快照输出到对话里：

<p align="center"><img src="docs/promo/assets/dash-wide-zh.png" alt="/task-dash 完整快照，横版，演示任务池" width="820"></p>

<sub>数据为演示任务池。面板图是按真实面板布局绘制的示意图，文字快照是插件真实输出。</sub>

| 位置 | 内容 | 操作 |
|---|---|---|
| 输入框下方状态行 | `任务流水线 ● 运行中 · T-071 标题 · 12m · 待验证 2 · 待决策 1 · /task-dash` | `/task-dash off` / `on` |
| 右侧面板 | 循环状态、当前任务、指标、可筛选任务列表、待决策、人工阻塞、Agent、最近流水 | `/task-dash` 打开；`ctrl+x tab` 聚焦，`r` 刷新，`Esc` 或 `ctrl+x x` 关闭 |
| 提醒 | 任务进入待验证 / 待决策 / 阻塞时弹 toast | — |

**右侧停靠需要 Claude Code 的全屏布局**，且终端至少 110 列：

```sh
CLAUDE_CODE_NO_FLICKER=1 claude      # 或在 ~/.zshrc 里 export
```

不满足时 `/task-dash` 不会把面板插到输入框上方挡住输出，而是把完整快照（当前任务、指标、任务列表、待决策、人工阻塞、Agent、最近流水）作为一条命令输出打进对话，随对话滚动、不占模型 token；想要可交互的面板用 `/task-dash inline`，`Esc` 关闭。

### 界面语言

面板、状态行和提醒跟随操作系统语言（中文系统显示中文，其余英文）。判定顺序：插件设置 `language` → `LC_ALL` → macOS 系统首选语言 → `LC_MESSAGES` → `LANG` → 运行时 locale。系统语言优先于 `LANG`，因为终端常设 `en_US` 而系统是中文；`LC_ALL` 是显式覆盖，排在最前。

固定某种语言：`/config` 里把 task 插件的 `language` 设为 `zh` 或 `en`。任务池内容（标题、备注）按原文显示，不翻译。

### 指标口径

| 指标 | 算法 |
|---|---|
| 完成率 | 已归档 /（已归档 + 未关闭任务） |
| 交付率 | （已归档 + 待验证）/ 同上 |
| 一次通过 | run.log 中交付过的任务里，从未被打回的比例（按任务计）：没有 `REJECTED` 行（重新派发后照样算打回）；没有该行的旧日志改看有无「打回」重做的交付、当前是否处于打回 |
| 7 日交付 | 近 7 天 run.log 中 `DONE→` 事件数 |
| 中位周期 | run.log 中 `DISPATCH` 到结果事件的中位时长 |
| 测试占比 | 调度员验收测试的耗时（该次运行 `EVIDENCE` 行的 `testsec=`，没过验收的记在 `TESTTIME` 行；含交付运行、基线与重跑）/ 这些运行从 `DISPATCH` 到结果的时长。worker 自己跑的测试不在内，所以是下限。项目里这个比例高，说明测试套件值得提速 |
| 人工介入 | run.log 中结果为待决策 / 阻塞的次数，加上打回次数（`REJECTED` 行；没有该行的旧日志改计「打回」重做的交付，及交付过且当前处于打回的任务）。只统计 worker 运行结果与合并进循环的答复 |
| 决策等待 | 结果为待决策到答复（该任务下一条 `DECIDED`，没有时取下一条 `DISPATCH`，含排队时间）的中位时长；未答复的不计入 |
| 回滚率 | `ROLLBACK` 行数（真正回退到开工点、留存为 `refs/auto-failed/*` 的失败；未回滚的不算）/ 全部结束次数 |
| 疑似中断 | 循环在跑或等待任务，但 3 小时无任何活动（worker 在跑且 `workerTimeout` 超过 3 小时时，按该时限加 30 分钟），或已超出时长预算 3 小时以上 |

## 文件

```text
.claude/
├── backlog.md        # P0–P3 任务表、待决策、人工阻塞、ID 规则（需求方入口）
├── dev-plan.md       # AI 维护的排期与进行中任务
├── dev-progress.md   # 已归档任务（### T-NNN）
├── inbox/            # qtask / 调度员投递，循环单点合并
└── auto/             # current / session / run.log / STOP（运行态，gitignore）
```

## 审查门禁与专业 agent

`/task:next` 与 worker 交付前会派 `code-reviewer`（涉及认证 / 用户输入 / 上传 / 加密时加 `security-analyst`）审查改动。审查只报这次改动引入的问题，High / Critical 要附复现；worker 修之前先自己复现，复现不了的如实报「未复现」、不去修（安全类除外）。环境里没有这些 agent 时，技能改派 `general-purpose` 子 agent 做同样的只读审查。项目 `CLAUDE.md` 有更严的门禁或测试口径时以项目为准。

**模型**：`/config` 里 task 插件的 `workerModel` 设循环 worker 用的模型，`reviewerModel` 设 worker 派的审查用的模型（`inherit`、`opus`、`sonnet`、`haiku`、`fable`；默认 `inherit`：先看 agent 定义文件自己的设置，没有再跟会话）。设成 `inherit` 以外的值，也会覆盖你审查 agent 文件里写的 `model:`；调用里自己写了模型的，以调用为准。常规任务用便宜些的 worker 能省费用 / 额度；审查用和 worker 不同的模型，能看出 worker 那个模型共有的盲区。worker 派不了子 agent、由调度员代派的审查用会话的模型。选的模型起不来时改用会话模型并弹提示；起来了但第一次请求就失败的，按 worker 失败处理，这时请改回 `inherit`。推理强度（effort）不按 agent 单独设。

## 从旧版迁移

用过本地 `~/.claude/skills/task-*` 或 `task-dash@claude-task-dash` 的：

```sh
claude plugin uninstall task-dash          # 旧面板插件（若装过）
rm -rf ~/.claude/skills/task-{init,add,next,loop,auto,status}
```

再把项目 / 全局 `CLAUDE.md` 里的 `/task-add` `/task-next` `/task-loop` `/task-status` 改成 `/task:add` 等。任务池文件格式不变，已有 `.claude/backlog.md` 直接可用。

## 开发

```sh
claude plugin validate plugins/task
claude plugin test plugins/task
bash tests/verify_tests_xdist.sh     # verify_tests.sh 解析 pytest-xdist 输出
bash tests/verify_tests_entry.sh     # verify_tests.sh 新加入口脚本时的基线
bash tests/demo_sandbox_test.sh     # demo GIF 录制工具（docs/promo/demo）
bash tests/launch_channels_test.sh  # LAUNCH.md §6 渠道表与调研文件一致
bash tests/launch_schedule_test.sh  # LAUNCH.md §7 排期 / ref 参数与 docs/promo/traffic.sh
bash tests/submissions_test.sh     # submissions.md 字段与各渠道表单一致
bash tests/release_version_test.sh  # plugin.json 版本与 CHANGELOG、推广文案对齐
bash tests/pool_test.sh             # pool.sh 挑任务用的未完成任务清单
bash tests/evidence_test.sh         # accept_checks.sh --evidence 保留全部假设
bash tests/auto_accept_test.sh      # auto_accept.sh 自动验收规则 a / b / c
bash tests/reflect_data_test.sh     # reflect_data.sh：/task:reflect 取数
bash tests/note_clauses_test.sh     # 备注切子句：反引号里的分隔符不切
claude --plugin-dir plugins/task     # 从源码加载
```

本仓库自身也用这套任务池管理，见 `.claude/`。

## License

MIT
