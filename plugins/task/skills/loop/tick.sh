#!/usr/bin/env bash
# 心跳预判：把 /task:loop 心跳里能机器判定的部分做掉，只有真要调度员动手时才让它加载 loop 技能。
# 心跳每 4 分钟一次，插件的 prompt.submit 钩子先跑本脚本：NOOP 直接把 prompt 丢掉（不进模型，零成本）；
# WARM / ACT 原样放行，结论经 .claude/auto/tick-hook 交给同一次心跳里调度员再跑的本脚本（WARM 只回「·」，缓存热着）。
#   用法：tick.sh            （在项目根执行）
#         tick.sh --mark-idle（调度员进入「D. 空闲」时调用：记下此刻 backlog / dev-plan 的指纹与空闲起点，没变就不再唤醒它）
#   输出一行：NOOP <原因> | WARM <原因> | ACT <原因> [细节]
#     ACT 的原因：resume（phase=accepting/accepted 被打断） report（worker 报告已产出） timeout（开工 ≥ workerTimeout，缺省 3 小时）
#                 watchdog（IDLE/SPIN，未催促过） watchdog-stop（催促后 ≥ watchdogGrace，缺省 40 分钟，仍停滞） watchdog-error（检测失败，未记过）
#                 phase（current 的 phase 不认识）；report 只认 report_seen 行数之后的新报告 inbox（有新投递） pool（backlog / dev-plan 自上次空闲后有变化）
#                 verify（今天还没做待验证到期检查） dispatch（phase=running 却没有 output 行、开工已过 10 分钟：派发可能没完成）
#                 stop（空闲超过 idleStop 分钟：停机，省掉继续挂机的成本）
#     WARM 的原因：worker（worker 在跑且看门狗判正常，开工 60 分钟内——报告随时会到，保温比冷启动便宜）
#                 idle（刚闲下来，前 2 次心跳保温，需求方或投递随时可能来）
#   退出码：0=NOOP  3=WARM  1=ACT  2=用法错误
#   两个时限读 backlog 头部的 `**workerTimeout：** <分钟>` / `**watchdogGrace：** <分钟>`（worker_progress.sh --limits 解析，非法值回落缺省）。
#   空闲停机读 `**idleStop：** <分钟>`（缺省 120，0 = 不自动停；写法认不出也回落缺省）。
#   写操作：worker_progress.sh 恢复 OK 时删掉 current 的 nudged / watch_ok 行（规则「恢复 OK 时删掉，下次停滞重新计数」）；
#          WARM idle 时把计数写进 idle-warm-n，--mark-idle 时清零；钩子调用判出 WARM / ACT 时写 tick-hook（见 emit）。
# 兼容 macOS bash 3.2 + BSD 工具，也兼容 GNU。
set -uo pipefail

SK="$(cd "$(dirname "$0")" && pwd)"
A=.claude/auto
# 插件的心跳钩子带 TASK_TICK_FROM_HOOK=1 调用：判出 WARM / ACT 时把结论记进 tick-hook，心跳原样交给模型后，
# 模型按心跳 prompt 再跑一次本脚本，直接取这份结论（只取一次、120 秒内有效），同一次心跳不会判两遍、记两次数。
emit() {
  local rc="$1"; shift
  echo "$*"
  # 先写临时文件再 mv：同时读的一方要么拿到完整的三行，要么拿不到
  if [[ "${TASK_TICK_FROM_HOOK:-}" == 1 && -d "$A" ]]; then
    printf '%s\n%s\n%s\n' "$now" "$rc" "$*" > "$A/tick-hook.$$" && mv -f "$A/tick-hook.$$" "$A/tick-hook"
  fi
  exit "$rc"
}
noop() { echo "NOOP $*"; exit 0; }
warm() { emit 3 "WARM $*"; }
act() { emit 1 "ACT $*"; }
# 指纹含 git status：脏着进空闲、之后原样提交的，提交后指纹也会变
sig() { { cat .claude/backlog.md .claude/dev-plan.md; git status --porcelain -- .claude/backlog.md .claude/dev-plan.md; } 2>/dev/null | cksum | tr -s ' ' | cut -d' ' -f1-2; }

