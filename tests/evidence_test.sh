#!/usr/bin/env bash
# accept_checks.sh --evidence：证据文件带上报告的全部假设（backlog 备注只抄 [行为] 项，[实现] 项靠它随证据归档）；
#   报告没有假设（— 或没有 report 文件）时不写这一行。
#   用法：bash tests/evidence_test.sh（在仓库任意位置运行，需要 git）
set -uo pipefail

ac="$(cd "$(dirname "$0")/.." && pwd)/plugins/task/skills/loop/accept_checks.sh"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
eq() {  # $1=说明 $2=期望 $3=实际
  if [[ "$3" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1：期望「$2」，实际「$3」"; fails=$((fails + 1)); fi
}

cd "$tmp" || exit 1
git init -q . && git -c user.email=t@t -c user.name=t commit -q --allow-empty -m init
mkdir -p .claude/auto/evidence
printf 'task=T-001\nstart_sha=%s\ndef_hash=abc\n' "$(git rev-parse HEAD)" > .claude/auto/current

run() {  # $1=报告的 ASSUMPTIONS 行（空 = 不写 report 文件）
  rm -f .claude/auto/report .claude/auto/evidence/T-001.*
  [[ -n "$1" ]] && printf '=== TASK-AUTO REPORT ===\nASSUMPTIONS: %s\n=== END REPORT ===\n' "$1" > .claude/auto/report
  printf '3 passed\nVERDICT: PASS\n' > .claude/auto/evidence/T-001.test
  bash "$ac" --evidence .claude/auto/current >/dev/null
  sed -n 2p .claude/auto/evidence/T-001.md
}

eq "全部假设进证据" "假设：[实现] 放在 a.py；[行为] 缺省 3" "$(run '[实现] 放在 a.py；[行为] 缺省 3')"
eq "续行一并取" "假设：[实现] 放在 a.py； [行为] 缺省 3" "$(run $'[实现] 放在 a.py；\n[行为] 缺省 3\nDECISION: —')"
eq "假设为 — 不写" "" "$(run '—')"
eq "没有 report 不写" "" "$(run '')"

(( fails == 0 )) && echo "全部通过" || { echo "失败 $fails 项"; exit 1; }
