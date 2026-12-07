#!/usr/bin/env bash
# make-sandbox.sh —— 生成录 demo 用的演示沙盒项目：一个小 Python 库 + 已初始化的任务待办池（等同跑过 /task:init）。
#   用法：make-sandbox.sh [--seed] <目录>
#     <目录>   不存在或为空目录；不会覆盖已有内容
#     --seed   预先录入两条待开始任务（T-001 / T-002），录像时可跳过 /task:add 直接 /task:loop
#   生成后：git 仓库，在 demo 分支上（/task:loop 不在 main 上跑），工作区干净，测试是绿的。
set -euo pipefail

usage() { sed -n '2,6p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }

seed=0; dir=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --seed) seed=1; shift ;;
    -h|--help) usage 0 ;;
    -*) echo "未知参数: $1" >&2; usage 1 >&2 ;;
    *) [[ -z "$dir" ]] || { echo "只能给一个目录" >&2; exit 1; }; dir="$1"; shift ;;
  esac
done
[[ -n "$dir" ]] || { echo "缺少目录参数" >&2; usage 1 >&2; }
if [[ -e "$dir" ]]; then
  [[ -d "$dir" && -z "$(ls -A "$dir")" ]] || { echo "目录已存在且不为空，拒绝覆盖: $dir" >&2; exit 1; }
fi

here="$(cd "$(dirname "$0")" && pwd)"
tpl="$here/../../../plugins/task/skills/init/templates"
[[ -f "$tpl/backlog.md" ]] || { echo "找不到 /task:init 模板: $tpl" >&2; exit 1; }

mkdir -p "$dir"
cd "$dir"
mkdir -p textkit tests .claude/inbox .claude/auto

cat > textkit/__init__.py <<'EOF'
"""textkit: tiny string helpers (demo project for claude-task)."""
import re


def slugify(text: str) -> str:
    """'Hello, World!' -> 'hello-world'"""
    text = re.sub(r"[^a-zA-Z0-9]+", "-", text.lower())
    return text.strip("-")


def truncate(text: str, limit: int) -> str:
    """Cut text to at most `limit` characters, ending with '…' when cut."""
    if len(text) <= limit:
        return text
    return text[: max(limit - 1, 0)] + "…"
EOF

cat > tests/__init__.py <<'EOF'
EOF

cat > tests/test_textkit.py <<'EOF'
import unittest

from textkit import slugify, truncate


class SlugifyTest(unittest.TestCase):
    def test_basic(self):
        self.assertEqual(slugify("Hello, World!"), "hello-world")

    def test_collapses_separators(self):
        self.assertEqual(slugify("  a -- b  "), "a-b")


class TruncateTest(unittest.TestCase):
    def test_short_text_unchanged(self):
        self.assertEqual(truncate("abc", 5), "abc")

    def test_cut(self):
        self.assertEqual(truncate("abcdef", 4), "abc…")


if __name__ == "__main__":
    unittest.main()
EOF

cat > README.md <<'EOF'
# textkit

Tiny string helpers. Demo project for the claude-task plugin.
EOF

cat > CLAUDE.md <<'EOF'
# textkit

Tiny Python string helpers, no dependencies. Keep changes small and add a test for every behavior change.

### 异步开发模式

需求方把需求放入 `.claude/backlog.md`，AI 逐个消化。工作流由 `task` 插件的技能执行（`/task:add` `/task:next` `/task:loop` `/task:status`），进度看 `/task-dash` 面板。

**测试口径：** `python3 -m unittest discover -s tests -q`（标准库 unittest，无外部依赖）。
EOF

cat > .gitignore <<'EOF'
# task pool runtime state
.claude/inbox/
.claude/auto/
__pycache__/
EOF

today="$(date +%F)"; month="$(date +%Y-%m)"
cp "$tpl/backlog.md" .claude/backlog.md
sed "s/YYYY-MM-DD/$today/g" "$tpl/dev-plan.md" > .claude/dev-plan.md
sed "s/^## YYYY-MM\$/## $month/" "$tpl/dev-progress.md" > .claude/dev-progress.md

if [[ $seed -eq 1 ]]; then
  # P2 表的「暂无」行换成两条待开始任务，下一个可用 ID 改为 T-003
  awk -v today="$today" '
    /^## P2/ { inp2 = 1 }
    /^## P3/ { inp2 = 0 }
    inp2 && /^\| — \| 暂无 \|/ {
      print "| T-001 | slugify() 把带重音的字母转成普通 ASCII（Café → cafe） | textkit | 待开始 | — | 录入 " today "。验收：`python3 -m unittest discover -s tests -q` 通过，且有 Café → cafe 的用例 |"
      print "| T-002 | 新增 word_count(text) 统计单词数，附测试 | textkit | 待开始 | — | 录入 " today "。验收：`python3 -m unittest discover -s tests -q` 通过，且有 word_count 的用例 |"
      next
    }
    { sub(/下一个可用 ID：\*\*T-001\*\*/, "下一个可用 ID：**T-003**"); print }
  ' .claude/backlog.md > .claude/backlog.md.tmp
  mv .claude/backlog.md.tmp .claude/backlog.md
fi

git init -q -b main
git config user.name "claude-task demo"
git config user.email "demo@example.invalid"
git add -A
# 不受用户全局 git 配置影响（签名、全局 hooks）
git -c commit.gpgsign=false -c core.hooksPath=/dev/null commit -q --no-verify -m "chore: textkit demo project with task pool"
git checkout -q -b demo

echo "演示沙盒已生成：$(pwd)（分支 demo$([[ $seed -eq 1 ]] && echo '，已预录 T-001 / T-002')）"