# 空闲多久自动停机：backlog 头部 `**idleStop：** <分钟>`（缺省 120，0 = 不自动停）。
# 口径同 worker_progress.sh --limits：只看第一条 --- 之前的头部、同一个键取第一行、键与单位不分大小写、
# 全角半角冒号都认、全角空格按半角；0–1440 的整数，其他写法回落缺省。
idle_stop_min() {
  local head line v re='^([0-9]{1,4})[[:space:]]*(分钟|minutes|minute|mins|min|m)?[[:space:]]*((（|\().*)?$'
  head="$(sed -n '1,/^---[[:space:]]*$/p' .claude/backlog.md 2>/dev/null)"
  line="$(printf '%s\n' "$head" | grep -iE -m1 '^\*\*idleStop(\*\*)?[[:space:]]*(：|:)')"
  [[ -n "$line" ]] || { echo 120; return 0; }
  line="${line//　/ }"
  v="$(printf '%s' "$line" | sed -E 's/^\*\*[A-Za-z]+(\*\*)?[[:space:]]*(：|:)[[:space:]]*(\*\*)?[[:space:]]*//; s/[[:space:]]+$//' | tr 'A-Z' 'a-z')"
  if [[ "$v" =~ $re ]] && (( 10#${BASH_REMATCH[1]} <= 1440 )); then echo $(( 10#${BASH_REMATCH[1]} )); else echo 120; fi
}

if [[ "${1:-}" == "--mark-idle" ]]; then
  [[ -d "$A" ]] || { echo "用法: 在项目根执行（缺 ${A}）" >&2; exit 2; }
  sig > "$A/idle-sig"
  date +%s > "$A/idle-since"
  echo 0 > "$A/idle-warm-n"
  echo "OK"; exit 0
fi
[[ -z "${1:-}" ]] || { echo "用法: $0 [--mark-idle]" >&2; exit 2; }

now="$(date +%s)"
if [[ "${TASK_TICK_FROM_HOOK:-}" == 1 ]]; then
  rm -f "$A/tick-hook"
elif [[ -f "$A/tick-hook" ]]; then
  { read -r at; read -r rc; IFS= read -r line; } < "$A/tick-hook"
  rm -f "$A/tick-hook"
  if [[ "$at" =~ ^[0-9]+$ ]] && (( now - at <= 120 )) && [[ ( "$rc" == 1 && "$line" == "ACT "* ) || ( "$rc" == 3 && "$line" == "WARM "* ) ]]; then
    echo "$line"; exit "$rc"
  fi
fi

# 循环是否在跑：只看最后一条 START / STOP 行（与 VERIFY、qtask、面板同口径）
last="$(grep -E '\| (START|STOP) \|' "$A/run.log" 2>/dev/null | tail -n 1)"
[[ "$last" == *"| START |"* ]] || noop 循环未运行

cur="$A/current"
if [[ -f "$cur" ]]; then
  field() { sed -n "s/^$1=//p" "$cur" | head -n 1; }
  task="$(field task)"; phase="$(field phase)"; nonce="$(field nonce)"; output="$(field output)"; started="$(field started)"
  seen="$(field report_seen)"; [[ "$seen" =~ ^[0-9]+$ ]] || seen=0
  lim="$(bash "$SK/worker_progress.sh" --limits)"
  grace="$(printf '%s' "$lim" | sed -n 's/.*grace=\([0-9][0-9]*\).*/\1/p')"; [[ -n "$grace" ]] || grace=2400
  hard="$(printf '%s' "$lim" | sed -n 's/.*timeout=\([0-9][0-9]*\).*/\1/p')"; [[ -n "$hard" ]] || hard=10800
  case "$phase" in
    accepting|accepted) act resume "phase=$phase" ;;
    halted) noop "已叫停（${task}）" ;;
    running|review_pending) ;;
    *) act phase "phase=${phase:-空}" ;;
  esac
  # 口令只出现在 worker 的报告里（派发 prompt 写的是「报告口令：」，auto 模板里是占位符）。
  # review_pending 时旧报告还在 output 里：进入时调度员把当时的行数记成 report_seen，只认之后的新报告
  if [[ -n "$nonce" && -n "$output" && -e "$output" ]]; then
    hits="$(grep -cF "NONCE: $nonce" "$output" 2>/dev/null)"
    (( ${hits:-0} > seen )) && act report "$task"
  fi
  # 派出后调度员才补 output 行（B7）：一直没有，多半是 Agent 调用被拒 / 中断，或补行前上下文被清理
  if [[ "$phase" == running ]] && ! grep -q '^output=' "$cur"; then
    [[ "$started" =~ ^[0-9]+$ ]] && (( now - started >= 600 )) && act dispatch "$task"
    noop "刚派发，等 output（${task}）"
  fi
  [[ "$started" =~ ^[0-9]+$ ]] && (( now - started >= hard )) && act timeout "$task"
  if [[ "$phase" == review_pending ]]; then
    [[ "$started" =~ ^[0-9]+$ ]] && (( now - started < 3600 )) && warm "等代审查修复（${task}）"
    noop "等代审查修复，已过保温窗口（${task}）"
  fi

  wp="$(bash "$SK/worker_progress.sh" "$cur" 2>&1)"; rc=$?
  case $rc in
    0)
      if grep -qE '^(nudged|watch_ok)=' "$cur"; then
        tmp="$cur.tick.$$"; grep -vE '^(nudged|watch_ok)=' "$cur" > "$tmp" && mv "$tmp" "$cur"
      fi
      # 报告随时会到：开工 60 分钟内保温（一次冷启动比这期间的保温贵）；再长就不划算，交给完成通知自己付那一次
      [[ "$started" =~ ^[0-9]+$ ]] && (( now - started < 3600 )) && warm "worker 正常（$task ${wp}）"
      noop "worker 正常，已过保温窗口（$task ${wp}）" ;;
    1)
      watch_ok="$(field watch_ok)"; nudged="$(field nudged)"
      [[ "$watch_ok" =~ ^[0-9]+$ ]] && (( now - watch_ok < 3600 )) && noop "长步骤已判正常（$task ${wp}）"
      [[ "$nudged" =~ ^[0-9]+$ ]] || act watchdog "$task $wp"
      (( now - nudged >= grace )) && act watchdog-stop "$task $wp"
      noop "已催促，等待（$task ${wp}）" ;;
    *)
      reason="$(printf '%s' "$wp" | head -n 1)"
      grep -qF "| $task | WATCHDOG | 检测失败：$reason" "$A/run.log" 2>/dev/null && noop "看门狗检测失败已记录（${task}）"
      act watchdog-error "$task 检测失败：$reason" ;;
  esac
