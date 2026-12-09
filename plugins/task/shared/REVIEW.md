# 审查者与专业 agent（next / auto 共用）

**审查者**：`code-reviewer` / `security-analyst` 指同名专业 agent。环境里没有时，改派 `general-purpose` 子 agent。涉及认证授权 / 用户输入 / 文件上传 / 加密时追加 `security-analyst`。

**给审查者的要求**（派发时原样写进 prompt，专业 agent 也一样）：「只读审查 <范围> 的 diff，不改文件。只报这次改动引入的正确性 / 安全问题：base 上本来就有的问题一行带过、不算发现（但本次改动让既有缺陷新变得可触达或可利用的，算本次引入）；不报风格、命名、注释措辞，也不报要等将来某次改动才成立的风险。按 Critical/High/Medium/Low 分级，每条给文件:行和修法；High / Critical 还要给复现——能跑的给命令、实际输出、应有输出，跑不了的给具体到输入和状态的失败场景。没有发现就说没有，这是有效结论，不要凑数。」

**处理发现**：High / Critical 先按复现自己跑一次（能写成测试的直接写成失败用例，修完转绿）。跑不出问题、场景也推不通的，不修，在报告 `GATE` 里写「未复现 <编号> <原因>」（调度员见到它就不自动验收、不默认通过，交人判断）；并发、时序、环境相关的问题难复现，场景推得通就照修；安全类发现（`security-analyst` 的，或涉及认证 / 注入 / 越权）不因未复现而放过，照常修或照审查原文写进 `DERIVED`。

**专业 agent**：环境里有就派发，没有就自己按同样标准做；项目 `CLAUDE.md` 有调度规则的以项目为准。

| 情况 | agent |
|------|-------|
| schema / 迁移 | `database-performance-expert` |
| 新模块 / 5+ 文件重构 | `software-architect` |
| 新前端页面 | `elite-ui-ux-designer` |
