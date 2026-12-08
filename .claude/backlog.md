# 任务待办池（Backlog）

> **这是需求方的唯一入口。** 你只需往对应优先级的表里加一行，AI 会按序消化。
> 不需要关心当前开发到哪了，不需要等 AI 空闲，随时追加即可。

**配套文件：** 开发计划 `dev-plan.md`（AI 维护的排期与依赖分析） · 进度流水 `dev-progress.md`（已完成任务的归档）
**驱动方式：** `/task-add <需求描述>` 录入 · `/task-next` 让 AI 消化下一个 · `/task-status` 看全局

---

## 状态机

```
待开始 ──► 进行中 ──► 待验证 ──► 已完成
   │          │          │
   └──► 已取消 └──► 阻塞  └──► 打回（验证不通过，回到进行中）
```

| 状态 | 含义 | 谁改 |
|------|------|------|
| `待开始` | 已录入，排队中 | 需求方录入时 / AI |
| `进行中` | AI 正在实施（同一时刻最多 1 个） | AI |
| `阻塞` | 缺前置条件（依赖任务未完成 / 需人工操作 / 需你决策） | AI |
| `待决策` | 自动循环遇到需你拍板的问题，已挂到「待决策」表，答复后回到待开始 | AI |
| `待验证` | 代码已提交并过门禁，等你实际使用确认 | AI |
| `已完成` | 你确认无误，移入 `dev-progress.md` | 需求方确认后由 AI 移动 |
| `打回` | 你使用后发现不对，说明问题后回到进行中 | 需求方 |
| `已取消` | 不做了 | 需求方 |

## 优先级定义

| 级别 | 含义 | 消化顺序 |
|------|------|---------|
| **P0** | 线上故障、数据错误、安全漏洞 —— 打断一切 | 立即，可中断进行中的任务 |
| **P1** | 用户可感知的功能缺失或体验问题 | P0 清空后 |
| **P2** | 功能增强、重构、技术债 | P1 清空后 |
| **P3** | 想法池，做不做都行 | 有余力时 |

---

## P0 — 紧急（打断一切）

| ID | 任务 | 模块 | 状态 | 依赖 | 备注 |
|----|------|------|------|------|------|
| T-017 | ~~基于 CHANGELOG 写 0.3.2–0.3.13 合并发布说明草稿~~ | 推广 | 已取消 | — | 2026-12-03 需求方要求能自动提交的直接提交：已直接用 CHANGELOG 0.3.2–0.3.13 原文发布 https://github.com/qiqll/claude-task/releases/tag/v0.3.13 |
| T-018 | 把 README、README.zh-CN、落地页 `docs/index.html`、`docs/promo/messaging.md`、`posts.md` 同步到 0.3.13 能力，且不越过 messaging.md「诚实边界」 | 推广 | 待验证 | — | 验收：逐项列出 0.3.1 之后的用户可见能力（调度员禁写 hook、心跳、待验证迹象排序、衍生任务规则等）在各文件的覆盖情况，缺的补上；版本号 / 安装命令一致；中英两版内容对齐（AI 拟，可改） · 自动交付（2026-12-07）：commits 5f4818f ecbfbb0；验收：调度员重跑 `bash tests/verify_tests_xdist.sh` PASS，只改 5 个文档文件；假设：按插件当前 0.3.15 对齐（含 0.3.14/0.3.15 能力）、覆盖清单做在 messaging.md 末尾、面板细节/tick/autoClear/验收证据/UNVERIFIABLE 有意不进落地页和帖子、宣传图片未改（图上仍是「五道护栏」） · 待验证起：2026-12-07 · 怎么验：跑 `git diff 68e2bfc..ecbfbb0 --stat` 确认只改 5 个文档 → 看 `docs/promo/messaging.md` 末尾「能力覆盖清单」和「诚实边界」 → 浏览器打开 `docs/index.html` 切 EN/中文，看「待验证不会越积越多」区块与 9 条护栏中英对齐 |
| T-019 | 写 demo GIF 录制工具：vhs tape + 一键生成演示沙盒项目的脚本，一条命令录出 20–40s GIF | 推广 | 待验证 | — | 演示流程：`/task:add` 两三条 → `/task:loop` → 面板任务从进行中变待验证。验收：`docs/promo/demo/` 下有脚本 + tape + README，沙盒生成脚本可在临时目录跑通（不依赖真实 Claude 会话的部分有自测）；实际录制 → H-002（AI 拟，可改） · 自动交付（2026-12-07）：commits 6480f34 9c06a58；验收：调度员重跑 `bash tests/demo_sandbox_test.sh` PASS（52 项，`vhs validate` 因本机未装 vhs 跳过）；假设：演示项目为标准库 unittest 小库 textkit、沙盒建在 demo 分支、tape 用 `--dangerously-skip-permissions`（只在 record.sh 生成的临时沙盒里用，首次需手动接受一次确认框）、录到第一个任务变待验证即收尾、默认输出 docs/assets/demo.gif 且已存在时拒绝覆盖、未实际录制（归 H-002） · 待验证起：2026-12-07 · 怎么验：跑 `bash tests/demo_sandbox_test.sh` 末行 all passed → `brew install vhs` 后跑 `bash docs/promo/demo/record.sh --check` 应输出「依赖齐全，demo.tape 语法通过」 → 读 `docs/promo/demo/README.md` 确认录制步骤可行 |

