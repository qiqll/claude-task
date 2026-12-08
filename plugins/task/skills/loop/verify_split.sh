#!/usr/bin/env bash
# /task:loop C1：从 worker 报告拆出「机器可验」与「需人判断」，判 VERIFY §2 规则 (c) 的报告侧条件，并给出「怎么验」。
#   用法：verify_split.sh <报告文件>（文件里含 === TASK-AUTO REPORT === … === END REPORT ===，有多块取最后一块）
#   只读报告，不碰 git；公共条件（PASS、WEAKEN OK、RISK NONE、UI no 等）由调度员另判。
#   输出（每项一行，顺序固定）：
#     FORMAT NEW | FORMAT LEGACY        报告有 VERIFY_HUMAN 字段（新格式）/ 只有旧的 VERIFY
#     MACHINE yes | MACHINE no          VERIFY_MACHINE 不是 —（worker 说明了 TEST_CMD 覆盖哪些检查）
#     ASSUME NONE | ASSUME IMPL <n> | ASSUME BEHAVIOR <n>
#                                       ASSUMPTIONS 按 ；/; 切条：全是 [实现] 开头 → IMPL；有一条不是（含没标签的）→ BEHAVIOR，n 为这类条数
#     HUMAN <n>                         去掉调度员已跑过的命令后，剩下的需人判断步骤数（0 = 没有）
#     RULE_C yes | RULE_C no            报告侧满足规则 (c)：NEW、MACHINE yes、ASSUME 不是 BEHAVIOR、HUMAN 0
#     HOWTO <怎么验> | HOWTO —           剩下的步骤用 → 连起来；没有剩下的写 —
#   「已跑过的命令」= TEST_CMD（空白归一后比较，外层反引号去掉）。一步里所有反引号命令都是它 → 这一步删掉；
#   没有反引号的步骤（看界面、核对文案、确认取舍…）一律保留。VERIFY_MACHINE 里出现 TEST_CMD 以外的反引号命令，
#   调度员没跑过，算一步需人判断（跑 `<命令>`），排在最前。
#   退出码：0=跑完  2=用法错误 / 找不到报告块
# 兼容 macOS bash 3.2 + BSD awk，也兼容 GNU。
set -uo pipefail

f="${1:-}"
[[ -n "$f" && -f "$f" ]] || { echo "用法: $0 <报告文件>" >&2; exit 2; }

block="$(awk '
  /^=== TASK-AUTO REPORT ===[[:space:]]*$/ { inb = 1; cur = ""; next }
  /^=== END REPORT ===[[:space:]]*$/ { if (inb) { last = cur; got = 1 } inb = 0; next }
  inb { cur = cur $0 "\n" }
  END { if (!got) exit 1; printf "%s", last }' "$f")" || { echo "找不到报告块: $f" >&2; exit 2; }
# 单行字段都在 DERIVED: / BRIEF: 之前；后面是多行正文，里面碰巧以 VERIFY_HUMAN: 开头的行不算字段
block="$(printf '%s\n' "$block" | awk '/^(DERIVED|BRIEF):/ { exit } { print }')"

# 单行字段：第一条 KEY: 行的值，去掉首尾空白
field() { printf '%s\n' "$block" | awk -v k="$1" 'index($0, k ":") == 1 { v = substr($0, length(k) + 2); gsub(/^[ \t]+|[ \t\r]+$/, "", v); print v; exit }'; }
has_field() { printf '%s\n' "$block" | grep -q "^$1:"; }
none() { [[ -z "$1" || "$1" == "—" || "$1" == "-" ]]; }
norm() { printf '%s' "$1" | tr -s ' \t' '  ' | sed 's/^ //; s/ $//'; }
# 反引号段，每段一行（不含反引号）
ticks() { printf '%s\n' "$1" | awk '{ s = $0; while (match(s, /`[^`]*`/)) { print substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, RSTART + RLENGTH) } }'; }

test_cmd="$(field TEST_CMD)"; test_cmd="${test_cmd#\`}"; test_cmd="${test_cmd%\`}"; test_cmd="$(norm "$test_cmd")"
machine="$(field VERIFY_MACHINE)"
if has_field VERIFY_HUMAN; then format=NEW; human="$(field VERIFY_HUMAN)"; else format=LEGACY; human="$(field VERIFY)"; fi
mach=no; none "$machine" || mach=yes

# ---- 假设
assume="NONE"
a="$(field ASSUMPTIONS)"
if ! none "$a"; then
  read -r impl beh < <(printf '%s\n' "$a" | awk '{ gsub(/；/, ";"); n = split($0, it, ";"); i0 = 0; b = 0
    for (i = 1; i <= n; i++) { t = it[i]; gsub(/^[ \t]+|[ \t]+$/, "", t); if (t == "") continue
      if (index(t, "[实现]") == 1 || index(t, "【实现】") == 1) i0++; else b++ }
    print i0, b }')
  if (( beh > 0 )); then assume="BEHAVIOR $beh"; elif (( impl > 0 )); then assume="IMPL $impl"; fi
fi

# ---- 需人判断的步骤：去掉只含 TEST_CMD 的步骤；VERIFY_MACHINE 里调度员没跑过的命令补在最前
steps=()
if ! none "$machine"; then
  while IFS= read -r c; do
    c="$(norm "$c")"; [[ -z "$c" || "$c" == "$test_cmd" ]] && continue
    steps+=("跑 \`$c\`")
  done < <(ticks "$machine")
fi
if ! none "$human"; then
  rest="$human"
  while :; do
    s="${rest%%→*}"; s="$(norm "$s")"
    if [[ -n "$s" ]]; then
      cmds="$(ticks "$s")"; keep=0
      if [[ -z "$cmds" ]]; then keep=1
      else
        while IFS= read -r c; do [[ "$(norm "$c")" == "$test_cmd" && -n "$test_cmd" ]] || { keep=1; break; }; done <<< "$cmds"
      fi
      (( keep )) && steps+=("$s")
    fi
    [[ "$rest" == *→* ]] || break
    rest="${rest#*→}"
  done
fi
n=${#steps[@]}
howto="—"
if (( n )); then howto="${steps[0]}"; for ((i = 1; i < n; i++)); do howto="$howto → ${steps[$i]}"; done; fi

rc=no
[[ "$format" == NEW && "$mach" == yes && "$assume" != BEHAVIOR* && $n -eq 0 ]] && rc=yes

echo "FORMAT $format"
echo "MACHINE $mach"
echo "ASSUME $assume"
echo "HUMAN $n"
echo "RULE_C $rc"
echo "HOWTO $howto"
exit 0
