# 开发进度流水（Dev Progress）

> **已完成任务的归档。** 每个任务消化完毕后从 `backlog.md` 移到这里，追加在最上方（倒序）。
> 这是「做过什么」的可追溯记录，也是需求方回顾交付节奏的依据。

**统计：** 已归档 23 项 · 打回 1 次

---

## 记录格式

每条记录必须包含：任务 ID / 完成日期 / 一句话结论 / commit 列表 / 门禁结果 / 遗留项。
不写实现细节 —— 细节在 commit message 里。

```markdown
### T-NNN 任务标题
**完成：** YYYY-MM-DD · **优先级：** PN · **模块：** XXX
**结论：** 一句话说清做了什么、现在能用了吗。
**Commits：** `abc1234` 主实现 · `def5678` review 修复
**门禁：** code-reviewer 发现 H×1/M×2，H+M 已修，L×1 跳过（原因）· 测试 123 项全绿
**遗留：** 无 / 或列出转为新任务的 ID
```

---

## 2026-12

### T-039 对照 pstack 做 token 与工程化优化，发布 0.4.0
**完成：** 2026-12-09 · **优先级：** P1 · **模块：** 插件内核（hooks / loop / shared）
**结论：** 参考 cursor/plugins 的 pstack，先修三类结构性问题：派发锁（钩子按 agentId 记录派发，同一时间只放行一个 worker、一个 nonce 只派一次、派出成功后补 agent/output 到 current）、调度员与 worker 上下文瘦身（`pool.sh` 替代整篇 backlog 与 next 技能，少走分支拆成 DIRTY/TESTS/FILES.md，共用规则集中到 `shared/`）、worker / 审查按角色选模型（`workerModel` / `reviewerModel`，起不来时回退会话模型）。升 0.4.0 作 token 节约里程碑。
**Commits：** `e603106` 派发锁 · `597a664` 上下文瘦身 · `25bf46c` 模型分级 · `8a5d4ab` 发布 0.4.0；review 修复 `1d00aa1`、`d3d0817`、`f17c9e3`
**门禁：** code-reviewer 三轮：派发锁 H1（叫停后继续被当重复派发）、H2+M1–M5（派发记录改为派出后由钩子写）、模型设置 M1（不可用的模型回退）；全部已修 · 全量测试通过，新增 pool/evidence 两组
**遗留：** 第 7 条并行 worker 未做（需求方决定先不做）；第 6、14 条核实后不做（完整测试实际只跑两遍；看门狗本就看产出）
**关闭方式：** 需求方确认（直接实施，未走待办池）

### T-040 自动验收脚本化、审查只报能复现的问题、新增 /task:reflect，发布 0.4.1
**完成：** 2026-12-09 · **优先级：** P1 · **模块：** loop / shared / reflect
**结论：** `auto_accept.sh` 把 VERIFY §2 的自动验收判定做成脚本（输出 `AUTO a|b|c` 或 `AUTO no <原因>`），调度员交付不再读 VERIFY.md；审查要求改为只报本次改动引入的问题、High/Critical 附复现，复现不了的写「未复现」、任务交人判断；新增 `/task:reflect`（`reflect_data.sh` 取数 + 只读报告 + 批准后录任务，插件层建议只在插件源码在本仓库时录入）。升 0.4.1。
**Commits：** `cabb839` 自动验收与审查要求 · `f94429a` /task:reflect · `84b5215` 发布 0.4.1；review 修复 `2cbd5a9`、`7036a7e`
**门禁：** code-reviewer 两轮：自动验收脚本有多处比原文宽（DERIVED 级别写法漏判、未复现的发现被放过、多报告块取错、`非自动` 误命中），全部按宁严勿宽修好；reflect 的插件层建议在用户项目里无法落地（H1），改为只作反馈 · 全量测试通过，新增 auto_accept/reflect_data 两组
**遗留：** 无
**关闭方式：** 需求方确认（直接实施，未走待办池）

