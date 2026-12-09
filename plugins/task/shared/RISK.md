# 高风险领域（add / next / auto / loop 共用）

命中任一即算高风险：

- 数据库 schema / 迁移
- 认证授权 / token / 加密 / 密钥
- 计费 / 配额 / 价格
- 删除或批量改写数据
- 对外 API 的请求 / 响应契约
- 部署配置（Docker / Nginx / CI）
- 依赖增删升级

这是按**领域**判的口径，给录入和实施时用。验收时调度员另按**路径**机器判定（`skills/loop/accept_checks.sh` 的 `RISK` 行），两者不一致时以更严的为准。