## P1 — 重要

| ID | 任务 | 模块 | 状态 | 依赖 | 备注 |
|----|------|------|------|------|------|
| T-020 | 按 2026-12-03 渠道核实调研更新 `docs/promo/LAUNCH.md` §6 收录 / 推广渠道表（提交方式、门槛、核实状态、日期） | 推广 | 待验证 | — | 输入：`docs/promo/channels-research-2026-12-03.md`（已落盘）。注意旧表中「上架后进 Discover」不成立、claude-plugins.dev 疑似下线、awesome-claude-code 门槛为 14 天或 100 star。验收：§6 每个渠道有具体 URL、门槛、核实状态和核实日期，与调研文件一致（AI 拟，可改） · 自动交付（2026-12-07）：commits 0c587b9 7548cd6；验收：调度员重跑 `bash tests/launch_channels_test.sh` PASS（ALL OK）；假设：调研只给名称的渠道（ccplugins、quemsah、composio、davila7 仓库及 Reddit、V2EX、即刻、掘金、小红书、X、开源中国、Gitee）按名称补了地址、核实状态照抄调研未升级、合并行拆成每渠道一行、§6 拆为 6.1 被动收录 / 6.2 主动推广 / 6.3 节奏（详细排期留给 T-022） · 待验证起：2026-12-07 · 怎么验：跑 `bash tests/launch_channels_test.sh` 末行 ALL OK → 打开 docs/promo/LAUNCH.md 第 6 节对照 docs/promo/channels-research-2026-12-03.md 抽查几行 URL、门槛、核实状态 → 确认不再出现「上架后进 Discover」和「claude-plugins.dev 自动抓取」 |
| T-021 | 为各收录渠道准备可直接粘贴的提交材料 `docs/promo/submissions.md`（官方目录表单、claudemarketplaces.com、awesome-claude-code 表单、composio-community/awesome-claude-plugins PR、HelloGitHub、阮一峰周刊、Console.dev、DevHunt 等） | 推广 | 待验证 | T-020 | 迁移并更新 posts.md 末尾「提交到列表」一节。验收：T-020 表中每个被动收录渠道都有一节，字段名与渠道表单一致，描述用 0.3.13 口径（AI 拟，可改） · 自动交付（2026-12-07）：commits 7d24b4d 9fdbea7；验收：调度员重跑 `bash tests/submissions_test.sh` PASS（ALL OK），另追加跑同目录三脚本全过（launch_channels_test ALL OK、demo_sandbox_test all passed、verify_tests_xdist all passed）；假设：描述口径改用 0.3.15（plugin.json 当前版本，messaging.md / posts.md 已对齐，backlog 的 0.3.13 是录入时版本）、字段名 2026-12-07 用 curl 重读各表单核对、DevHunt 表单脚本渲染读不到字段标「未核实」、awesome-claude-code 下拉框无 Plugins 故 Category 改 Agent Orchestration > SDLC、composio 只记录已开的 PR #901 不重复提交、davila7 写明暂不提交（只收单个组件）、主动推广四个渠道也各写一节、发现 plugins/task/ 缺 README 会被官方 Validate 拦下（已录 T-032） · 待验证起：2026-12-07 · 怎么验：跑 `bash tests/submissions_test.sh` 末行 ALL OK → 打开 `docs/promo/submissions.md` 对照 awesome-claude-code 表单（hesreallyhim/awesome-claude-code issues/new?template=recommend-resource.yml）看字段一一对应 → 提交官方目录前先读「Anthropic 官方插件目录」一节的「提交前必须先处理」 |