### T-041 修「怎么验」命令被切坏，附 0.4.1 vs 0.3.16 实测，发布 0.4.2 / 0.4.3
**完成：** 2026-12-10 · **优先级：** P1 · **模块：** 备注解析 / 验收 / 报告
**结论：** 实测发现 `verify_split.sh` 会把命令里的 `;` 换成逗号、`accept_checks.sh --def` 会在带 `;` 的验收标准处冻结出截断的定义。改为命中反引号内的分隔符不切（面板、冻结定义、reflect 三处同口径），落单反引号整条不保护并对关键子句整条兜底，`verify_split.sh` 不再写落单的反引号。同批完成 0.4.1 与 0.3.16 的对照实测并把报告存进 `docs/reports/`，按审查意见改正了花费口径（$3.66 vs $5.93）。
**Commits：** `a9e7df0` 反引号内不切 · `75398ba` 发布 0.4.2 + 报告 · `d08ef68` 回退修复与报告改正 · `4da1851` 发布 0.4.3
**门禁：** code-reviewer 两轮：0.4.2 引入回退（落单反引号配对会吞掉「外部验证：」「默认通过：否」，可能让该人看的任务被自动关闭）已修；报告把累计花费相加、worker 缓存减半归因错误已改正 · 全量测试通过，新增 note_clauses 一组，verify_split/reflect_data/data.test 扩用例
**遗留：** 报告列出的待补验证（真实任务上的自动关闭路径、模型分级实测、多轮取中位数）
**关闭方式：** 需求方确认（直接实施，未走待办池）

### T-038 发布插件 0.3.16
**完成：** 2026-12-08 · **优先级：** P1 · **模块：** 发布
**结论：** CHANGELOG Unreleased 改为 0.3.16 段，plugin.json 升 0.3.16，推广文档对齐版本与能力清单同步，新增 release_version_test.sh 核对版本三处一致；未打 tag、未 push；需求方验收通过。
**关闭方式：** 需求方确认
**Commits：** `ba1012c` 主实现 · `dfc266a` review 修复
**门禁：** code-reviewer 0H/0M，L 修 2、L×1 跳过（不强制能力清单必有当前版本行）· 调度员重跑 `bash tests/run.sh tests` PASS（625 例）
**遗留：** 落地页 / posts.md 未为 0.3.16 补文案（需求方接受）
**验收证据：** 开工提交 `665dc74` · 定义指纹 `f638df258d512c53` · 测试 PASS

    ok   全角空格（UTF-8 locale）
    ok   缺省：开工 2h58m 不超时
    ok   缺省：开工 3h 超时
    ok   workerTimeout 60：开工 61 分钟超时
    ok   workerTimeout 600：开工 3h 不超时
    ok   非法 workerTimeout 按缺省 3h 超时
    ok   缺省：催促后 39 分钟继续等
    ok   缺省：催促后 40 分钟停掉
    ok   watchdogGrace 20：催促后 21 分钟停掉
    ok   watchdogGrace 90：催促后 40 分钟继续等
    ok   非法 watchdogGrace 按缺省 40 分钟停掉
    
    全部通过
    
    全部通过

### T-037 测试类验收全交给机器（自动验收规则 c）
**完成：** 2026-12-08 · **优先级：** P1 · **模块：** 验收
**结论：** worker 报告拆成 VERIFY_MACHINE / VERIFY_HUMAN，新增 verify_split.sh；机器可验全过且无需人判断项、无 [行为] 假设、非 P0、未改界面文件时按规则 c 自动验收，否则「怎么验」只列人要看的；需求方验收通过（随后要求发新版本 → T-038）。
**关闭方式：** 需求方确认
**Commits：** `407c782` 主实现 · `f5b80ac` 文档 · `6aa35fd` review 修复
**门禁：** 调度员重跑 `bash tests/run.sh tests` PASS（9 支 shell 测试，含 verify_split_test.sh 46 例）；review L1 跳过（VERIFY_MACHINE 内容不校验）
**遗留：** 无
**验收证据：** 开工提交 `42d090c` · 定义指纹 `2618e9ddf7e597e2` · 测试 PASS

    ok   全角空格（UTF-8 locale）
    ok   缺省：开工 2h58m 不超时
    ok   缺省：开工 3h 超时
    ok   workerTimeout 60：开工 61 分钟超时
    ok   workerTimeout 600：开工 3h 不超时
    ok   非法 workerTimeout 按缺省 3h 超时
    ok   缺省：催促后 39 分钟继续等
    ok   缺省：催促后 40 分钟停掉
    ok   watchdogGrace 20：催促后 21 分钟停掉
    ok   watchdogGrace 90：催促后 40 分钟继续等
    ok   非法 watchdogGrace 按缺省 40 分钟停掉
    
    全部通过
    
    全部通过

