# 运行文件一览（loop 调度员：要查某个文件谁写、做什么时 Read）

| 文件 | 谁写 | 作用 |
|------|------|------|
| `.claude/backlog.md` / `dev-plan.md` / `dev-progress.md` | **只有调度员** | 任务池、排期、归档（worker 不碰） |
| `.claude/inbox/*.md` | 需求方（终端 `qtask`，安装见插件 README；或你代写） | 新任务 / 决策答复投递，调度员单点合并 |
| `.claude/auto/current` | 调度员 | 当前派发的状态机，`key=value` 每行一个（见下） |
| `.claude/auto/run.log` | 调度员 | 每任务一行运行流水 |
| `.claude/auto/STOP` | 需求方 / 调度员 | 存在 = 当前任务做完后停机 |
| `.claude/auto/notified` | `notify.sh` | 已发通知的去重键（不用手动维护） |
| `.claude/auto/dispatcher` | 插件钩子 | 调度员会话 id（不用手动维护） |
| `.claude/auto/dispatcher-pending` | 插件钩子 | 另一会话的循环还在跑时，本会话的 `/task:loop` 先记在这里，本回合写出 START 才接任调度员，否则作废（不用手动维护） |
| `.claude/auto/dispatched` | 插件钩子 | 最近一次派出成功的 worker：`nonce=` `agent=` `output=`；同一口令不再放行，它没结束时不放行新派发（不用手动维护） |
| `.claude/auto/verify-checked` | 调度员 | 当天已做过待验证到期检查的日期（`date +%F`） |
| `.claude/auto/dirty-warned` | 调度员 | 上次提醒过的工作区脏文件清单（B5），同一批不重复提醒 |
| `.claude/auto/idle-sig` | `tick.sh --mark-idle` | 进入空闲时 backlog / dev-plan 的指纹；没变心跳就不唤醒你 |
| `.claude/auto/idle-since` | `tick.sh --mark-idle` | 进入空闲的时间（秒）；超过 backlog 的 `idleStop`（缺省 120 分钟）心跳以 `ACT stop` 叫你停机 |
| `.claude/auto/idle-warm-n` | `tick.sh` | 刚闲下来已保温的次数，满 2 次后空闲心跳直接丢弃；`--mark-idle` 清零 |
| `.claude/auto/tick-hook` | `tick.sh`（插件心跳钩子调用时） | 钩子判出 `WARM` / `ACT` 的结论；同一次心跳你再跑 tick.sh 时取用一次后删除，120 秒后作废 |
| `.claude/auto/def` | `accept_checks.sh --def` | 派发时冻结的任务定义（优先级 / 标题 / 验收 / 验收方式 / 外部验证），被改时照它恢复 |
| `.claude/auto/green` | `verify_tests.sh` | 绿基线缓存：哪些测试命令在哪份代码上刚验证全绿（只认本次循环内、12 小时内的），派发时用 `verify_tests.sh --green` 查 |
| `.claude/auto/checks` | 调度员（`accept_checks.sh` 输出 tee） | 本次验收的机器检查结论，给 `auto_accept.sh` 读；删 current 时一起删 |
| `.claude/auto/report` | 调度员 | 本次验收的 worker 报告块原文，C1 第 3 步给 `verify_split.sh` 读；删 current 时一起删 |
| `.claude/auto/evidence/T-0NN.*` | `verify_tests.sh` / `accept_checks.sh --evidence` | 验收证据（开工提交、定义指纹、测试结论与输出尾部），归档时抄进 `dev-progress.md` 后删除 |
