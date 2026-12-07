# 收录渠道提交材料（可直接粘贴）

渠道清单、门槛、核实状态以 [LAUNCH.md §6](LAUNCH.md#6-插件目录与发布渠道) 为准，本文只放「提交时往表单里填什么」。口径来自 [messaging.md](messaging.md)，对齐 0.3.15（以 `plugins/task/.claude-plugin/plugin.json` 为准），不越过「诚实边界」：不写并行、不写全自动验收、不写「上架后在 Discover 里能搜到」。

- 字段名照抄各渠道表单 / 页面上的原文（英文表单保留英文字段名），字段来源写在每节开头；「字段核实」写的是 2026-12-07 读表单 / 页面的结果，「未核实」的提交前自己点进去对一遍。
- 通用信息：仓库 https://github.com/qiqll/claude-task ；落地页 https://qiqll.github.io/claude-task/ ；作者 qiqll（https://github.com/qiqll ）；MIT；安装 `/plugin install task --marketplace qiqll/claude-task`。
- 每个渠道只提交一次；被拒或没选上不要重投。

## 被动收录（LAUNCH §6.1）

### Anthropic 官方插件目录

字段来源：https://claude.com/docs/plugins/submit （提交步骤）、https://claude.com/docs/plugins/pre-submission-checklist 。字段核实：已核实（官方文档，2026-12-07）。

**提交前必须先处理（否则 Validate 会 Blocks）：** `plugins/task/` 目录里没有 README。官方要求插件目录内有 ≥40 词的 README（代码块里的词不算），缺了报 **README missing**。LICENSE 已满足：checklist 原文「Add a `LICENSE` file to the plugin folder, or set `license` in `plugin.json`」，`plugin.json` 已有 `license: MIT`。另外两条可能被转人工审（Policy hold，不是拒绝）：插件名 `task` 是通用词；`skills/loop/notify.sh` 默认调用本机 `osascript` / `notify-send` 发通知，用户设了 `TASK_NOTIFY_CMD` 时会把通知标题和消息交给该自定义命令（如 ntfy / webhook 脚本，可能发往外部服务），README 里要把这两种都写明。

其他门槛（LAUNCH §6.1）：需付费 Claude 计划；仓库上线前须公开；每组织 24h 最多 10 次提交（草稿和撤回也算）。

入口：https://claude.ai/directory/manage → **Submit new** → What would you like to submit? 选 **Plugin bundle**。

| 步骤 | 字段 | 填写 |
|---|---|---|
| Source | Repository | `qiqll/claude-task` |
| Source | Plugin path | `plugins/task` |
| Source | Branch or tag | 留空（文档：「Leave the field empty to follow the repository's default branch」，即 `main`） |
| Source | → **Validate** | 有 Blocking 就修完 push 后 **Re-validate** |
| Listing details | （只读，取自 `plugin.json` 和 README） | 要改就改仓库文件再 Validate |
| Data handling | whether the plugin reads or stores personal data | 否（建议：任务内容以 Markdown 写在用户自己仓库的 `.claude/` 下，插件不上传） |
| Data handling | whether it sends data to services other than its declared connectors | 默认否；但要如实说明：插件本身不发网络请求，用户可自行配置 `TASK_NOTIFY_CMD`（默认不设），把通知标题和消息交给自定义命令发出。代码上下文经 Claude Code 本身发往 Anthropic，不是插件额外发出的 |
| Data handling | how long it keeps data | 留在用户仓库的文件里，由用户自己删改 |
| Data handling | whether it's intended for people under 18 | 否 |
| Compliance | contact email | 你能收到 Anthropic 审核邮件的地址 |
| Compliance | four acknowledgements | 全选（文档没列四项原文，提交时逐条读一遍） |
| Review and submit | How new versions reach the directory | **GitHub push webhook**（文档：selected by default；设 webhook 需仓库 admin 权限）；没有 admin 权限选 **Scheduled check only** |

Data handling 的字段名是官方文档对四个问题的转述（表单原句以门户为准），答案是按 2026-12-07 的代码给的建议，提交前按实际再核对一遍。

### ↳ 上架后可见性

不用提交。上架后进的是社区 marketplace `claude-community`，用户要手动 `/plugin marketplace add anthropics/claude-plugins-community` 才能看到，不会默认出现在 Discover。

### ↳ anthropics/claude-plugins-official、claude-plugins-community 仓库

不用提交，也不要提 PR（不接受 PR，community 是只读镜像，PR 会被自动关闭）。

### claudemarketplaces.com

字段来源：站点 https://claudemarketplaces.com/llms-full.txt 「How to submit a listing」。字段核实：依据 `llms-full.txt`（2026-12-07 读到；主站页面没打开）。

1. 先搜：https://claudemarketplaces.com/search?q=claude-task ，已收录就不用提交。
2. 没有就打开预填链接（GitHub 登录，真人提交；站点写明 agent 不应代为提交或付费）：

```
https://claudemarketplaces.com/submit?repo=https://github.com/qiqll/claude-task&type=marketplace
```

| 字段 | 填写 |
|---|---|
| URL | `https://github.com/qiqll/claude-task`（必须是 `https://github.com/<owner>/<repo>` 形式） |
| type | `marketplace`（仓库根有 `.claude-plugin/marketplace.json`；可选值 skill / mcp / marketplace） |

免费排队即可（队列 >1000 条）；$9 加急是可选项，不付费不影响收录。README 不得链到仓库内的安装包 / 二进制（当前没有）。

### awesome-claude-code

字段来源：https://github.com/hesreallyhim/awesome-claude-code/blob/main/.github/ISSUE_TEMPLATE/recommend-resource.yml 。字段核实：已核实（表单模板，2026-12-07）。

入口：https://github.com/hesreallyhim/awesome-claude-code/issues/new?template=recommend-resource.yml （只能网页表单，不接受 PR 和 `gh` CLI；只试一次；按 LAUNCH §6.3，等有一些真实用户 / star 后再提）。

| 字段 | 填写 |
|---|---|
| Display Name | `claude-task` |
| Category | `Agent Orchestration > SDLC`（表单是下拉框，没有 Plugins 选项；不合适就选 `Agent Orchestration`） |
| Link | `https://github.com/qiqll/claude-task` |
| Author Name | `qiqll` |
| Author Link | `https://github.com/qiqll` |
| Description | 见下（1–3 句，描述性、不推销、不对读者说话，10–500 字符，不要 emoji） |
| Checklist | 前五项亲自做到后勾选；**最后一项「Do not check the following box」不要勾** |

Description：
```
Claude Code plugin that keeps a Markdown backlog in the repo and works through it one task at a time: a dispatcher hands each task to a fresh background worker agent, runs a review gate, and re-runs the tests itself before the task waits for human verification. It flags weakened tests (deleted cases, new skips, fewer assertions), parks high-risk choices for a human decision, rolls back failed attempts, and never runs on main or pushes.
```

### composio-community/awesome-claude-plugins

已由 AI 提交：https://github.com/composio-community/awesome-claude-plugins/pull/901 （2026-12-07 状态 open；该仓库积压 PR 多，收录概率低）。不要重复提 PR，下面是 PR 里的内容，供跟进评论时对照。

字段来源：仓库 README「Contributing」（默认分支 `master`）。字段核实：已核实（README，2026-12-07）。

- 位置：README `### Developer Productivity` 一节加一行
- 条目：
```
- [claude-task](https://github.com/qiqll/claude-task) - Backlog-driven task loop. A dispatcher sends each task to a fresh background worker agent, re-runs the tests itself, flags weakened tests (deleted cases, new skips, fewer assertions) and asks before high-risk changes. Live side pane and status line; never pushes or works on main. ([Website](https://qiqll.github.io/claude-task/))
```
- PR 标题：`Add claude-task to Developer Productivity`

Contributing 写的是「加插件文件夹 + 改 README」，PR 只改了 README（同节已有外链条目，如 CCHub）。维护者要求加文件夹再补。

### claudemarketplace.net

字段来源：https://www.claudemarketplace.net/submit 「What to include」。字段核实：已打开（页面字段清单，2026-12-07）。

提交方式：页面上的 **Submit a listing** / **Message us**（邮件按钮会预填下面这些字段）。和 claudemarketplaces.com 不是同一个站。

| 字段 | 填写 |
|---|---|
| Name | `claude-task` |
| One-line summary（约 15 词） | `Backlog loop for Claude Code: fresh worker agents deliver tasks, the dispatcher re-runs your tests, then you verify.` |
| Longer description | 链 README：`https://github.com/qiqll/claude-task#readme` |
| Install command | `/plugin install task --marketplace qiqll/claude-task` |
| Repository URL / product page | `https://github.com/qiqll/claude-task` 、`https://qiqll.github.io/claude-task/` |
| Documentation link | `https://github.com/qiqll/claude-task#readme` |
| Logo（SVG / PNG ≥128px） | `docs/assets/og.png`（1200×630，没有方形 logo；对方要方图再另做） |
| Suggested category | Plugin Marketplaces |

### davila7/claude-code-templates

暂不提交。只收单个组件（agents / commands / skills / hooks…，一个 PR 一个组件），整插件提交流程未见；本插件的 skill 依赖插件内脚本和 hooks，拆成单组件不能独立工作。

### ccplugins/awesome-claude-code-plugins

字段来源：仓库 README「Contributing」「Marketplaces」。字段核实：已核实（README，2026-12-07）。价值低（8 月后未更新），有空再提。

PR 到 https://github.com/ccplugins/awesome-claude-code-plugins ，在 `## Marketplaces` 一节按现有格式加一行（该节条目写的是 `/plugin marketplace add`，所以这里不用 `/plugin install`）：
```
- [claude-task](https://github.com/qiqll/claude-task) - Backlog-driven task loop: a dispatcher hands each task to a fresh worker agent and re-runs the tests itself before handing the task back for human verification. Install via `/plugin marketplace add qiqll/claude-task`.
```

### quemsah/awesome-claude-plugins

不用提交：按 star 自动排 Top 100，star 够了自然进。

### claude-plugins.dev

不用提交：站点 402 DEPLOYMENT_DISABLED，疑似下线。

## 主动推广里需要填表 / 投稿的渠道（LAUNCH §6.2）

社区帖子（Show HN、Reddit、V2EX、掘金、X 等）的文字在 [posts.md](posts.md)。

### HelloGitHub

字段来源：https://hellogithub.com/periodical 右上「提交项目」弹窗（页面内嵌文案）。字段核实：已核实（表单字段与字数限制，2026-12-07）；收录门槛未核实（偏有趣、入门级）。需登录。

| 字段 | 填写 |
|---|---|
| 项目地址 | `https://github.com/qiqll/claude-task`（仅接受 GitHub 开源项目） |
| 标题（一句话，5–50 字） | 见下 |
| 描述（10–300 字符） | 见下 |

标题：
```
让 Claude Code 自己加班的任务池插件
```

描述：
```
Claude Code 插件。需求用口语丢进仓库里的 Markdown 任务池，调度员把每个任务派给全新上下文的后台 agent 实施，经代码审查后亲自重跑测试、检测测试是否被改弱（删用例、加 skip、断言变少），通过后进入「待验证」等你确认。高风险改动有多种做法时先问人，不在 main 上跑、不 push。右侧面板实时显示进度。适合想把一批需求交给 AI 慢慢做、又不敢直接放手的开发者。
```

### 阮一峰周刊

字段来源：https://github.com/ruanyf/weekly README（「欢迎投稿文章/软件/资源，请提交 issue」，没有 issue 模板）。字段核实：已核实（README，2026-12-07）。

在 https://github.com/ruanyf/weekly/issues 新建 issue，没选上不要重投：

- 标题：
```
【自荐】claude-task：Claude Code 的任务池插件
```
- 正文：
```
链接：https://github.com/qiqll/claude-task
主页：https://qiqll.github.io/claude-task/?ref=ruanyf
介绍：一个 Claude Code 插件，把需求变成仓库里的 Markdown 工单，由后台 agent 逐个实施，调度员亲自重跑测试通过后交给你确认，进度在终端面板里实时显示。开源，MIT。（作者自荐）
```

### Console.dev

字段来源：https://console.dev/submit/ （选品标准 + 「Email hello@console.dev with the details」，没有表单）。字段核实：已核实（提交页，2026-12-07）。

0.3.x 版本号 < 1.0，按 Console 的定义也可以投 Betas 栏目。

- 收件人：`hello@console.dev`
- 主题：
```
Tool submission: claude-task, a backlog loop for Claude Code
```
- 正文（对着它的选品标准写：开发者是主要用户、可自助试用、积极维护、有文档）：
```
Hi,

claude-task is an open-source (MIT) Claude Code plugin for developers. It keeps a Markdown backlog in the repo and works through it one task at a time: a dispatcher session hands each task to a fresh background worker agent, runs a code-review gate, and re-runs the tests itself before the task waits for the developer to verify it. It flags weakened tests (deleted cases, new skips, fewer assertions), parks high-risk choices (migrations, auth, dependencies, deployment) for a human decision, rolls back failed attempts, and never runs on main or pushes.

- Try it (self-service, no signup beyond Claude Code): /plugin install task --marketplace qiqll/claude-task
- Repo and docs: https://github.com/qiqll/claude-task
- Website: https://qiqll.github.io/claude-task/?ref=console
- Changelog (actively maintained): https://github.com/qiqll/claude-task/blob/main/CHANGELOG.md

Known limits: workers run one at a time, and the docked progress pane needs Claude Code's fullscreen layout.

Thanks,
qiqll
```

### DevHunt

字段来源：无。https://devhunt.org/submit 的表单是脚本渲染的，2026-12-07 抓到的页面里没有字段名。字段核实：**未核实**——下面是按常见发布表单准备的文字，字段名以实际表单为准；旧稿里「Category: Plugins」这类说法没有出处，不要照填，按表单里实际有的分类选（站点分类里有 AI Coding / AI Agents / Open Source）。

- 名称：`claude-task`
- 一句话（tagline）：
```
Turn Claude Code into a delivery team: backlog in, reviewed & test-verified commits out for you to verify
```
- 描述：
```
claude-task is an open-source Claude Code plugin. Add requests to a Markdown backlog in your repo and run /task:loop: a dispatcher hands each task to a fresh background worker agent, runs a review gate and re-runs your tests itself before the task waits for your verification. It flags weakened tests, asks before high-risk changes, rolls back failures, and never runs on main or pushes. A side pane shows progress live.
```
- 链接：`https://github.com/qiqll/claude-task`（网站填 `https://qiqll.github.io/claude-task/?ref=devhunt`）
- 配图：`docs/promo/assets/x-1-hero.png`、`x-2-panel.png`（1600×900）