### T-036 verify_tests.sh 先红后绿时运行器入口不算改过的测试文件
**完成：** 2026-12-08 · **优先级：** P2 · **模块：** 验收
**结论：** `--red-green` 下入口脚本（如 tests/run.sh）后面跟测试文件 / 测试目录时只当运行器：照样叠进开工提交，但不进测试文件集合，裸用例名能归给唯一的新测试，不再必判 RED_GREEN_AMBIGUOUS；需求方验收通过。
**关闭方式：** 需求方确认
**Commits：** `fc65fe1` 主实现 · `e28e219` review 修复
**门禁：** code-reviewer H×1 已修（node --test 第一个新测试被误当运行器）· 调度员重跑 verify_tests_entry / xdist / redgreen 全过，需求方另跑 `bash tests/run.sh tests` 全部通过
**遗留：** 无（原有裸用例名子串匹配可能误归属，既有逻辑未处理）
**验收证据：** 开工提交 `336198b` · 定义指纹 `31f0f0074f6ee7a3` · 测试 PASS

    ok   没标红转绿 → REDGREEN no
    all passed

    全部通过

### T-035 verify_tests.sh 基线用本任务新加的入口脚本跑
**完成：** 2026-12-08 · **优先级：** P2 · **模块：** 验收
**结论：** TEST_CMD 入口脚本开工提交上没有、后面跟开工就有的路径时，把 HEAD 版本（保留可执行位）叠进基线并输出 BASE_ENTRY:，基线不再退化；入口没提交或非普通文件判 UNVERIFIABLE；需求方验收通过。
**关闭方式：** 需求方确认
**Commits：** `5b07801` 主实现 · `8561073` review 修复
**门禁：** 调度员重跑 verify_tests_entry / xdist / redgreen 全过，需求方另跑 `bash tests/run.sh tests` 全部通过
**遗留：** 无（路径带空格 / glob 字符沿用原写法未处理）
**验收证据：** 开工提交 `e775650` · 定义指纹 `423170226b8e5960` · 测试 PASS

    ok   没标红转绿 → REDGREEN no
    all passed

    全部通过

---

## 2026-11

### T-016 中位周期计入带括号的 FAILED
**完成：** 2026-11-18 · **优先级：** P2 · **模块：** task/数据
**结论：** 中位周期的结果行判定统一改用 runOutcome，`FAILED（超时）→阻塞` 这类带括号的失败也结束一次运行并计入周期；需求方验收通过。
**Commits：** `d094996` 主实现 · `a1aff6f` review 修复 · `b397390` 版本 0.3.10
**门禁：** code-reviewer M×1 已修（无 DISPATCH 不重复计用例改用独立最小日志），L×1 跳过（括号原因含 → 时截错，现有原因不含箭头）· claude plugin test 57 项全绿
**遗留：** 无

### T-015 一次通过率按 REJECTED 判打回
**完成：** 2026-11-18 · **优先级：** P2 · **模块：** task/数据
**结论：** 一次通过率改按 run.log 的 REJECTED 行判定打回，打回后重新派发不再漏计，旧日志回退原规则；README 中英文口径同步；需求方验收通过。
**Commits：** `91a960c` 主实现 · `448cb71` review 修复 · `b397390` 版本 0.3.10
**门禁：** code-reviewer 0H/0M，L 修 2、L×1 跳过（isDelivered 与 runOutcome 写法不一致，现格式不触发）· claude plugin test 56 项全绿
**遗留：** 无

### T-014 人工度量：人工介入、决策等待、回滚率
**完成：** 2026-11-18 · **优先级：** P2 · **模块：** task/数据
**结论：** 面板指标区与 `/task:status` 新增人工介入次数、决策等待中位数、回滚率（对照 refs/auto-failed），无数据显示 —；loop 写 DECIDED/REJECTED/ROLLBACK 行；需求方验收通过。
**Commits：** `045b6cd` 主实现 · `8f2e058` review 修复 · `b397390` 版本 0.3.10
**门禁：** code-reviewer H×1 + M×3 全修，L2 转衍生 · claude plugin test 48→55 全绿（pane.test tile 数 8→11 属新增指标）
**遗留：** → T-015（review H1 同类缺陷）· → T-016（review L2）

