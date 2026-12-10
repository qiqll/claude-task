#!/usr/bin/env bash
# /task:loop C1：从 worker 报告拆出「机器可验」与「需人判断」，判 VERIFY §2 规则 (c) 的报告侧条件，并给出「怎么验」。
#   用法：verify_split.sh <报告文件> [<任务 ID> <报告口令>]
#     报告文件里含 === TASK-AUTO REPORT === … === END REPORT ===，有多块取最后一块；
#     给了任务 ID 和口令时，块内 TASK: / NONCE: 必须一致（防读到上一个任务残留的报告），不一致退出 2。
#   只读报告，不碰 git；公共条件（PASS、WEAKEN OK、RISK NONE、UI no 等）由调度员另判。
#   字段值可以写在 KEY: 同一行，也可以写在下面几行（到下一个 KEY: 为止，列表符号 - / 1. 去掉）；
#   VERIFY_MACHINE / VERIFY_HUMAN / ASSUMPTIONS 只有明写 — 才算「没有」，空值不算（ASSUMPTIONS 整行都没有按没有算）。
#   输出（每项一行，顺序固定）：
#     FORMAT NEW | FORMAT LEGACY        报告有 VERIFY_HUMAN 字段（新格式）/ 只有旧的 VERIFY
#     MACHINE yes | MACHINE no          VERIFY_MACHINE 不是 —（worker 说明了 TEST_CMD 覆盖哪些检查）
#     ASSUME NONE | ASSUME IMPL <n> | ASSUME BEHAVIOR <n>
#                                       ASSUMPTIONS 按 ；/; 切条：全是 [实现] 开头 → IMPL；有一条不是（含没标签的）
#                                       或任何地方出现 [行为] → BEHAVIOR，n 为这类条数（至少 1）
#     HUMAN <n>                         去掉调度员已跑过的命令后，剩下的需人判断步骤数（0 = 没有）
#     RULE_C yes | RULE_C no            报告侧满足规则 (c)：NEW、MACHINE yes、ASSUME 不是 BEHAVIOR、HUMAN 0
#     HOWTO <怎么验> | HOWTO —           剩下的步骤用 → 连起来（| 写成 \|，反引号外的 ; ； · 换成逗号，反引号里的命令原样保留，可直接写进 backlog）；没有剩下的写 —
#   步骤按反引号外的 → / -> 切。「已跑过的命令」= TEST_CMD（空白归一、\| 还原后比较，外层反引号去掉）：
#     一步里的反引号命令都是它，去掉命令和「跑 / 看末行全部通过」这类填充词后什么都不剩 → 这一步删掉；
#     还剩别的内容（打开界面、核对文案…）→ 保留，只去掉命令；没有反引号的步骤一律保留。
#   VERIFY_MACHINE 里像命令（含空格）的反引号段不是 TEST_CMD 的，调度员没跑过，算一步需人判断（跑 `<命令>`），排在最前；
#     不含空格的反引号段（文件名、函数名）不算命令。
#   退出码：0=跑完  2=用法错误 / 找不到报告块 / TASK、NONCE 对不上
# 兼容 macOS bash 3.2 + BSD awk，也兼容 GNU。
set -uo pipefail

f="${1:-}"; want_task="${2:-}"; want_nonce="${3:-}"
[[ -n "$f" && -f "$f" ]] || { echo "用法: $0 <报告文件> [<任务 ID> <报告口令>]" >&2; exit 2; }

block="$(awk '
  /^=== TASK-AUTO REPORT ===[[:space:]]*$/ { inb = 1; cur = ""; next }
  /^=== END REPORT ===[[:space:]]*$/ { if (inb) { last = cur; got = 1 } inb = 0; next }
  inb { cur = cur $0 "\n" }
  END { if (!got) exit 1; printf "%s", last }' "$f")" || { echo "找不到报告块: $f" >&2; exit 2; }
# 单行字段都在 DERIVED: / BRIEF: 之前；后面是多行正文，里面碰巧以 VERIFY_HUMAN: 开头的行不算字段
block="$(printf '%s\n' "$block" | awk '/^(DERIVED|BRIEF):/ { exit } { print }')"

# 字段值：KEY: 后的内容，加上下一个 KEY: 之前的续行（去掉列表符号），用 $2 连接；去掉首尾空白
field() {
  printf '%s\n' "$block" | awk -v k="$1" -v sep="${2:-}" '
    function trim(x) { gsub(/^[ \t]+|[ \t\r]+$/, "", x); return x }
    on && /^[A-Z][A-Z_]*:/ { exit }
    !on && index($0, k ":") == 1 { on = 1; v = trim(substr($0, length(k) + 2)); next }
    on { t = trim($0); sub(/^([-*•]|[0-9]+[.、)）])[ \t]*/, "", t); if (t != "") v = (v == "" ? t : v sep t) }
    END { print v }'
}
has_field() { printf '%s\n' "$block" | grep -q "^$1:"; }
none() { [[ "$1" == "—" || "$1" == "-" ]]; }
norm() { printf '%s' "$1" | sed 's/\\|/|/g' | tr -s ' \t' '  ' | sed 's/^ //; s/ $//'; }
# 反引号段，每段一行（不含反引号）
ticks() { printf '%s\n' "$1" | awk '{ s = $0; while (match(s, /`[^`]*`/)) { print substr(s, RSTART + 1, RLENGTH - 2); s = substr(s, RSTART + RLENGTH) } }'; }
# 按反引号外的 → / -> 切步骤，每步一行
split_steps() {
  printf '%s\n' "$1" | awk '{ n = split($0, seg, "`"); out = ""
    for (i = 1; i <= n; i++) { s = seg[i]; if (i % 2) { gsub(/→/, "\001", s); gsub(/->/, "\001", s) } out = out (i > 1 ? "`" : "") s }
    m = split(out, st, "\001"); for (i = 1; i <= m; i++) print st[i] }'
}