fi

n=0
for f in .claude/inbox/*.md; do [[ -f "$f" ]] && n=$((n + 1)); done  # glob 不含点开头文件
(( n > 0 )) && act inbox "$n"
[[ -f "$A/idle-sig" && "$(cat "$A/idle-sig")" == "$(sig)" ]] || act pool
[[ "$(cat "$A/verify-checked" 2>/dev/null)" == "$(date +%F)" ]] || act verify
# 空闲：超过 idleStop 分钟没动静就停机（一直挂着只是替没人要的投递付保底成本），
# 刚闲下来的前 2 次心跳保温（需求方通常就在这几分钟里追加一句）
since="$(cat "$A/idle-since" 2>/dev/null)"; [[ "$since" =~ ^[0-9]+$ ]] || since=0
stop_min="$(idle_stop_min)"
if (( stop_min > 0 && since > 0 && now - since >= stop_min * 60 )); then
  act stop "空闲 $(( (now - since) / 60 )) 分钟"
fi
wn="$(cat "$A/idle-warm-n" 2>/dev/null)"; [[ "$wn" =~ ^[0-9]+$ ]] || wn=0
if (( wn < 2 )); then
  echo $(( wn + 1 )) > "$A/idle-warm-n"
  warm "空闲（$(( wn + 1 ))/2）"
fi
noop 空闲