### T-013 /task:status T-0NN 单任务时间线
**完成：** 2026-11-18 · **优先级：** P2 · **模块：** task/技能
**结论：** `/task:status T-0NN` 按时间升序串起 run.log 流水、本分支提交、失败留存、决策/inbox 答复、归档与父/衍生任务，查不到 ID 明确提示，不带参数行为不变；需求方验收通过。
**Commits：** `6d36a01` 主实现 · `0ff7724` review 修复 · `b397390` 版本 0.3.10
**门禁：** code-reviewer M×4 全修、L 修 5 · claude plugin test 48 项全绿
**遗留：** 无

### T-012 任务行展开详情重新排版
**完成：** 2026-11-18 · **优先级：** P1 · **模块：** task/面板
**结论：** 展开区改为对齐字段卡片（标题全文、模块/依赖/衍生自/验收/备注分行，标签等宽、值悬挂折行），按值区宽度预折行、中文逐字可断不再留大片空白；需求方验收通过。
**Commits：** `7291468` 主实现 · `0bc3939` review 修复 · `e423659` 折行反馈修复 · `f9344a7` review 修复 · `e7c905d` 版本 0.3.6
**门禁：** code-reviewer 审查后修复（备注去重只去相同验收子句、跨卡标签等宽、emoji/扩展区汉字按双宽计）· 用例全绿
**遗留：** 无

### T-009 直接工作在面板中体现
**完成：** 2026-11-18 · **优先级：** P3 · **模块：** task/面板
**结论：** 无循环时面板/状态行显示「子代理 N 个运行中」与「会话执行中」（主会话 turn 忙碌），不再误显示纯「空闲」；打回一次后重做，需求方验收通过。
**Commits：** `504e838` `4439a0b` 首版 · `d8babf9` 重做 · `6aad691` review 修复 · `e2948aa` `1cdc359` 子代理空行修复
**门禁：** code-reviewer 审查后修复（忙碌标记按 turnId 配对、并发状态行只写最新、session.start 不清标记）· 38 项测试全绿
**遗留：** 无

### T-011 窄面板任务行状态标签折成竖条
**完成：** 2026-11-17 · **优先级：** P1 · **模块：** task/面板
**结论：** 状态标签与优先级/ID 固定宽度，只有标题让位截断，窄面板任务行保持一行高；去掉标题行「刷新」按钮；需求方验收通过。
**Commits：** `62bc07b` 主实现 · `f4a1a5c` review 修复 · `f160720` 版本 0.3.4
**门禁：** code-reviewer 审查后修复（标签定宽不超剩余列宽、带后缀状态窄处只显示状态名）· 31 项测试全绿
**遗留：** 无

### T-010 右侧面板视觉升级
**完成：** 2026-11-17 · **优先级：** P2 · **模块：** task/面板
**结论：** 当前任务圆角卡片、指标小卡、彩色状态标签、分区标题配色上线；需求方实测通过。
**Commits：** `1d4d7de` 主实现 · `e041bd3` review 修复 · `69d6111` 版本 0.3.3
**门禁：** code-reviewer 审查后修复（标签宽度回退、浅色主题可读等）· 面板用例全绿
**遗留：** 状态列窄宽度折行 → T-011；展开详情排版 → T-012

### T-008 面板卡在 Loading / 状态行陈旧
**完成：** 2026-11-17 · **优先级：** P1 · **模块：** task/面板
**结论：** 首次读取失败/超时显示错误而非永久 Loading，新模块必写状态行覆盖旧实例；需求方确认未再复现。
**Commits：** `2116518` 主实现 · `cab4d90` review 修复 · `2b845ee` 版本 0.3.2
**门禁：** code-reviewer 审查后修复（放弃的读取不写快照、定时器自愈等）· 用例全绿
**遗留：** 无

### T-007 非全屏下 /task-dash 输出完整文字快照
**完成：** 2026-11-16 · **优先级：** P1 · **模块：** task/UI
**结论：** 非全屏时把完整仪表盘作为命令输出打进对话，`report [all]` 显式输出；需求方实测通过。
**Commits：** `03ce099` 主实现 · `f4f7244` review 修复
**门禁：** code-reviewer 0C/0H/2M/3L，M 全修（提示原因区分、参数宽松匹配）· 24 tests 全绿
**遗留：** 无

