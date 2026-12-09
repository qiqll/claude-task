#!/usr/bin/env bash
# tick.sh 的两个时限可在 backlog 头部配置：
#   `**workerTimeout：** <分钟>`（开工多久仍无报告 → ACT timeout，缺省 180）
#   `**watchdogGrace：** <分钟>`（催促后仍停滞多久 → ACT watchdog-stop，缺省 40）
#   缺行时行为与写死的 3 小时 / 40 分钟一致；非法值（字母、0、超过 1440、小数、2h、带单位「小时」）回落缺省并列在 --limits 的 bad=。
#   用法：bash tests/watchdog_limits_test.sh（在仓库任意位置运行，需要 git、perl）
set -uo pipefail

sk="$(cd "$(dirname "$0")/.." && pwd)/plugins/task/skills/loop"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
eq() {  # $1=说明 $2=期望 $3=实际
  if [[ "$3" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1：期望「$2」，实际「$3」"; fails=$((fails + 1)); fi
}
starts() {  # $1=说明 $2=期望开头 $3=实际（必须只有一行）
  if [[ "$3" == "$2"* && "$3" != *$'\n'* ]]; then echo "ok   $1"; else echo "FAIL $1：期望以「$2」开头，实际「$3」"; fails=$((fails + 1)); fi
}

repo="$tmp/repo"; mkdir -p "$repo/.claude/auto"
cd "$repo" || exit 1
git init -q . && git config user.email t@t && git config user.name t
printf '# 任务待办池\n' > .claude/backlog.md; printf '# 计划\n' > .claude/dev-plan.md
git add .claude/backlog.md .claude/dev-plan.md && git commit -qm init
echo "2026-12-07 10:00 | START | max=10 hours=8" > .claude/auto/run.log
out="$tmp/worker.output"; : > "$out"
now="$(date +%s)"

# $1=backlog 头部的配置行（可多行，空 = 不写） 写进 backlog 并提交，避免工作区变化干扰看门狗
setconf() {
  { printf '# 任务待办池\n'; [[ -n "$1" ]] && printf '%s\n' "$1"; } > .claude/backlog.md
  git add .claude/backlog.md && git commit -qm conf --allow-empty
}
# $1=started 距今秒数 $2=nudged 距今秒数（空 = 未催促）；output 与 HEAD 都设成 2 小时前，worker_progress 判 IDLE
setcur() {
  local t=$((now - 7200))
  perl -e 'utime $ARGV[0], $ARGV[0], $ARGV[1]' "$t" "$out"
  { echo "task=T-001"; echo "nonce=abcd1234"; echo "phase=running"; echo "start_sha=$(git rev-parse HEAD)"
    echo "dirty="; echo "started=$((now - $1))"; echo "output=$out"
    [[ -n "${2:-}" ]] && echo "nudged=$((now - $2))"; } > .claude/auto/current
}
tick() { bash "$sk/tick.sh" 2>&1; }  # 含 stderr：eq 比整行、starts 要求只有一行，多出来的行都算失败
limits() { bash "$sk/worker_progress.sh" --limits 2>&1; }

# ---- --limits 解析 ----
setconf ""
eq "缺行用缺省" "grace=2400 timeout=10800" "$(limits)"
setconf $'**watchdogGrace：** 20（分钟；催促后仍停滞多久停掉 worker）\n**workerTimeout：** 60（分钟）'
eq "全角冒号 + 括号说明" "grace=1200 timeout=3600" "$(limits)"
setconf $'**watchdogGrace:** 15 分钟\n**WorkerTimeout**: 090 min'
eq "半角冒号、单位、大小写、前导零按十进制" "grace=900 timeout=5400" "$(limits)"
setconf $'**watchdogGrace：** abc\n**workerTimeout：** 0'
eq "字母与 0 回落缺省" "grace=2400 timeout=10800 bad=watchdogGrace,workerTimeout" "$(limits)"
setconf $'**watchdogGrace：** 2h\n**workerTimeout：** 1441'
eq "2h 与超上限回落缺省" "grace=2400 timeout=10800 bad=watchdogGrace,workerTimeout" "$(limits)"
setconf $'**watchdogGrace：** 1.5\n**workerTimeout：** 3 小时'
eq "小数与「小时」回落缺省" "grace=2400 timeout=10800 bad=watchdogGrace,workerTimeout" "$(limits)"
setconf $'**workerTimeout：** 99999999999999999999'
eq "超长数字回落缺省" "grace=2400 timeout=10800 bad=workerTimeout" "$(limits)"
setconf $'**workerTimeout：** 1440'
eq "上限 1440 可用" "grace=2400 timeout=86400" "$(limits)"
setconf $'**workerTimeoutX：** 600\n**watchdogGraceMore：** 5'
eq "键名前缀碰撞不算" "grace=2400 timeout=10800" "$(limits)"
setconf $'**workerTimeout：** 60 min\n**workerTimeout：** 30'
eq "同键多行取第一行" "grace=2400 timeout=3600" "$(limits)"
setconf $'---\n| T-001 | x |\n**workerTimeout：** 5'
eq "--- 之后的正文不算配置" "grace=2400 timeout=10800" "$(limits)"
setconf $'**watchdogGrace：** 25 MIN\n**workerTimeout：** 30　分钟（全角空格）'
eq "单位大写、全角空格（当前 locale）" "grace=1500 timeout=1800" "$(limits)"
eq "全角空格（C locale）" "grace=1500 timeout=1800" "$(LC_ALL=C limits)"
eq "全角空格（UTF-8 locale）" "grace=1500 timeout=1800" "$(LC_ALL=en_US.UTF-8 limits)"

# ---- tick.sh 硬超时 ----
setconf ""
setcur $((10800 - 120)); starts "缺省：开工 2h58m 不超时" "ACT watchdog " "$(tick)"
setcur 10800;            eq "缺省：开工 3h 超时" "ACT timeout T-001" "$(tick)"
setconf $'**workerTimeout：** 60'
setcur 3660;             eq "workerTimeout 60：开工 61 分钟超时" "ACT timeout T-001" "$(tick)"
setconf $'**workerTimeout：** 600'
setcur 10800;            starts "workerTimeout 600：开工 3h 不超时" "ACT watchdog " "$(tick)"
setconf $'**workerTimeout：** 3 小时'
setcur 10800;            eq "非法 workerTimeout 按缺省 3h 超时" "ACT timeout T-001" "$(tick)"

# ---- tick.sh 催促后宽限 ----
setconf ""
setcur 7200 $((2400 - 60)); starts "缺省：催促后 39 分钟继续等" "NOOP 已催促，等待" "$(tick)"
setcur 7200 2400;           starts "缺省：催促后 40 分钟停掉" "ACT watchdog-stop T-001" "$(tick)"
setconf $'**watchdogGrace：** 20'
setcur 7200 1260;           starts "watchdogGrace 20：催促后 21 分钟停掉" "ACT watchdog-stop T-001" "$(tick)"
setconf $'**watchdogGrace：** 90'
setcur 7200 2400;           starts "watchdogGrace 90：催促后 40 分钟继续等" "NOOP 已催促，等待" "$(tick)"
setconf $'**watchdogGrace：** 0'
setcur 7200 2400;           starts "非法 watchdogGrace 按缺省 40 分钟停掉" "ACT watchdog-stop T-001" "$(tick)"

# ---- tick.sh 派发没完成（current 没有 output 行）----
setconf ""
nooutput() { setcur "$1"; grep -v '^output=' .claude/auto/current > "$tmp/cur" && mv "$tmp/cur" .claude/auto/current; }
nooutput 60;   starts "没有 output、刚派 1 分钟：等" "NOOP 刚派发，等 output" "$(tick)"
nooutput 600;  eq "没有 output、过了 10 分钟：叫调度员核对" "ACT dispatch T-001" "$(tick)"
nooutput 20000; eq "没有 output 先于超时判定" "ACT dispatch T-001" "$(tick)"

echo
if (( fails )); then echo "$fails 项失败"; exit 1; fi
echo "全部通过"
