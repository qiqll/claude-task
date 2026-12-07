# 发布清单（需要你本人操作）

按顺序做。前 4 步做完之前不要发帖，否则用户点进来会看到缺图或打不开的页面。

## 1–3. 一键发布（已合并到 main 并打好 tag v0.3.1，只差推送）

```sh
gh auth login                 # gh 的 token 已失效，先重新登录
docs/promo/publish.sh         # 推送 main+tag、设置 About/topics、开启 Pages、创建 Release；可重复执行
```

网络不通时（GitHub 连不上），先确认代理能访问 github.com 再执行。下面第 3 节是脚本做的事情的手工版本，供核对；只有 Social preview 必须手工上传。

## 3. GitHub 仓库设置（publish.sh 已覆盖，除 Social preview 外）

- **确认仓库是 Public。**
- **About**（仓库首页右上角齿轮）：
  - Description：`Turn Claude Code into a delivery team: backlog in, reviewed & test-verified commits out.`
  - Website：`https://qiqll.github.io/claude-task/`
  - Topics：`claude-code` `claude-code-plugin` `claude` `ai-agent` `autonomous-agent` `backlog` `developer-tools`
  - 或者用命令：
    ```sh
    gh repo edit qiqll/claude-task \
      --description "Turn Claude Code into a delivery team: backlog in, reviewed & test-verified commits out." \
      --homepage https://qiqll.github.io/claude-task/ \
      --add-topic claude-code,claude-code-plugin,claude,ai-agent,autonomous-agent,backlog,developer-tools
    ```
- **Pages**：Settings → Pages → Source 选 `Deploy from a branch`，分支 `main`，目录 `/docs`。几分钟后检查 https://qiqll.github.io/claude-task/ 能否打开。
- **Social preview**：Settings → General → Social preview，上传 `docs/assets/og.png`。
- **Release**：
  ```sh
  gh release create v0.3.1 --title "v0.3.1" --notes-file <(sed -n '/^## 0.3.1/,/^## 0.3.0/p' CHANGELOG.md | sed '$d')
  ```

## 4. 素材（只有你的机器和真实项目能产出）

