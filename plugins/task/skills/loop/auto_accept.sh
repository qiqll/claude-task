#!/usr/bin/env bash
# /task:loop C1 全过之后判自动验收（VERIFY §2 的机器实现），调度员不用读 VERIFY.md 自己逐条判。
#   用法：auto_accept.sh <checks 文件> '<verify_tests.sh 的 VERDICT 行>' [--decision-added]（在项目根执行）
#     checks 文件 = 本次 accept_checks.sh 的输出（C1 第 1 步 tee 到 .claude/auto/checks）
#     --decision-added：本轮已往「待决策」表加了行（遗留文件、测试改动需确认等）
#   读：.claude/auto/report（worker 报告块：ACCEPTANCE、DERIVED，并交给 verify_split.sh）、
#       .claude/auto/def（派发时冻结的优先级 / 验收 / 验收方式 / 外部验证 / 默认通过）
#   报告只认最后一个块，TASK / NONCE 按 current 核对；DERIVED 出现 High / Critical、GATE 有「未复现」的一律不免验。
#   输出一行：AUTO a | AUTO b | AUTO c（命中多条取第一条） | AUTO no <不免验的原因，用「、」连接>
#   退出码：0=判完  2=用法错误 / 文件缺失
set -uo pipefail
SK="$(cd "$(dirname "$0")" && pwd)"
checks="${1:-}"; verdict="${2:-}"; added=0
[[ "${3:-}" == "--decision-added" ]] && added=1
[[ -f "$checks" && -n "$verdict" ]] || { echo "用法: $0 <checks 文件> '<VERDICT 行>' [--decision-added]" >&2; exit 2; }
def=.claude/auto/def; cur=.claude/auto/current
[[ -f .claude/auto/report ]] || { echo "缺 .claude/auto/report" >&2; exit 2; }
# 只认最后一个报告块（与 verify_split.sh 同口径），字段都从它取
report="$(mktemp)"; trap 'rm -f "$report"' EXIT
awk '/^=== TASK-AUTO REPORT ===/{buf=""; on=1} on{buf=buf $0 "\n"} /^=== END REPORT ===/{on=0; last=buf} END{printf "%s", (last != "" ? last : buf)}' .claude/auto/report > "$report"
cfield() { [[ -f "$cur" ]] && sed -n "s/^$1=//p" "$cur" | head -n 1; }
# 字段值：同一行冒号后 + 下面的续行，到下一个 KEY: 或块尾为止
rfield() { awk -v k="$1" '$0 ~ "^" k ":" {on=1; sub("^" k ":[ \t]*", ""); print; next} on && (/^[A-Z_]+:/ || /^=== /){exit} on' "$report"; }
sha() { { command -v shasum >/dev/null && shasum -a 256 || sha256sum; } | cut -c1-16; }

has() { grep -qE "$1" "$checks"; }
d() { [[ -f "$def" ]] && sed -n "s/^$1=//p" "$def" | head -n 1; }
norm() { sed -E 's/^验收(：|:)[[:space:]]*//; s/[[:space:]]+/ /g; s/^ //; s/ $//'; }
no=()

# ---- 公共条件
v="${verdict#VERDICT: }"; v="${v%% *}"
[[ "$v" == PASS ]] || no+=("测试结论 ${v:-空}（须为 PASS）")
has '^ATTRIB OK' || no+=("提交归属未通过")
has '^SCOPE OK' || no+=("越界改动")
has '^LEFTOVER NONE' || no+=("有遗留文件")
has '^WEAKEN OK' || no+=("测试有改动")
has '^RISK NONE' || no+=("高风险区域改动")
def_hash="$(cfield def_hash)"
if has '^DEF OK' && [[ -f "$def" && -n "$def_hash" && "$(sha <"$def")" == "$def_hash" ]]; then :; elif has '^DEF (OK|NONE)'; then no+=("冻结的任务定义缺失或对不上"); else no+=("任务定义被改动"); fi
(( added )) && no+=("本轮挂了待决策")
split="$(bash "$SK/verify_split.sh" "$report" "$(cfield task)" "$(cfield nonce)" 2>/dev/null)" || split="ASSUME BEHAVIOR 1"$'\n'"RULE_C no"
printf '%s\n' "$split" | grep -qE '^ASSUME (NONE|IMPL)' || no+=("有影响行为的取舍（[行为] 假设）")
# DERIVED / GATE 宁严勿宽：DERIVED 里出现 High / Critical 字样（不分大小写、不管写法）就不免验；审查有「未复现」的发现也不免验
derived="$(rfield DERIVED | tr '\n' ' ')"
printf '%s' "$derived" | grep -qiE 'high|critical' && no+=("遗留未修 High/Critical")
gate_nr="$(rfield GATE | tr '\n' ' ' | sed -nE 's/.*未复现[[:space:]]*[:：]?[[:space:]]*([^；;]*).*/\1/p' | sed -E 's/[[:space:]]+$//')"
[[ -n "$gate_nr" && "$gate_nr" != "—" && "$gate_nr" != "-" ]] && no+=("审查发现未复现未修")
[[ -n "$(d 外部验证)" ]] && no+=("有外部验证")

if (( ${#no[@]} )); then (IFS='、'; echo "AUTO no ${no[*]}"); exit 0; fi

# ---- 三条任一
pri="$(d 优先级)"; acc="$(d 验收)"; how="$(d 验收方式)"; dp="$(d 默认通过)"
rep_acc="$(rfield ACCEPTANCE | tr '\n' ' ' | sed -E 's/[[:space:]]+$//')"
src=other; [[ "$rep_acc" =~ （来源：[[:space:]]*backlog[[:space:]]*）[[:space:]]*$ ]] && src=backlog
rep_acc="$(printf '%s' "$rep_acc" | sed -E 's/[[:space:]]*（来源：[^）]*）[[:space:]]*$//' | norm)"
same=0; [[ -n "$(printf '%s' "$acc" | norm)" && "$(printf '%s' "$acc" | norm)" == "$rep_acc" ]] && same=1
# 验收方式按「、」拆，必须有一项正好是「验收方式：自动」（后面可跟说明括号）
auto_how=0; printf '%s\n' "$how" | tr '、' '\n' | grep -qE '^[[:space:]]*验收方式[:：][[:space:]]*自动([[:space:]]*（.*）)?[[:space:]]*$' && auto_how=1

has '^ONLY_TESTS yes' && { echo "AUTO a"; exit 0; }
reasons=()
if [[ $auto_how == 1 && "$pri" =~ ^P[23]$ && $src == backlog && $same == 1 && "$acc" != *AI\ 拟* && "$acc" != *AI拟* ]]; then
  echo "AUTO b"; exit 0
fi
printf '%s\n' "$split" | grep -qx 'RULE_C yes' || reasons+=("有需人判断项")
has '^UI no' || reasons+=("改了界面 / 文案文件")
[[ "$pri" == P0 ]] && reasons+=("P0 由人收口")
[[ "$dp" =~ 否 ]] && reasons+=("默认通过：否")
(( same )) || reasons+=("验收标准与任务行不一致")
if (( ${#reasons[@]} == 0 )); then echo "AUTO c"; exit 0; fi
(IFS='、'; echo "AUTO no ${reasons[*]}")
