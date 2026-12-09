#!/usr/bin/env bash
# /task:reflect 的取数：把运行流水、git 历史、任务池里「重复出问题」的信号压成几十行，反思时不用读全文。
#   用法：reflect_data.sh [--since YYYY-MM-DD]（在项目根执行；缺省取 .claude/auto/reflected 记的上次日期，没有就全部）
#   输出（每段一个 ## 标题，没有内容的段写「无」）：
#     ## 范围            起止日期、任务数（DISPATCH 去重）
#     ## 异常事件        run.log 里 FAILED / RESUME / WATCHDOG / REJECT_CMD / REJECTED / ROLLBACK / STOP 行（原样，截到 160 字）
#     ## 重复派发        同一 nonce 记了多次 DISPATCH 的任务
#     ## 审查返工        每个任务「fix: review 修复 — T-0NN」提交的个数与首个提交标题（截到 120 字）
#     ## 待决策          backlog「待决策」表的问题（截到 120 字）
#     ## 失败与打回      backlog 备注里的「自动失败×N：…」「打回（…）：…」子句
#     ## 规则体量        各技能与按需文件的字节数，最大的在前
#   退出码：0=正常  2=不在项目根（缺 .claude/backlog.md）
set -uo pipefail
export LC_ALL=en_US.UTF-8 2>/dev/null
[[ -f .claude/backlog.md ]] || { echo "须在项目根执行（缺 .claude/backlog.md）" >&2; exit 2; }
since=""
if [[ "${1:-}" == "--since" ]]; then since="${2:-}"; elif [[ -f .claude/auto/reflected ]]; then since="$(head -n 1 .claude/auto/reflected)"; fi
[[ -z "$since" || "$since" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { echo "--since 须为 YYYY-MM-DD" >&2; exit 2; }
log=.claude/auto/run.log
# 按字符截断（BSD awk 的 substr 按字节，会切坏中文）
trunc() { perl -CSD -Mutf8 -ne 'chomp; print((length($_) > '"$1"' ? substr($_, 0, '"$1"') . "…" : $_), "\n")'; }
cut160() { trunc 160; }
none() { local x; x="$(cat)"; [[ -n "$x" ]] && printf '%s\n' "$x" || echo 无; }
rows() { [[ -f "$log" ]] && awk -v s="$since" 's == "" || substr($0, 1, 10) >= s' "$log"; }

echo "## 范围"
n="$(rows | awk -F' \\| ' '$3 == "DISPATCH" {print $2}' | sort -u | grep -c . )"
echo "起：${since:-全部} · 止：$(date +%F) · 派发过的任务 ${n} 个"

echo "## 异常事件"
rows | awk -F' \\| ' '$2 == "STOP" || $3 ~ /^(FAILED|RESUME|WATCHDOG|REJECT_CMD|REJECTED|ROLLBACK)/ || $3 ~ /FAILED|→(阻塞|待决策|打回)/' | cut160 | none

echo "## 重复派发"
rows | awk -F' \\| ' '$3 == "DISPATCH" { k = $2 " " $4; c[k]++ } END { for (k in c) if (c[k] > 1) print k " × " c[k] }' | LC_ALL=C sort | none

echo "## 审查返工"
git log ${since:+--since="$since"} --format='%s' 2>/dev/null |
  sed -nE 's/^fix: review 修复 — (T-[0-9]+)[[:space:]]*(.*)$/\1	\2/p' |
  awk -F'\t' '{ c[$1]++; if (!($1 in t)) t[$1] = $2 } END { for (k in c) printf "%s × %d · %s\n", k, c[k], t[k] }' | trunc 140 | LC_ALL=C sort | none

echo "## 待决策"
awk '/^## 待决策/{on=1; next} /^## /{on=0} on && /^\| *T-[0-9]+/' .claude/backlog.md |
  awk -F'|' '{ q = $3; gsub(/^[ \t]+|[ \t]+$/, "", q); id = $2; gsub(/[ \t]/, "", id); print id " · " q }' | trunc 130 | none

echo "## 失败与打回"
awk '/^\| *T-[0-9]+/' .claude/backlog.md | awk -F'|' '{
  id = $2; gsub(/[ \t]/, "", id); note = $7
  n = split(note, cl, /；|;| · /)
  for (i = 1; i <= n; i++) { t = cl[i]; gsub(/^[ \t]+|[ \t]+$/, "", t)
    if (t ~ /^(自动失败×[0-9]+|打回（|重开（)/) print id " · " t }
}' | trunc 150 | none

echo "## 规则体量"
sk="$(cd "$(dirname "$0")/.." && pwd)"
wc -c "$sk"/*/SKILL.md "$sk"/loop/*.md "$sk"/../shared/*.md 2>/dev/null | grep -v ' total$' | LC_ALL=C sort -u | LC_ALL=C sort -rn |
  awk '{ p = $2; sub(/.*\/skills\//, "skills/", p); sub(/.*\/shared\//, "shared/", p); print $1 " " p }' | none