## P2 — 增强 / 技术债

| ID | 任务 | 模块 | 状态 | 依赖 | 备注 |
|----|------|------|------|------|------|
| T-022 | 写推广一周排期表 + 各渠道 `?ref=` 来源参数 + star / 安装数周记录模板，含定期存档 GitHub Traffic（clones/views/referrers 只保留 14 天）的 `gh api` 脚本 | 推广 | 待验证 | T-020 | 验收：`docs/promo/LAUNCH.md` 新增排期与追踪一节，每个主动渠道有日期、文案出处、ref 参数（AI 拟，可改） · 自动交付（2026-12-07）：commits 8472b8a fb58ae5；验收：调度员重跑 `bash tests/launch_schedule_test.sh` PASS（176 项 ALL OK），追加跑 launch_channels_test / submissions_test 均 ALL OK；假设：排期用相对日期（D1 = 集中发布周周一）另留「实际日期」列、新节放 §7（原 §7 顺延 §8）、HelloGitHub 与小红书文案无主页位置 ref 标「仅备用」、周记录安装数用 clone 独立数作代理（推断）、存档默认写 docs/promo/traffic/（可 --out 改，需单独提交）、同一天取较大值 · 待验证起：2026-12-07 · 怎么验：跑 `bash tests/launch_schedule_test.sh` 末行 ALL OK → 打开 docs/promo/LAUNCH.md 第 7 节抽查几行排期，确认引用的 posts.md / submissions.md 小节带对应 `?ref=` → 有 push 权限时跑 `docs/promo/traffic.sh --out /tmp/tr` 看 /tmp/tr/weekly.md 有当天一行 |
| T-023 | 验收加「先红后绿」：交付新增 / 改过的测试叠到开工提交上重跑，必须是红的，证明测试真覆盖了本次改动（对标 dsh-task-suite 1.2.4 T-024 系列） | 验收 | 待验证 | — | 参考 dsh-task-suite lib/verify.js 与 CHANGELOG 1.2.4–1.2.5（按用例 id 归因、overlay 只盖测试文件与入口、两遍重跑隔离字节码缓存、无法归因转待决策只给一次机会、cd 越界判 UNVERIFIABLE）。dsh 迭代了 4 轮才稳，先出方案再动手。验收：verify_tests.sh 新增红转绿判定，临时仓库脚本覆盖「测试天然会过 → 失败」「新测试先红后绿 → 通过」「无法归因 → 待决策」三种情形（AI 拟，可改） · 自动交付（2026-12-07）：commits a89390f b8b4e77 d2f1e7e；验收：调度员重跑 `bash tests/verify_tests_redgreen.sh` PASS（40 项），追加跑 verify_tests_xdist / launch_schedule / launch_channels / submissions / demo_sandbox 全过、`claude plugin test plugins/task` 70 pass；假设：先红后绿按任务开启（备注写 `验收方式：红转绿` 才检查，/task:add 只在需求方要求时写）、accept_checks.sh 新增 `REDGREEN yes\|no` 取冻结定义与当前行并集、--def 改为冻结全部「验收方式：」子句（升级前派发且写了两条验收方式的任务会误报一次 DEF DRIFT）、RED_GREEN_AMBIGUOUS 同一任务只给一次待决策（不回滚、noprog+1，第二次按 FAIL_NOT_RED）、带 --red-green 时 cd 越界一律 UNVERIFIABLE、模块级导入失败判 FAIL_UNPARSED 而用例内 import 失败算先红 · 待验证起：2026-12-07 · 怎么验：跑 `bash tests/verify_tests_redgreen.sh` 末行 all passed → 看 plugins/task/skills/loop/SKILL.md C1 第 2 步有 --red-green 与 RED_GREEN_AMBIGUOUS 的处理规则 → 拿一个备注写了 `验收方式：红转绿` 的真实 Bug 任务跑一轮，确认 accept_checks.sh 输出 REDGREEN yes |
| T-024 | 派发前检查工作区脏文件：tick 派发时提醒，backlog 设 `requireCleanTree` 时改挂待决策（对标 dsh 1.2.4 T-022） | 调度 | 待验证 | — | 现在只记 dirty 不提醒。验收：loop SKILL B5 有提醒与可选挂起规则，同一状况只挂一条（AI 拟，可改） · 自动交付（2026-12-07）：commits 0b036cf 82d4a29；验收：调度员重跑 `claude plugin test plugins/task` PASS（70 pass），只改文档 / 模板 5 个文件；假设：开关写法 `**requireCleanTree：** on`（也认 是 / true / yes，不分大小写，缺省 off）、未设开关时同一批脏文件只在会话里提醒一次不发通知（记 .claude/auto/dirty-warned）、挂起时本任务改待决策且整个待决策表只留一条「派发前工作区有未提交文件」并转空闲、只清理工作区不会唤醒循环须回复 qtask -d（心跳唤醒录为 T-034）、原 B5 开工登记顺延 B6、派发顺延 B7、init 模板加开关行 · 待验证起：2026-12-07 · 怎么验：跑 `grep -n "工作区脏文件检查" -A9 plugins/task/skills/loop/SKILL.md` 看到释放旧挂起、只提醒一次、只挂一条三条规则 → 在一个测试项目 backlog 写 `**requireCleanTree：** on` 并留一个未提交文件跑一轮 `/task:loop` → 确认只挂一条待决策且循环转入空闲 |
| T-025 | 看门狗 nudge→停止的宽限（现写死 40 分钟）与 3 小时硬超时改为可配置（对标 dsh 1.2.3 / 1.2.4） | 调度 | 待验证 | — | 验收：tick.sh / worker_progress.sh 读配置，缺省值不变，非法值回落默认（AI 拟，可改） · 自动交付（2026-12-07）：commits 71ea44c eac5d66 d067664 e7dbda2；验收：调度员重跑 `bash tests/run.sh tests/watchdog_limits_test.sh plugins/task/hooks/data.test.ts` PASS（插件测试 71 pass），追加跑 `bash tests/run.sh tests` 7 个 shell 测试全过；首次交付因 TEST_CMD 未覆盖 data.test.ts 被退回一次，worker 新增 tests/run.sh 统一入口；假设：配置写在 backlog 头部 `**watchdogGrace：** <分钟>`（缺省 40）与 `**workerTimeout：** <分钟>`（缺省 180），1–1440 整数，2h / 3 小时 / 小数 / 0 视为非法回落缺省、不做换算，解析放在 `worker_progress.sh --limits`、tick.sh 输出格式不变，长步骤 / IDLE / SPIN 三个阈值不在范围内，面板与写保护「疑似中断」只在 worker 在跑且 workerTimeout 超过 3 小时时按时限加 30 分钟，未改 verify_tests.sh（两处问题录为 T-035 / T-036） · 待验证起：2026-12-07 · 怎么验：跑 `bash tests/run.sh tests/watchdog_limits_test.sh plugins/task/hooks/data.test.ts` 末行「全部通过」 → 测试项目 backlog 头部写 `**workerTimeout：** 60` 后跑 `bash plugins/task/skills/loop/worker_progress.sh --limits` 应输出 `grace=2400 timeout=3600` → 改成 `2h` 再跑应输出 `timeout=10800 bad=workerTimeout` |
| T-026 | 验收证据记录测试耗时：verify_tests.sh 把交付运行 / 基线 / 重跑各自耗时写进证据文件，accept_checks.sh --evidence 写进 run.log 的 EVIDENCE 行，面板显示「测试耗时 / 任务耗时」占比 | 验收 | 待验证 | — | 目的：先拿数据判断测试是否是开发效率瓶颈，再决定是否做 T-029。脚本里已有 t_run。验收：临时仓库跑 verify_tests.sh（PASS 与 FAIL_NEW 各一次）后证据文件与 EVIDENCE 行含秒数，旧格式 EVIDENCE 行面板不报错，bun test hooks 全绿（AI 拟，可改） · 待验证起：2026-12-07 · 怎么验：在一个用 pytest 的项目里跑一轮 `/task:loop` → `grep EVIDENCE .claude/auto/run.log` 看到 `testsec=` → `/task-dash` 指标区有「测试占比」 |
| T-027 | 基线结果缓存，省掉 worker 开工基线测试：调度员验收 PASS 时记下「HEAD 去掉 .claude/ 后的树指纹 + TEST_CMD」，下个任务派发时开工版本只差 .claude/ 改动且命令相同，就在派发消息里告诉 worker 基线已验证为绿、跳过 /task:auto Step 1.4 | 验收 | 待验证 | — | 缓存由调度员写在 .claude/auto/ 下，worker 不能写，不破坏「不信 worker 自述」；worker 换了 TEST_CMD 或树指纹不符时照常跑基线。verify_tests.sh 需要基线时也可复用同一缓存的失败集合（可选）。验收：临时仓库脚本覆盖「仅 .claude 变化 → 命中」「代码变化 → 不命中」「命令不同 → 不命中」三种情形，loop / auto SKILL 写明派发消息字段与跳过条件（AI 拟，可改） · 待验证起：2026-12-07 · 怎么验：在一个项目里用 `/task:loop` 连跑两个任务 → 第一个验收 PASS 后 `cat .claude/auto/green` 有记录 → 第二个 worker 报告 `TEST_RESULT` 基线写「已验证全绿」 |
| T-028 | worker 开发中只跑相关测试：/task:auto Step 3 规定迭代时只跑改动 / 新增的测试文件，完整 TEST_CMD 范围只在 Step 4.3 门禁跑一次；init 模板与 auto 技能提示项目测试口径可用并行（如 pytest -n auto） | 调度 | 待验证 | — | 不改 TEST_CMD 的覆盖要求与调度员重跑；先确认 verify_tests.sh 能解析 xdist 输出的 FAILED 行（加一条用例覆盖）。验收：auto SKILL 有明确规则，verify_tests.sh 对 pytest -n 风格输出能正确提取失败用例名（AI 拟，可改） · 自动交付（2026-12-07）：commits 73e596b 26bbf2a；验收：调度员重跑 `bash tests/verify_tests_xdist.sh` PASS（12/12），追加跑插件套件 70 pass；假设：用例放仓库根 tests/（插件测试环境跑不了 shell，不随插件发布）、「init 模板」按 init SKILL 的 CLAUDE.md 片段理解、next SKILL 未改 · 待验证起：2026-12-07 · 怎么验：跑 `bash tests/verify_tests_xdist.sh` 末行 all passed → 看 plugins/task/skills/auto/SKILL.md Step 3「开发中只跑相关测试」「并行」两条与 Step 4.3 → `claude plugin test plugins/task` 70 pass |
| T-035 | verify_tests.sh 在开工版本跑基线时剔掉本任务新加的入口脚本（如 tests/run.sh），基线命令退化：应把入口脚本叠进基线，或判 UNVERIFIABLE | 验收 | 待验证 | — | 需求方提级（2026-12-08）：要求现在做 · 来源：衍生自 T-025（第 1 层，review 第二轮 M1）；衍生层级：1；涉及 plugins/task/skills/loop/verify_tests.sh；验收：临时仓库里任务新增入口脚本且基线有失败时，基线用同一入口跑，或明确输出 UNVERIFIABLE（AI 拟，可改） · 自动交付（2026-12-08）：commits 5b07801 8561073；验收：调度员重跑 `bash tests/run.sh tests/verify_tests_entry.sh tests/verify_tests_xdist.sh tests/verify_tests_redgreen.sh` PASS（全部通过）；假设：入口在开工提交上没有、且后面跟着开工就有的路径参数时才算新加入口，把 HEAD 版本（保留可执行位）叠进基线并输出 BASE_ENTRY:、入口本身是新测试（后面无已有路径）不叠加、叠加后基线失败只认归属到已有路径参数的用例（入口自报 / 裸用例名 / 签名按新失败算，宁可多报）、入口开工就有只是改过的不叠加、入口没提交或 HEAD 里非普通文件判 UNVERIFIABLE、被忽略的环境入口（.venv/bin/…）或越出仓库不叠加、路径带空格 / glob 字符沿用全脚本原写法未处理、未动 T-036 范围 · 待验证起：2026-12-08 · 怎么验：跑 `bash tests/verify_tests_entry.sh` 末行 all passed → 跑 `bash tests/run.sh tests` 末行「全部通过」 |
| T-036 | verify_tests.sh 先红后绿时把 TEST_CMD 的入口脚本（tests/run.sh）算成改过的测试文件，不带文件名的用例归不了属，必判 RED_GREEN_AMBIGUOUS：应把入口脚本从测试文件集合里排除 | 验收 | 待验证 | — | 需求方提级（2026-12-08）：要求现在做 · 来源：衍生自 T-025（第 1 层，review 第二轮 M3）；衍生层级：1；涉及 plugins/task/skills/loop/verify_tests.sh；验收：临时仓库里 TEST_CMD 经 tests/run.sh 跑新测试，--red-green 正确归因不报 AMBIGUOUS（AI 拟，可改） · 自动交付（2026-12-08）：commits fc65fe1 e28e219；验收：调度员重跑 `bash tests/run.sh tests/verify_tests_entry.sh tests/verify_tests_xdist.sh tests/verify_tests_redgreen.sh` PASS（全部通过）；假设：入口同时满足文件名不像测试、前面没有 --test、后面参数里有 HEAD 里的测试文件或含测试的目录（. 也算）时才算运行器，照样叠到开工提交但不进测试文件集合、fixtures / testdata / data / snapshots 下的文件不算测试、入口后面只跟数据或不带参数时仍按测试本身算、没采用「只按文件名认测试」（会认不出本仓库 tests/run.sh 写法）、原有裸用例名子串匹配可能误归属未处理（既有逻辑不在范围）、T-035 逻辑未动 · 待验证起：2026-12-08 · 怎么验：跑 `bash tests/verify_tests_entry.sh` 末行 all passed 且有「运行器入口 + 裸用例名 → 归给新测试」「node --test 第一个新测试不当运行器 → REDGREEN」两条 ok → 跑 `bash tests/run.sh tests` 末行「全部通过」 |

