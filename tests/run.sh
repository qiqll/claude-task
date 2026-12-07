#!/usr/bin/env bash
# 一条命令跑仓库里两类测试，给 /task:loop 的 TEST_CMD 用（它只允许单条命令，路径参数要覆盖改动的测试文件）：
#   *.sh                       → bash 跑这支 shell 测试
#   目录                        → 跑目录下每支 *.sh（不含本脚本）；目录本身在插件里的，再按下一条跑插件测试
#   *.test.ts / *.test.tsx / 插件目录 → 往上找到含 .claude-plugin/plugin.json 的插件根，claude plugin test 跑整个插件（同一插件只跑一次）
#   用法：bash tests/run.sh <路径…>（在仓库根执行）；任一失败退出码 1，路径不存在 / 认不出退出码 2
set -uo pipefail

self="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
(( $# )) || { echo "用法: $0 <路径…>" >&2; exit 2; }
fails=0; ran_plugins=" "

plugin_root() {  # $1=路径 → 输出含 .claude-plugin/plugin.json 的最近上级目录（仓库根的 marketplace.json 不算），找不到输出空
  local d; d="$(cd "$( [[ -d "$1" ]] && echo "$1" || dirname "$1")" && pwd)"
  while [[ "$d" != "/" ]]; do
    [[ -f "$d/.claude-plugin/plugin.json" ]] && { echo "$d"; return; }
    d="$(dirname "$d")"
  done
}
run_plugin() {
  [[ "$ran_plugins" == *" $1 "* ]] && return 0
  ran_plugins="$ran_plugins$1 "
  echo "== claude plugin test $1"
  claude plugin test "$1" || fails=$((fails + 1))
}
run_sh() {
  [[ "$(cd "$(dirname "$1")" && pwd)/$(basename "$1")" == "$self" ]] && return 0
  echo "== bash $1"
  bash "$1" || { echo "FAILED $1"; fails=$((fails + 1)); }
}

for p in "$@"; do
  [[ -e "$p" ]] || { echo "路径不存在: $p" >&2; exit 2; }
  case "$p" in
    *.sh) run_sh "$p" ;;
    *.test.ts|*.test.tsx)
      r="$(plugin_root "$p")"; [[ -n "$r" ]] || { echo "找不到插件根: $p" >&2; exit 2; }
      run_plugin "$r" ;;
    *)
      [[ -d "$p" ]] || { echo "认不出的路径: $p" >&2; exit 2; }
      for f in "$p"/*.sh; do [[ -f "$f" ]] && run_sh "$f"; done
      r="$(plugin_root "$p")"; [[ -n "$r" ]] && run_plugin "$r" ;;
  esac
done

echo
if (( fails )); then echo "$fails 组测试失败"; exit 1; fi
echo "全部通过"