if [[ -n "$want_task$want_nonce" ]]; then
  [[ "$(field TASK)" == "$want_task" && "$(field NONCE)" == "$want_nonce" ]] ||
    { echo "报告的 TASK / NONCE 与 $want_task / $want_nonce 不符: $f" >&2; exit 2; }
fi

test_cmd="$(field TEST_CMD ' ')"; test_cmd="${test_cmd#\`}"; test_cmd="${test_cmd%\`}"; test_cmd="$(norm "$test_cmd")"
machine="$(field VERIFY_MACHINE ' ')"
if has_field VERIFY_HUMAN; then format=NEW; human="$(field VERIFY_HUMAN ' → ')"; else format=LEGACY; human="$(field VERIFY ' → ')"; fi
mach=no; [[ -n "$machine" ]] && ! none "$machine" && mach=yes

# ---- 假设
assume="NONE"
a="$(field ASSUMPTIONS '；')"
if has_field ASSUMPTIONS && ! none "$a"; then
  if [[ -z "$a" ]]; then assume="BEHAVIOR 1"   # 字段空着：说不清有没有，按有算
  else
    read -r impl beh < <(printf '%s\n' "$a" | awk '{ gsub(/；/, ";"); n = split($0, it, ";"); i0 = 0; b = 0
      for (i = 1; i <= n; i++) { t = it[i]; gsub(/^[ \t]+|[ \t]+$/, "", t); if (t == "") continue
        if ((index(t, "[实现]") == 1 || index(t, "【实现】") == 1) && index(t, "[行为]") == 0 && index(t, "【行为】") == 0) i0++; else b++ }
      print i0, b }')
    if (( beh > 0 )); then assume="BEHAVIOR $beh"; elif (( impl > 0 )); then assume="IMPL $impl"; fi
  fi
fi

# ---- 需人判断的步骤
is_test_cmd() { [[ -n "$test_cmd" && "$(norm "$1")" == "$test_cmd" ]]; }
steps=()
if [[ "$mach" == yes ]]; then
  while IFS= read -r c; do
    c="$(norm "$c")"; [[ "$c" == *" "* ]] || continue
    is_test_cmd "$c" && continue
    steps+=("跑 \`$c\`")
  done < <(ticks "$machine")
fi
if ! none "$human"; then
  [[ -z "$human" ]] && human="按 worker 报告的 VERIFY_HUMAN 核对（报告里这一项是空的）"
  while IFS= read -r s; do
    s="$(norm "$s")"; [[ -z "$s" ]] && continue
    cmds="$(ticks "$s")"
    if [[ -n "$cmds" ]]; then
      other=0
      while IFS= read -r c; do is_test_cmd "$c" || { other=1; break; }; done <<< "$cmds"
      if (( ! other )); then
        # 命令全是 TEST_CMD：去掉命令，剩下的只是「跑 / 看末行全部通过」之类 → 删这一步；否则保留其余内容
        rest="$(printf '%s' "$s" | sed 's/`[^`]*`//g')"
        filler="$(printf '%s' "$rest" | sed -E 's/跑|运行|执行|看|确认|检查|末行|最后一行|输出|结果|显示|全部|都|均|通过|全绿|绿|passed|pass|ok|OK|项|个|用例|测试|后|并|和|再|然后|即可|[0-9]+|[[:space:][:punct:]]|，|、|。|：|「|」|（|）//g')"
        [[ -z "$filler" ]] && continue
        s="$(norm "$rest")"
        s="$(printf '%s' "$s" | sed -E 's/^(跑|运行|执行)[[:space:]]*//; s/^(后|并且|并|然后|再|，|,)[[:space:]]*//')"
      fi
    fi
    steps+=("$s")
  done < <(split_steps "$human")
fi
n=${#steps[@]}
howto="—"
if (( n )); then
  howto="${steps[0]}"; for ((i = 1; i < n; i++)); do howto="$howto → ${steps[$i]}"; done
  # backlog 表格单元格的格式硬规则（VERIFY §1）：| 一律 \|；反引号外不出现 ; ； ·（面板与 accept_checks 按它们切子句，
  # 闭合的反引号段里不切，命令原样保留，复制出来能跑）
  # 落单的反引号去掉：写进 backlog 后它会和别的子句里的反引号配对，把中间的子句吞掉
  howto="$(printf '%s' "$howto" | sed 's/\\|/|/g; s/|/\\|/g' | awk '
    { t = $0; if (gsub(/`/, "`", t) % 2) { n = split($0, p, "`"); s = p[1]; for (i = 2; i <= n; i++) s = s (i == n ? "" : "`") p[i]; $0 = s } }
    function prose(x) { gsub(/ · /, "，", x); gsub(/；/, "，", x); gsub(/;/, "，", x); return x }
    { s = $0; out = ""
      while (match(s, /`[^`]*`/)) { out = out prose(substr(s, 1, RSTART - 1)) substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH) }
      print out prose(s) }')"
fi

rc=no
[[ "$format" == NEW && "$mach" == yes && "$assume" != BEHAVIOR* && $n -eq 0 ]] && rc=yes

echo "FORMAT $format"
echo "MACHINE $mach"
echo "ASSUME $assume"
echo "HUMAN $n"
echo "RULE_C $rc"
echo "HOWTO $howto"
exit 0
