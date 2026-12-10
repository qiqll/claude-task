#!/usr/bin/env bash
# 备注切子句时反引号里的分隔符不算（与面板 noteClauses 同口径）：
#   accept_checks.sh --def 冻结的验收标准不被命令里的 ; 切断，后面的「默认通过：否」等子句照样认出；
#   没闭合的反引号不保护后面的分隔符。
#   用法：bash tests/note_clauses_test.sh（在仓库任意位置运行，需要 git）
set -uo pipefail

ac="$(cd "$(dirname "$0")/.." && pwd)/plugins/task/skills/loop/accept_checks.sh"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
eq() { if [[ "$3" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1：期望「$2」，实际「$3」"; fails=$((fails + 1)); fi; }

cd "$tmp" || exit 1
git init -q . && mkdir -p .claude/auto
row() { printf '## P2 — 增强\n\n| ID | 任务 | 模块 | 状态 | 依赖 | 备注 |\n|----|------|------|------|------|------|\n| T-001 | t | m | 待开始 | — | %s |\n' "$1" > .claude/backlog.md; }
def() { bash "$ac" --def T-001 >/dev/null && sed -n "s/^$1=//p" .claude/auto/def; }

row '验收：跑 `python3 -c "import a; a.go()"` 输出 ok · 验收方式：自动 · 默认通过：否'
eq "命令里的 ; 不切断验收标准" '验收：跑 `python3 -c "import a; a.go()"` 输出 ok' "$(def 验收)"
eq "后面的子句照样认出" "默认通过：否" "$(def 默认通过)"
eq "验收方式照样认出" "验收方式：自动" "$(def 验收方式)"

row '验收：跑 `x · y；z` 全过；外部验证：看 `curl a; b`'
eq "反引号里的 · 和 ； 也不切" '验收：跑 `x · y；z` 全过' "$(def 验收)"
eq "外部验证里的命令完整" '外部验证：看 `curl a; b`' "$(def 外部验证)"

row '验收：跑 `x 全过；默认通过：否'
eq "没闭合的反引号不保护：默认通过照样认出" "默认通过：否" "$(def 默认通过)"

# 孤立反引号和后面另一个反引号配对，曾把中间的子句吞进去（review H1）
row '验收：输出含 ` 字符 · 外部验证：在 staging 看 `curl x` 返回 200'
eq "孤立反引号不把外部验证吞进验收" '外部验证：在 staging 看 `curl x` 返回 200' "$(def 外部验证)"
row '验收：跑 `make t` 全过；怎么验：跑 `x，y 看结果；默认通过：否；打回（2026-12-09）：`foo` 报错'
eq "孤立反引号不把默认通过吞掉" "默认通过：否" "$(def 默认通过)"
row '验收：跑 `make t` 全过；假设：用 ` 号；怎么验：看 ` 号；默认通过：否'
eq "两个孤立反引号凑成一对也不吞默认通过（整条备注兜底）" "默认通过：否" "$(def 默认通过)"
row '验收：跑 `a` 全过；假设：` 包住 外部验证：看 staging ` 结束'
eq "外部验证被包进别的子句也认出（整条备注兜底）" "外部验证：看 staging" "$(def 外部验证 | sed 's/ ` 结束$//')"

(( fails == 0 )) && echo "全部通过" || { echo "失败 $fails 项"; exit 1; }
