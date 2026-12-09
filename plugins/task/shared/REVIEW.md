# 审查者与专业 agent（next / auto 共用）

**审查者**：`code-reviewer` / `security-analyst` 指同名专业 agent。环境里没有时，改派 `general-purpose` 子 agent，提示它「只读审查 <范围> 的 diff，找正确性 / 安全问题，按 Critical/High/Medium/Low 分级，每条给文件:行、失败场景、修法，不改文件」。涉及认证授权 / 用户输入 / 文件上传 / 加密时追加 `security-analyst`。

**专业 agent**：环境里有就派发，没有就自己按同样标准做；项目 `CLAUDE.md` 有调度规则的以项目为准。

| 情况 | agent |
|------|-------|
| schema / 迁移 | `database-performance-expert` |
| 新模块 / 5+ 文件重构 | `software-architect` |
| 新前端页面 | `elite-ui-ux-designer` |
