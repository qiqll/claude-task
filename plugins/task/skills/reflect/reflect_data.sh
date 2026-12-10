#!/usr/bin/env bash
# /task:reflect 的取数：把运行流水、git 历史、任务池里「重复出问题」的信号压成几十行，反思时不用读全文。
#   用法：reflect_data.sh [--since YYYY-MM-DD]（在项目根执行；缺省取 .claude/auto/reflected 记的上次日期，没有就全部）
#   输出（每段一个 ## 标题，没有内容的段写「无」）：
#     ## 范围            起止日期、任务数（DISPATCH 去重）
#     ## 异常事件        run.log 里 FAILED / RESUME / WATCHDOG / REJECT_CMD / REJECTED / ROLLBACK / STOP 行（原样，截到 160 字）
#     ## 重复派发        同一 nonce 记了多次 DISPATCH 的任务
#     ## 审查返工        每个任务「fix: review 修复 —」提交的个数与首个提交标题（没带任务 ID 的计为「未标任务」）
#     ## 待决策          backlog「待决策」表的问题（截到 120 字）
#     ## 在池任务的失败与打回  当前 backlog 备注里的「自动失败×N：…」「打回（…）：…」子句（不限日期）
#     ## 插件源码        IN_REPO yes <相对路径> | IN_REPO no：插件技能是否在本项目仓库里（决定插件层面的建议能否录成本项目任务）
#     ## 规则体量        各技能与按需文件的字节数，最大的在前
#   退出码：0=正常  2=不在项目根（缺 .claude/backlog.md）
set -uo pipefail
[[ -f .claude/backlog.md ]] || { echo "须在项目根执行（缺 .claude/backlog.md）" >&2; exit 2; }
since=""
if [[ "${1:-}" == "--since" ]]; then since="${2:-}"; elif [[ "${1:-}" == --since=* ]]; then since="${1#--since=}"; elif [[ -n "${1:-}" ]]; then echo "用法: $0 [--since YYYY-MM-DD]" >&2; exit 2; elif [[ -f .claude/auto/reflected ]]; then since="$(head -n 1 .claude/auto/reflected)"; fi
[[ -z "$since" || "$since" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}$ ]] || { echo "--since 须为 YYYY-MM-DD" >&2; exit 2; }
log=.claude/auto/run.log
# 按字符截断（BSD awk 的 substr 按字节，会切坏中文）
if command -v perl >/dev/null 2>&1; then
  trunc() { perl -CSD -Mutf8 -ne 'chomp; print((length($_) > '"$1"' ? substr($_, 0, '"$1"') . "…" : $_), "\n")'; }
else
  trunc() { cat; }   # 没有 perl 就不截断，宁长勿漏
fi
# backlog 表格行：先把转义的 \| 换成占位符再切列（与 accept_checks.sh 同口径），输出时还原
cells() { sed 's/\\|/\x01/g'; }
uncells() { sed 's/\x01/\\|/g'; }
cut160() { trunc 160; }
none() { local x; x="$(cat)"; [[ -n "$x" ]] && printf '%s\n' "$x" || echo 无; }
rows() { [[ -f "$log" ]] && awk -v s="$since" 's == "" || substr($0, 1, 10) >= s' "$log"; }

echo "## 范围"
n="$(rows | awk -F' \\| ' '$3 == "DISPATCH" {print $2}' | sort -u | grep -c . )"
echo "起：${since:-全部} · 止：$(date +%F) · 派发过的任务 ${n} 个"

echo "## 异常事件"
rows | awk -F' \\| ' '($2 == "STOP" && $3 !~ /^池空/) || ($3 ~ /^WATCHDOG/ && $NF !~ /正常/) || $3 ~ /^(FAILED|RESUME|REJECT_CMD|REJECTED|ROLLBACK)/ || $3 ~ /FAILED|→(阻塞|待决策|打回)/' | cut160 | none

echo "## 重复派发"
rows | awk -F' \\| ' '$3 == "DISPATCH" { k = $2 " " $4; c[k]++ } END { for (k in c) if (c[k] > 1) print k " × " c[k] }' | LC_ALL=C sort | none

echo "## 审查返工"
# 起始日按整天算（git 的 --since=日期 会补成当前时刻，漏掉当天早些的提交）
git log ${since:+--since="$since 00:00:00"} --format='%s' 2>/dev/null |
  sed -nE 's/^fix: review 修复 —[[:space:]]*(T-[0-9]+)?[[:space:]]*(.*)$/\1	\2/p' | awk -F'\t' '{ print ($1 == "" ? "未标任务" : $1) "\t" $2 }' |
  awk -F'\t' '{ c[$1]++; if (!($1 in t)) t[$1] = $2 } END { for (k in c) printf "%s × %d · %s\n", k, c[k], t[k] }' | trunc 140 | LC_ALL=C sort | none

echo "## 待决策"
awk '/^## 待决策/{on=1; next} /^## /{on=0} on && /^\| *T-[0-9]+/' .claude/backlog.md | cells |
  awk -F'|' '{ q = $3; gsub(/^[ \t]+|[ \t]+$/, "", q); id = $2; gsub(/[ \t]/, "", id); print id " · " q }' | uncells | trunc 130 | none

echo "## 在池任务的失败与打回（不限日期；已归档任务的失败看上面的异常事件）"
awk '/^\| *T-[0-9]+/' .claude/backlog.md | cells | awk -F'|' '
function hide(x,   out, seg, t) {   # 闭合反引号段里的分隔符不切（与 accept_checks.sh def_text 同口径；反引号数是奇数就整条不保护）
  t = x; if (gsub(/`/, "`", t) % 2) return x
  out = ""
  while (match(x, /`[^`]*`/)) {
    seg = substr(x, RSTART, RLENGTH); gsub(/ · /, "\003", seg); gsub(/；/, "\004", seg); gsub(/;/, "\005", seg)
    out = out substr(x, 1, RSTART - 1) seg; x = substr(x, RSTART + RLENGTH)
  }
  return out x
}
function show(x) { gsub(/\003/, " · ", x); gsub(/\004/, "；", x); gsub(/\005/, ";", x); return x }
{
  id = $2; gsub(/[ \t]/, "", id); note = hide($7)
  n = split(note, cl, /；|;| · /)
  for (i = 1; i <= n; i++) { t = show(cl[i]); gsub(/^[ \t]+|[ \t]+$/, "", t)
    if (t ~ /^(自动失败×[0-9]+|打回（|重开（)/) print id " · " t }
}' | uncells | trunc 150 | none

echo "## 插件源码"
sk="$(cd "$(dirname "$0")/.." && pwd -P)"
top="$(git rev-parse --show-toplevel 2>/dev/null)"; top="${top:+$(cd "$top" && pwd -P)}"
# 插件规则在本项目仓库里才能由本项目的 worker 改；否则插件层面的建议只能反馈给插件维护者
if [[ -n "$top" && "$sk" == "$top"/* ]]; then echo "IN_REPO yes ${sk#"$top"/}"; else echo "IN_REPO no"; fi

echo "## 规则体量"
wc -c "$sk"/*/SKILL.md "$sk"/loop/*.md "$sk"/../shared/*.md 2>/dev/null | grep -v ' total$' | LC_ALL=C sort -u | LC_ALL=C sort -rn |
  awk '{ p = $2; sub(/.*\/skills\//, "skills/", p); sub(/.*\/shared\//, "shared/", p); print $1 " " p }' | none