## P3 — 想法池

| ID | 任务 | 模块 | 状态 | 依赖 | 备注 |
|----|------|------|------|------|------|
| T-029 | 分层回归：单任务只跑受影响测试（pytest-testmon / vitest related / jest --findRelatedTests / go 改动包），每 N 个任务或循环空闲 / 停机前跑一次全量，红了只用失败用例 bisect 定位任务并 revert 挂待决策 | 验收 | 待开始 | T-026 | 只录不做：等 T-026 的数据证明测试耗时确是瓶颈再提级。代价：自动验收要等批次全量绿才关、revert 冲突要处理（AI 拟，可改） |
| T-030 | 测试超时被杀后 xdist worker 子进程可能残留：verify_tests.sh 把测试放进独立进程组，超时整组 kill | 验收 | 待开始 | — | AI 衍生 P3，只录不做 · 来源：衍生自 T-028（第 1 层，review L4）；衍生层级：1；验收：临时仓库跑一个会超时且起子进程的命令，超时后无残留进程（AI 拟，可改） |
| T-031 | posts.md 两处未核实的旧说法要标注或核实：V2EX「Claude Code 节点」、DevHunt「Category: Plugins」 | 推广 | 待开始 | — | AI 衍生 P3，只录不做 · 来源：衍生自 T-020（第 1 层，review L4）；衍生层级：1；DevHunt 一处可能随 T-021 迁移提交文字一并处理（2026-12-07：T-021 已标「未核实」，仅 V2EX 一处待办）；验收：两处要么按核实结果改写、要么标「未核实」（AI 拟，可改） |
| T-032 | `plugins/task/` 补一份 ≥40 词 README，写明会运行 osascript / notify-send / 自定义 `TASK_NOTIFY_CMD` 发通知 | 插件 | 待开始 | — | AI 衍生 P3，只录不做 · 来源：同类缺陷（T-021 核对官方目录 pre-submission-checklist 时发现）；衍生层级：1；不补 README 会被官方目录 Validate 以 README missing 拦下，H-004 提交前需要；验收：`plugins/task/README.md` 存在且 ≥40 词、写明三类外发通知方式（AI 拟，可改） |
| T-033 | 落地页 GitHub Pages 没有访问统计，`?ref=` 读不到：决定是否加无 cookie 统计（GoatCounter / Plausible 等），或让落地页把 ref 带进仓库链接 | 推广 | 待开始 | — | AI 衍生 P3，只录不做 · 来源：衍生自 T-022（第 1 层，同类缺陷）；衍生层级：1；涉及 docs/index.html，加第三方统计属外部依赖需需求方拍板；验收：落地页能按 ref 区分来源，或文档写明不做的理由（AI 拟，可改） |
| T-034 | 心跳指纹加入工作区脏文件清单：挂着「派发前工作区有未提交文件」时，清理工作区就能唤醒循环，不必再回复 qtask | 调度 | 待开始 | — | AI 衍生 P3，只录不做 · 来源：衍生自 T-024（第 1 层，review M2）；衍生层级：1；涉及 plugins/task/skills/loop/tick.sh；验收：临时仓库里挂起后清理工作区，下次 tick.sh 输出 ACT（AI 拟，可改） |

