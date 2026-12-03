# 插件收录 / 推广渠道核实（2026-12-03）

> 由 industry-research-analyst 调研。替代 LAUNCH.md §6 中 2026-11-17 的未核实结论。
> WebFetch 被拦截，改用 curl；claudemarketplaces.com 主站、Product Hunt、claude-plugins.dev、HN、Reddit 未能直接打开。
> 当时仓库状态：1 star，创建于 2026-11-16，MIT，topics 已设。

## A. 被动收录

| 渠道 | 提交方式 | 门槛 / 规则 | 核实状态 | 价值 |
|---|---|---|---|---|
| Anthropic 官方目录 | https://claude.ai/directory/manage → Submit new → Plugin bundle；填 repo + 插件路径（含 `.claude-plugin/plugin.json` 的目录）→ Validate → 数据处理问卷。文档 https://claude.com/docs/plugins/submit 、https://claude.com/docs/plugins/pre-submission-checklist | 需付费 Claude 计划，无需申请；需 plugin.json、README ≥40 词、LICENSE；名称仅小写字母、数字、连字符；自动校验 + 安全扫描 + 新插件人工审；上线前 repo 须公开；每组织 24h ≤10 次。审核周期官方“不固定”，第三方称约 3 周（仅搜索摘要）。通用词名称（如 `task`）、hook 脚本可能触发人工审（推断） | 已核实（官方文档） | 高 |
| ↳ 上架后可见性 | — | 通过账号同步到 Claude Code；社区 marketplace `claude-community` 需用户手动 `/plugin marketplace add anthropics/claude-plugins-community`，**不会默认出现在 Discover** | 已核实 https://code.claude.com/docs/en/plugins/anthropic-marketplaces | — |
| ↳ anthropics/claude-plugins-official / claude-plugins-community | 不接受 PR（community 为只读镜像，PR 自动关闭） | — | 已核实（README） | — |
| claudemarketplaces.com | 自动抓取（搜 `SKILL.md`、`.claude-plugin/marketplace.json` + 人工审）或 https://claudemarketplaces.com/submit （GitHub 登录，可预填 `?repo=<url>&type=marketplace`） | 免费；repo 公开未归档；README 不得链到 repo 内安装包 / 二进制；免费队列 >1000 条，$9 加急 24h（可选）。先查 `https://claudemarketplaces.com/search?q=claude-task` | 依据 `llms-full.txt`；主站 403 | 中高 |
| claude-plugins.dev | — | 站点返回 402 DEPLOYMENT_DISABLED，疑似下线；“自动抓取”无证据 | 不可用 | 低 |
| awesome-claude-code（hesreallyhim，~59k star） | 仅 Issue 表单 https://github.com/hesreallyhim/awesome-claude-code/issues/new?template=recommend-resource.yml | 二选一：首次提交满 14 天且持续有提交，或 ≥100 star；不接受 PR、不接受 `gh` CLI，须真人提交；描述客观、无营销腔和 emoji；作者：先有用户再提交；不保证收录 | 已核实（CONTRIBUTING.md） | 高（转化慢） |
| davila7/claude-code-templates（aitmpl.com） | PR 到 `cli-tool/components/` | 收单个组件（agents/commands/skills/MCP/settings/hooks…），一个 PR 一个组件；`claude plugin validate` + SkillSpector + AI 审；**整插件提交流程未见** | 已核实 CONTRIBUTING，整插件未确认 | 中低 |

## B. 新发现

| 渠道 | 提交方式 | 门槛 | 核实状态 | 价值 |
|---|---|---|---|---|
| composio-community/awesome-claude-plugins（~2.0k star） | PR：加插件文件夹 + 改 README | 解决真实问题、不重复、按模板、已测试 | 已核实 README | 中 |
| ccplugins/awesome-claude-code-plugins（~1.0k star） | README 写可提交 marketplace，8 月后未更新 | 无 | 已核实 README | 低 |
| quemsah/awesome-claude-plugins（~1.7k star） | 自动按 star 排 Top 100，不可提交 | — | 已核实 README | 无 |
| claudemarketplace.net（≠ claudemarketplaces.com） | https://www.claudemarketplace.net/submit （邮件 / 站内消息） | 能装、能用、文档够 | 已打开 | 中低 |
| claudecodemarketplace.com、ClaudeWorld Dispatch、skills.sh、Smithery | — | 未知 | 仅搜索摘要 | 未评 |

未找到专收项目投稿的 Claude Code 中英文周刊。`claude-code-plugin` topic 已设（GitHub 上约 1.9 万仓库）。

## C. 主动推广

| 渠道 | 提交方式 | 规则 | 核实状态 | 价值 |
|---|---|---|---|---|
| Show HN | https://news.ycombinator.com/submit ，`Show HN: 名称, 一句话` | 须可直接试用；禁拉票；新账号可能受限 | 仅搜索摘要 | 中 |
| r/ClaudeCode | “Built with Claude” flair；简单分享发每周 showcase 帖 | 单独发帖写清做了什么 / 怎么用 Claude Code / 学到什么，披露作者身份 | 仅搜索摘要 | 中 |
| r/ClaudeAI | — | 规则未查到 | 未核实 | 中 |
| DevHunt | https://devhunt.org/submit | 免费发布，周榜 | 已打开，规则未细读 | 中 |
| Console.dev | 邮件 hello@console.dev | 每周 2–3 个；面向开发者、自助试用、积极维护 | 已核实 https://console.dev/submit/ | 低中 |
| HelloGitHub | https://hellogithub.com/periodical 右上“提交项目”（需登录） | 月刊每月 28 日；有趣、入门级 | 首页已打开，门槛未核实 | 中 |
| 阮一峰周刊 | https://github.com/ruanyf/weekly/issues | 欢迎投稿，录用率低 | 已核实 README | 低中 |
| Product Hunt | https://www.producthunt.com/launch | 403 | 未核实 | 低 |
| V2EX、即刻、掘金、小红书、X、Anthropic Discord、开源中国 / Gitee | — | 未查，发前自查版规 | 未核实 | 未评 |

## D. 节奏建议

1. **现在可做（被动收录，一次性低成本）**：claudemarketplaces.com（先搜再提）、Anthropic 官方目录、composio-community PR、awesome-claude-code Issue（14 天条件已满足，只试一次）。
2. **主动推广前置**：demo GIF / 录屏（所有社区帖都需要）、真实使用案例与数字。
3. **官方目录通过后（约 3 周）**：主动推广可写“已上架 Anthropic 目录”；先在 r/ClaudeCode 每周 showcase 试水。
4. **之后**：Show HN、HelloGitHub、阮一峰周刊、V2EX、掘金（发前各自核实版规）。
