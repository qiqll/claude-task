#!/usr/bin/env bash
# 心跳闸门的前提：tick.sh 用退出码把「无事可做」分成三档，插件的 prompt.submit 钩子据此决定丢不丢。
#   0 = NOOP（丢弃，不进模型）  3 = WARM（只回一句「·」，保温缓存）  1 = ACT（叫醒调度员）
# 覆盖：
#   - worker 正常在跑、开工 60 分钟内 → WARM worker；超过 60 分钟 → NOOP（再保温不如让完成通知付一次冷启动）
#   - review_pending 等 worker 修 → WARM
#   - 刚闲下来的前 2 次心跳 → WARM 空闲，之后 NOOP 空闲
#   - 空闲 ≥ `**idleStop：**` 分钟 → ACT stop（缺省 120，0 = 不自动停，非法值回落缺省）
#   - `--mark-idle` 写 idle-since 并把 idle-warm-n 清零
#   - 钩子（TASK_TICK_FROM_HOOK=1）判出 WARM / ACT 时留结论，同一次心跳模型再跑时取用一次，不重判、不重复记数
#   用法：bash tests/heartbeat_tick_test.sh（在仓库任意位置运行，需要 git、perl）
set -uo pipefail

sk="$(cd "$(dirname "$0")/.." && pwd)/plugins/task/skills/loop"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
eq() {  # $1=说明 $2=期望 $3=实际
  if [[ "$3" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1：期望「$2」，实际「$3」"; fails=$((fails + 1)); fi
}
starts() {  # $1=说明 $2=期望开头 $3=实际
  if [[ "$3" == "$2"* && "$3" != *$'\n'* ]]; then echo "ok   $1"; else echo "FAIL $1：期望以「$2」开头，实际「$3」"; fails=$((fails + 1)); fi
}

repo="$tmp/repo"; mkdir -p "$repo/.claude/auto" "$repo/.claude/inbox"
cd "$repo" || exit 1
git init -q . && git config user.email t@t && git config user.name t
printf '# 任务待办池\n' > .claude/backlog.md; printf '# 计划\n' > .claude/dev-plan.md
git add .claude/backlog.md .claude/dev-plan.md && git commit -qm init
echo "2026-12-07 10:00 | START | max=10 hours=8" > .claude/auto/run.log
date +%F > .claude/auto/verify-checked
out="$tmp/worker.output"; : > "$out"
now="$(date +%s)"

setconf() {  # $1=backlog 头部的配置行（空 = 不写）
  { printf '# 任务待办池\n'; [[ -n "$1" ]] && printf '%s\n' "$1"; } > .claude/backlog.md
  git add .claude/backlog.md && git commit -qm conf --allow-empty
}
setcur() {  # $1=started 距今秒数 $2=phase（缺省 running）$3=额外行
  local t=$((now - 600))
  perl -e 'utime $ARGV[0], $ARGV[0], $ARGV[1]' "$t" "$out"
  { echo "task=T-001"; echo "nonce=abcd1234"; echo "phase=${2:-running}"; echo "start_sha=$(git rev-parse HEAD)"
    echo "dirty="; echo "started=$((now - $1))"; echo "output=$out"; [[ -n "${3:-}" ]] && echo "$3"; } > .claude/auto/current
}
runtick() { out_line="$(bash "$sk/tick.sh" 2>&1)"; rc=$?; }
bumptree() { printf 'x\n' >> notes.txt; }  # 工作区在这之后有变化 → 看门狗不判 SPIN
idle() { bash "$sk/tick.sh" --mark-idle > /dev/null; echo $((now - $1)) > .claude/auto/idle-since; }

# ---- worker 在跑：保温窗口内 WARM，超过就 NOOP ----
setconf ""
setcur 600
runtick; eq "开工 10 分钟、看门狗正常：WARM（退出码 3）" "3" "$rc"; starts "WARM 原因" "WARM worker 正常（T-001" "$out_line"
setcur 3700; bumptree
runtick; eq "开工 62 分钟：不再保温（退出码 0）" "0" "$rc"; starts "NOOP 原因" "NOOP worker 正常，已过保温窗口（T-001" "$out_line"
rm -f notes.txt

# ---- review_pending：等 worker 修，保温 ----
setcur 600 review_pending "report_seen=99"
runtick; eq "review_pending：WARM（退出码 3）" "3" "$rc"; starts "WARM 原因" "WARM 等代审查修复（T-001）" "$out_line"
setcur 3700 review_pending "report_seen=99"
runtick; eq "review_pending 超过 60 分钟：不再保温（退出码 0）" "0" "$rc"; starts "NOOP 原因" "NOOP 等代审查修复，已过保温窗口（T-001）" "$out_line"

# ---- 空闲：前 2 次 WARM，之后 NOOP ----
rm -f .claude/auto/current
setconf ""
bash "$sk/tick.sh" --mark-idle > /dev/null
eq "--mark-idle 记空闲起点" "$(date +%F)" "$(date -r "$(cat .claude/auto/idle-since)" +%F)"
eq "--mark-idle 清零保温计数" "0" "$(cat .claude/auto/idle-warm-n)"
runtick; eq "刚闲下第 1 次：WARM（退出码 3）" "3" "$rc"; starts "WARM 原因" "WARM 空闲（1/2）" "$out_line"
runtick; starts "刚闲下第 2 次" "WARM 空闲（2/2）" "$out_line"
runtick; eq "第 3 次起不再保温（退出码 0）" "0" "$rc"; eq "NOOP 原因" "NOOP 空闲" "$out_line"

# ---- 空闲超时：ACT stop ----
echo $((now - 7200)) > .claude/auto/idle-since
runtick; eq "空闲 120 分钟（缺省）：ACT（退出码 1）" "1" "$rc"; eq "ACT 原因" "ACT stop 空闲 120 分钟" "$out_line"
setconf $'**idleStop：** 0'
idle 86400
runtick; eq "idleStop 0：不自动停（回到保温）" "3" "$rc"; starts "WARM 原因" "WARM 空闲（1/2）" "$out_line"
setconf $'**idleStop：** 5'
idle 360
runtick; eq "idleStop 5：空闲 6 分钟停机" "1" "$rc"; eq "ACT 原因" "ACT stop 空闲 6 分钟" "$out_line"
setconf $'**idleStop:** 10 分钟（半角冒号、单位）'
idle 660
runtick; eq "写法认：空闲 11 分钟停机" "1" "$rc"; eq "ACT 原因" "ACT stop 空闲 11 分钟" "$out_line"
setconf $'**idleStop：** abc'
idle 7200
runtick; eq "写法不认：回落缺省 120 分钟" "1" "$rc"; eq "ACT 原因" "ACT stop 空闲 120 分钟" "$out_line"
setconf $'**idleStop：** 1\n**idleStop：** 900'
idle 120
runtick; eq "同键多行取第一行" "1" "$rc"; eq "ACT 原因" "ACT stop 空闲 2 分钟" "$out_line"

# ---- 钩子判过的心跳：模型在同一次心跳里再跑，取钩子的结论，不重判、不重复记数 ----
rm -f .claude/auto/current
setconf ""
bash "$sk/tick.sh" --mark-idle > /dev/null
hook() { out_line="$(TASK_TICK_FROM_HOOK=1 bash "$sk/tick.sh" 2>&1)"; rc=$?; }
hook;    eq "钩子调用：WARM 1/2" "WARM 空闲（1/2）" "$out_line"
runtick; eq "随后模型自跑：取钩子结论" "WARM 空闲（1/2）" "$out_line"; eq "退出码同钩子" "3" "$rc"
eq "计数没有被模型那次再加" "1" "$(cat .claude/auto/idle-warm-n)"
runtick; eq "结论只取一次：再跑就重新判" "WARM 空闲（2/2）" "$out_line"
hook;    eq "钩子判 NOOP 不留结论" "NOOP 空闲" "$out_line"
[[ -f .claude/auto/tick-hook ]] && { echo "FAIL NOOP 不该写 tick-hook"; fails=$((fails + 1)); } || echo "ok   NOOP 不写 tick-hook"
printf '%s\n%s\n%s\n' "$((now - 600))" 1 "ACT report T-009" > .claude/auto/tick-hook
runtick; eq "过期的钩子结论不用" "NOOP 空闲" "$out_line"
printf '%s\n%s\n%s\n' "$now" 1 "ACT report T-009" > .claude/auto/tick-hook
runtick; eq "新鲜的 ACT 结论原样取用" "ACT report T-009" "$out_line"; eq "退出码 1" "1" "$rc"
printf '%s\n%s\n%s\n' "$now" 1 "WARM 空闲（1/2）" > .claude/auto/tick-hook
runtick; eq "退出码与整行对不上：作废重判" "NOOP 空闲" "$out_line"
printf '%s\n' "$now" > .claude/auto/tick-hook
runtick; eq "残缺的结论文件：作废重判" "NOOP 空闲" "$out_line"
printf '%s\n%s\n%s\n' "$now" 1 "ACT report T-009" > .claude/auto/tick-hook
hook; eq "钩子调用不取旧结论、自己重判" "NOOP 空闲" "$out_line"
[[ -f .claude/auto/tick-hook ]] && { echo "FAIL 钩子调用应清掉旧结论"; fails=$((fails + 1)); } || echo "ok   钩子调用清掉旧结论"

echo
if (( fails )); then echo "$fails 项失败"; exit 1; fi
echo "全部通过"
