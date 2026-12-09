#!/usr/bin/env bash
# 心跳预判：把 /task:loop 心跳里能机器判定的部分做掉，只有真要调度员动手时才让它加载 loop 技能。
# 心跳每 20 分钟一次，大多数时候无事可做（worker 在跑且正常、或池空等投递）；整篇 SKILL.md 每次重进上下文太贵。
#   用法：tick.sh            （在项目根执行）
#         tick.sh --mark-idle（调度员进入「D. 空闲」时调用：记下此刻 backlog / dev-plan 的指纹，没变就不再唤醒它）
#   输出一行：NOOP <原因> | ACT <原因> [细节]
#     ACT 的原因：resume（phase=accepting/accepted 被打断） report（worker 报告已产出） timeout（开工 ≥ workerTimeout，缺省 3 小时）
#                 watchdog（IDLE/SPIN，未催促过） watchdog-stop（催促后 ≥ watchdogGrace，缺省 40 分钟，仍停滞） watchdog-error（检测失败，未记过）
#                 phase（current 的 phase 不认识）；report 只认 report_seen 行数之后的新报告 inbox（有新投递） pool（backlog / dev-plan 自上次空闲后有变化）
#                 verify（今天还没做待验证到期检查） dispatch（phase=running 却没有 output 行、开工已过 10 分钟：派发可能没完成）
#   退出码：0=NOOP  1=ACT  2=用法错误
#   两个时限读 backlog 头部的 `**workerTimeout：** <分钟>` / `**watchdogGrace：** <分钟>`（worker_progress.sh --limits 解析，非法值回落缺省）。
#   唯一的写操作：worker_progress.sh 恢复 OK 时删掉 current 的 nudged / watch_ok 行（规则「恢复 OK 时删掉，下次停滞重新计数」）。
# 兼容 macOS bash 3.2 + BSD 工具，也兼容 GNU。
set -uo pipefail

SK="$(cd "$(dirname "$0")" && pwd)"
A=.claude/auto
noop() { echo "NOOP $*"; exit 0; }
act() { echo "ACT $*"; exit 1; }
# 指纹含 git status：脏着进空闲、之后原样提交的，提交后指纹也会变
sig() { { cat .claude/backlog.md .claude/dev-plan.md; git status --porcelain -- .claude/backlog.md .claude/dev-plan.md; } 2>/dev/null | cksum | tr -s ' ' | cut -d' ' -f1-2; }

if [[ "${1:-}" == "--mark-idle" ]]; then
  [[ -d "$A" ]] || { echo "用法: 在项目根执行（缺 ${A}）" >&2; exit 2; }
  sig > "$A/idle-sig"; echo "OK"; exit 0
fi
[[ -z "${1:-}" ]] || { echo "用法: $0 [--mark-idle]" >&2; exit 2; }

# 循环是否在跑：只看最后一条 START / STOP 行（与 VERIFY、qtask、面板同口径）
last="$(grep -E '\| (START|STOP) \|' "$A/run.log" 2>/dev/null | tail -n 1)"
[[ "$last" == *"| START |"* ]] || noop 循环未运行

now="$(date +%s)"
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
  [[ "$phase" == review_pending ]] && noop "等代审查修复（${task}）"

  wp="$(bash "$SK/worker_progress.sh" "$cur" 2>&1)"; rc=$?
  case $rc in
    0)
      if grep -qE '^(nudged|watch_ok)=' "$cur"; then
        tmp="$cur.tick.$$"; grep -vE '^(nudged|watch_ok)=' "$cur" > "$tmp" && mv "$tmp" "$cur"
      fi
      noop "worker 正常（$task ${wp}）" ;;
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
noop 空闲