---

## 待决策

> 自动循环遇到需要你拍板的问题时挂在这里，然后跳去做别的任务。回答方式：在调度会话里直接说「T-0NN 选 A」，或终端 `qtask -d T-0NN "选 A，理由…"`。你答复后任务自动回到排队。

| 任务 | 问题 | 选项（推荐在前） | 挂起时间 |
|------|------|-----------------|---------|
| — | 暂无 | | |

---

## 人工阻塞事项

> 需要你（人）动手才能推进的，AI 无法代劳。这里的条目会阻塞对应任务。

| 编号 | 描述 | 阻塞的任务 | 状态 |
|------|------|-----------|------|
| H-001 | 用全屏布局（`CLAUDE_CODE_NO_FLICKER=1 claude`，终端 ≥110 列）重开会话，`/task-dash` 确认面板停靠在右侧 | T-001 | 已解决（2026-11-16 需求方确认右侧停靠正常） |
| H-002 | 用 T-019 的脚本录制 demo GIF（≤5MB）提交到 `docs/assets/demo.gif`，取消 README 两版顶部注释 | H-005（前置：T-019） | 待处理 |
| H-003 | 推送 tag v0.3.13 并发布 Release | — | 已解决（2026-12-03 AI 经需求方授权代为发布） |
| H-004 | 按 T-021 材料提交被动收录渠道：Anthropic 官方目录（付费账号）、claudemarketplaces.com（先搜是否已收录）、awesome-claude-code Issue 表单（须真人、只试一次）（composio-community PR 已由 AI 提交：https://github.com/composio-community/awesome-claude-plugins/pull/901 ，该仓库 691 个 PR 未合，收录概率低）材料见 `docs/promo/submissions.md`；官方目录需付费账号，且提交前要先补 `plugins/task/README.md`（T-032），否则 Validate 报 README missing | —（前置：T-021、T-032） | 待处理 |
| H-005 | 按 T-022 排期在各渠道发帖 / 投稿，并记录数据 | —（前置：T-018、T-022、H-002） | 待处理 |

---

## ID 分配规则

- 格式 `T-NNN`，三位数字，全局递增，**永不复用**（即使任务取消）
- 下一个可用 ID：**T-037**（AI 录入后须更新此行）
- 人工阻塞事项用 `H-NNN`，下一个可用：**H-006**