### T-006 界面语言跟随操作系统
**完成：** 2026-11-16 · **优先级：** P2 · **模块：** task/UI
**结论：** 面板/状态行/提醒中英双语，判定顺序 设置 > LC_ALL > macOS 系统语言 > LC_MESSAGES > LANG > runtime；本机显示中文。
**Commits：** `2ac14df` 主实现 · `abecc55` review 修复
**门禁：** code-reviewer 0C/2H/3M/5L（含 T-005），H/M 全修，L4 繁体显示简体跳过 · 23 tests 全绿
**遗留：** 无

### T-005 task-* 技能与面板合并为 task 插件
**完成：** 2026-11-16 · **优先级：** P2 · **模块：** task/发布
**结论：** 6 个技能迁入插件（/task:*），路径改 ${CLAUDE_PLUGIN_ROOT}，去全局 CLAUDE.md 依赖，仓库改名 qiqll/claude-task；需求方已安装并删旧技能。
**Commits：** `2ac14df` · `abecc55`
**门禁：** 同 T-006
**遗留：** 无

### T-004 打包为 marketplace 并公开发布
**完成：** 2026-11-16 · **优先级：** P2 · **模块：** task/发布
**结论：** github.com/qiqll/claude-task 公开，/plugin install task --marketplace qiqll/claude-task 可装。
**Commits：** `63dd0c4` · `e3948cf` · `93644ec` review 修复
**门禁：** code-reviewer 0C/0H/1M/6L，全修
**遗留：** 无

### T-003 面板 review Low 遗留项
**完成：** 2026-11-16 · **优先级：** P2 · **模块：** task/UI
**结论：** 新录入待决策/阻塞也提醒、列表 key、标题显示项目名、反引号不配对容错。
**Commits：** 随 `63dd0c4` 入库
**门禁：** code-reviewer 0C/0H/2M/2L，M 已修，L 双反引号切列跳过
**遗留：** 无

### T-002 面板 code-review High/Medium 修复
**完成：** 2026-11-16 · **优先级：** P1 · **模块：** task/数据
**结论：** Agent 标签按 id 匹配、疑似中断状态、内容签名免重绘、读取看门狗、指标口径修正（去重/按任务一次通过/交付率）。
**Commits：** 随 `63dd0c4` 入库
**门禁：** code-reviewer H×2 M×5 全修
**遗留：** 无

### T-001 摘要移到输入框下方状态行，仅可停靠时开面板
**完成：** 2026-11-16 · **优先级：** P1 · **模块：** task/UI
**结论：** 删除输入框上方横条改 $.ui.status；全屏宽终端面板停靠右侧（H-001 已确认）。
**Commits：** 随 `63dd0c4` 入库
**门禁：** 随 T-002 审查
**遗留：** 无

### T-042 心跳闸门：NOOP 心跳零请求、4 分钟保温、空闲自动停机（发布 0.4.4）

- **需求：** 运行一段时间的心跳单次请求可达 110k token，成本过大；分析后定方案 P1（插件 mod 的 prompt.submit 闸门），P0（1h 缓存 TTL）不做。
- **实测（改造前）：** 40 小时调度员会话 124 次心跳、117 次判定全为 NOOP，每次都是整段冷写（92–132K），共 $56 / 会话 $192。
- **交付：** 钩子先跑 tick.sh，NOOP 丢弃（零请求、不进对话）；WARM/ACT 原样放行，结论经 `.claude/auto/tick-hook` 交给同轮再跑的 tick.sh；worker 在跑 60 分钟内、review_pending、刚空闲前 2 次保温；`idleStop`（缺省 120 分钟）空闲自动停机；心跳 cron 改 `*/4`。
- **顺带修复：** 手打 `/task:loop` 从不登记调度员（斜杠命令到 turn.start 时已展开、也不经 Skill 工具，新 clone 无 `.claude/auto` 也不登记）——写保护与 autoClear 同受影响；他会话循环在跑时改挂 `dispatcher-pending`，本回合写出 START 才接任。
- **实测（改造后）：** 丢弃心跳 0 请求、cron 照常触发；2 次保温各撞 1 次冷未命中（本机 646 次短间隔请求基线 3.6–6.5%）；空闲 20 分钟 `ACT stop` 复核后停机。
- **未做：** 63k 固定底座压缩（另开）；L1/L3/L5 边角项。
- **Commits：** `d9a556c` 功能 · `edf77f1` review 修复 · `ff7e2f1` 实测修复 · `a5b8d23` review 修复 · `23eabf8` 合并 · `9912b07` 发版