- `docs/assets/og.png` 已经导出好了。只有改了 `og.svg` 才需要重新导出：`rsvg-convert -w 1200 -h 630 docs/assets/og.svg -o docs/assets/og.png`。
- **`docs/assets/demo.gif`**（最重要）：在一个真实项目里录 20–40 秒，内容是：`/task:add` 说两三条需求 → `/task:loop` → 面板里任务从「进行中」变成「待验证」。终端宽度 ≥110 列，用 `CLAUDE_CODE_NO_FLICKER=1 claude` 启动。录制工具可以用 [vhs](https://github.com/charmbracelet/vhs)、asciinema + agg，或者 Kap。录完压缩到 5MB 以内，提交到 `docs/assets/demo.gif`。提交后把 `README.md` 和 `README.zh-CN.md` 顶部被注释掉的 `<img>` 取消注释（现在注释着，是为了避免显示破图）；落地页会自动显示 GIF。
- **真实数字**：跑一晚后用 `/task:status` 和 `.claude/auto/run.log` 的结果替换 `posts.md` 里的 `【】`。

## 5. 自测安装链路

用一个没装过插件的环境（或先 `claude plugin uninstall task`）：

```text
/plugin install task --marketplace qiqll/claude-task
```

新开会话，确认 `/task:init` 可用、`/plugin` 里显示版本 0.3.1。再用 README 里的两步写法（`/plugin marketplace add` + `/plugin install task@claude-task`）装一次，确认备用方案也能用。

## 6. 插件目录与发布渠道

> 来源：[`channels-research-2026-12-03.md`](channels-research-2026-12-03.md)（2026-12-03 核实，替代 2026-11-17 的未核实结论）。「核实状态」写的是当时的依据：「已核实」= 读过官方文档 / README / CONTRIBUTING / 提交页；「依据 …」= 只读到站点的机器可读说明（如 `llms-full.txt`），主站没打开；「已打开」= 页面能打开但规则没细读；「仅搜索摘要」「未核实」= 动手前必须自己点进去看当前规则；「不可用」= 站点打不开或已停用。「核实日期」是调研日期，状态为「未核实」的行表示那天查过但没查到规则，不代表核实过。规则会变，距核实日期超过一个月的先复核。
>
> 2026-11-17 旧表里的三条结论已被推翻：**上架官方目录后不会自动进 `/plugin` → Discover**；**claude-plugins.dev 疑似下线**，不存在「自动抓取不用操作」；**awesome-claude-code 门槛已确认**为首次提交满 14 天（且持续有提交）或 ≥100 star。

### 6.1 被动收录（一次性低成本，先做）

| 渠道 | 提交方式（URL） | 门槛 / 规则 | 核实状态 | 核实日期 | 价值 |
|---|---|---|---|---|---|
| **Anthropic 官方插件目录** | https://claude.ai/directory/manage → Submit new → Plugin bundle；填 repo + 插件路径（含 `.claude-plugin/plugin.json` 的目录，即 `plugins/task`）→ Validate → 数据处理问卷。文档 https://claude.com/docs/plugins/submit 、https://claude.com/docs/plugins/pre-submission-checklist | 需付费 Claude 计划，无需申请；需 plugin.json、README ≥40 词、LICENSE；名称仅小写字母、数字、连字符；自动校验 + 安全扫描 + 新插件人工审；上线前 repo 须公开；每组织 24h ≤10 次。审核周期官方说「不固定」，第三方称约 3 周（仅搜索摘要）。通用词名称（`task`）、hook 脚本可能触发人工审（推断） | 已核实（官方文档） | 2026-12-03 | 高 |
| ↳ 上架后可见性 | 无需操作；说明见 https://code.claude.com/docs/en/plugins/anthropic-marketplaces | 通过账号同步到 Claude Code；社区 marketplace `claude-community` 需用户手动 `/plugin marketplace add anthropics/claude-plugins-community`，**不会默认出现在 Discover**。推广文案不要写「上架后在 Discover 里就能搜到」 | 已核实（官方文档） | 2026-12-03 | — |
| ↳ anthropics/claude-plugins-official、claude-plugins-community 仓库 | https://github.com/anthropics/claude-plugins-official （不要提 PR） | 不接受 PR；community 为只读镜像，PR 会被自动关闭 | 已核实（README） | 2026-12-03 | — |
| **claudemarketplaces.com** | 先搜 https://claudemarketplaces.com/search?q=claude-task ，没有再到 https://claudemarketplaces.com/submit （GitHub 登录，可预填 `?repo=<url>&type=marketplace`）；站点也会自动抓取含 `SKILL.md` / `.claude-plugin/marketplace.json` 的仓库（再经人工审） | 免费；repo 公开未归档；README 不得链到 repo 内的安装包 / 二进制；免费队列 >1000 条，$9 加急 24h（可选） | 依据站点 `llms-full.txt`，主站 403 未能打开 | 2026-12-03 | 中高 |
| **awesome-claude-code**（hesreallyhim，~59k star） | 只能用 Issue 表单 https://github.com/hesreallyhim/awesome-claude-code/issues/new?template=recommend-resource.yml | 二选一：首次提交满 14 天且持续有提交，或 ≥100 star；不接受 PR、不接受 `gh` CLI，须真人在网页提交；描述客观、无营销腔和 emoji；作者建议先有用户再提交；不保证收录，只试一次 | 已核实（CONTRIBUTING.md） | 2026-12-03 | 高（转化慢） |
| **composio-community/awesome-claude-plugins**（~2.0k star） | PR 到 https://github.com/composio-community/awesome-claude-plugins ：加插件文件夹 + 改 README | 解决真实问题、不重复、按模板、已测试 | 已核实（README） | 2026-12-03 | 中 |
| claudemarketplace.net（≠ claudemarketplaces.com） | https://www.claudemarketplace.net/submit （邮件 / 站内消息） | 能装、能用、文档够 | 已打开 | 2026-12-03 | 中低 |
| davila7/claude-code-templates（aitmpl.com） | PR 到 https://github.com/davila7/claude-code-templates 的 `cli-tool/components/` | 收单个组件（agents / commands / skills / MCP / settings / hooks…），一个 PR 一个组件；`claude plugin validate` + SkillSpector + AI 审；**整插件提交流程未见** | 已核实 CONTRIBUTING，整插件未确认 | 2026-12-03 | 中低 |
| ccplugins/awesome-claude-code-plugins（~1.0k star） | https://github.com/ccplugins/awesome-claude-code-plugins | README 写可提交 marketplace，但 8 月后未更新 | 已核实（README） | 2026-12-03 | 低 |
| quemsah/awesome-claude-plugins（~1.7k star） | https://github.com/quemsah/awesome-claude-plugins （不可提交） | 自动按 star 排 Top 100，涨到够 star 自然进 | 已核实（README） | 2026-12-03 | 无（不用操作） |
| claude-plugins.dev | https://claude-plugins.dev （不用操作） | 站点返回 402 DEPLOYMENT_DISABLED，疑似下线；「自动抓取」无证据 | 不可用 | 2026-12-03 | 低 |

未评估、暂不列入：claudecodemarketplace.com、ClaudeWorld Dispatch、skills.sh、Smithery（2026-12-03 只见到搜索摘要，规则未知）。未找到专收项目投稿的 Claude Code 中英文周刊；`claude-code-plugin` topic 已设（GitHub 上约 1.9 万仓库，靠 topic 被搜到的概率不高）。

### 6.2 主动推广渠道

| 渠道 | 提交方式（URL） | 规则 | 核实状态 | 核实日期 | 价值 |
|---|---|---|---|---|---|
| Show HN | https://news.ycombinator.com/submit ，标题 `Show HN: 名称, 一句话` | 须可直接试用；禁止拉票；新账号可能受限 | 仅搜索摘要 | 2026-12-03 | 中 |
| r/ClaudeCode | https://www.reddit.com/r/ClaudeCode/ | 用 “Built with Claude” flair；简单分享发每周 showcase 帖；单独发帖要写清做了什么 / 怎么用 Claude Code / 学到什么，披露作者身份 | 仅搜索摘要 | 2026-12-03 | 中 |
| r/ClaudeAI | https://www.reddit.com/r/ClaudeAI/ | 规则未查到，发前读版规 | 未核实 | 2026-12-03 | 中 |
| DevHunt | https://devhunt.org/submit | 免费发布，周榜 | 已打开，规则未细读 | 2026-12-03 | 中 |
| Console.dev | https://console.dev/submit/ （邮件 hello@console.dev） | 每周收 2–3 个；面向开发者、可自助试用、积极维护 | 已核实（提交页） | 2026-12-03 | 低中 |
| HelloGitHub | https://hellogithub.com/periodical 右上「提交项目」（需登录） | 月刊每月 28 日发；偏有趣、入门级项目 | 首页已打开，门槛未核实 | 2026-12-03 | 中 |
| 阮一峰周刊 | https://github.com/ruanyf/weekly/issues | 欢迎投稿，录用率低 | 已核实（README） | 2026-12-03 | 低中 |
| Product Hunt | https://www.producthunt.com/launch | 页面 403，规则未知 | 未核实 | 2026-12-03 | 低 |
| V2EX | https://www.v2ex.com/go/create （分享创造节点） | 未查，发前自查版规 | 未核实 | 2026-12-03 | 未评 |
| 即刻 | https://web.okjike.com | 未查 | 未核实 | 2026-12-03 | 未评 |
| 掘金 | https://juejin.cn | 未查，发前自查版规 | 未核实 | 2026-12-03 | 未评 |
| 小红书 | https://www.xiaohongshu.com | 未查 | 未核实 | 2026-12-03 | 未评 |
| X | https://x.com | 未查 | 未核实 | 2026-12-03 | 未评 |
| Anthropic Discord | https://claude.com/community （拿官方邀请链接） | 未查，发前读频道规则 | 未核实 | 2026-12-03 | 未评 |
| 开源中国 / Gitee | https://www.oschina.net 、https://gitee.com | 未查 | 未核实 | 2026-12-03 | 未评 |

### 6.3 节奏

1. **仓库公开、第 1–5 节做完后即可做（被动收录）**：claudemarketplaces.com（先搜再提）、Anthropic 官方目录、composio-community PR。awesome-claude-code 的 14 天条件已满足，但作者建议先有用户再提交、而且只能试一次，等有一些真实用户 / star 后再提。提交文字：awesome-claude-code 见 posts.md 末尾，其余渠道的材料由 T-021（`submissions.md`）补齐。
2. **主动推广前置**：demo GIF / 录屏（所有社区帖都需要，见第 4 节）、真实使用案例与数字。
3. **官方目录通过后（约 3 周，未确认）**：文案可以写「已上架 Anthropic 目录」（实际进的是社区 marketplace `claude-community`，不要写成「官方 marketplace」），但不要写「在 Discover 里能搜到」；先在 r/ClaudeCode 每周 showcase 帖试水。
4. **之后集中一周发**：Show HN（美东工作日上午，首条评论自己写）、HelloGitHub / 阮一峰周刊（编辑周期长，尽早投）、V2EX、掘金、r/ClaudeAI、X 等，发前各自核实版规。

几点：同一个项目不要在同一渠道反复发；及时回复评论；有了真实运行结果（截图 + 数字）后可以发第二轮。

## 7. 之后每次发版

1. 改 `plugins/task/.claude-plugin/plugin.json` 里的 `version`（唯一的版本号来源），并在 `CHANGELOG.md` 加一节；CI 会检查这两处。
2. 推送并打 tag、创建 GitHub Release。
3. 提醒老用户：`/plugin marketplace update claude-task`。
