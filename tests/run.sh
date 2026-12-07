#!/usr/bin/env bash
# 一条命令跑仓库里两类测试，给 /task:loop 的 TEST_CMD 用（它只允许单条命令，路径参数要覆盖改动的测试文件）：
#   *.sh                       → bash 跑这支 shell 测试
#   *.test.ts / *.test.tsx     → 往上找到含 .claude-plugin/plugin.json 的插件根（不越出仓库；仓库根的 marketplace.json 不算），
#                                claude plugin test 跑整个插件
#   目录                        → 在插件里：跑该插件的测试；名为 tests 的目录：跑其中每支 *.sh；其他目录：跑其中的 *_test.sh
#   同一支脚本 / 同一个插件只跑一次。失败行统一成 `FAILED <仓库相对路径>::<用例名>`（用例名里的空格换成 _），
#   供 verify_tests.sh 按用例比对基线：shell 测试的 `FAIL 名称：…` 取全角冒号前，插件测试的 `(fail) 名称 [耗时]` 按所在文件；
#   用例名解析不出时补一行 `FAILED <路径>`。
#   用法：bash tests/run.sh <路径…>（在仓库内执行）
#   退出码：0=全部通过  1=有失败  2=用法错误 / 路径不存在或认不出 / 一个测试都没跑到
set -uo pipefail

(( $# )) || { echo "用法: $0 <路径…>" >&2; exit 2; }
top="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "须在 git 仓库内执行" >&2; exit 2; }
top="$(cd "$top" && pwd -P)"
self="$(cd "$(dirname "$0")" && pwd -P)/$(basename "$0")"
fails=0; ran=0; bad=0; done_list=$'\n'

abspath() { if [[ -d "$1" ]]; then (cd "$1" && pwd -P); else echo "$(cd "$(dirname "$1")" && pwd -P)/$(basename "$1")"; fi; }
rel() { [[ "$1" == "$top" ]] && echo . || echo "${1#"$top"/}"; }
seen() { [[ "$done_list" == *$'\n'"$1"$'\n'* ]] && return 0; done_list="$done_list$1"$'\n'; return 1; }

plugin_root() {  # $1=绝对路径 → 含 .claude-plugin/plugin.json 的最近上级目录，到仓库根为止；找不到输出空
  local d="$1"; [[ -d "$d" ]] || d="$(dirname "$d")"
  while [[ "$d" == "$top" || "$d" == "$top/"* ]]; do
    [[ -f "$d/.claude-plugin/plugin.json" ]] && { echo "$d"; return; }
    [[ "$d" == "$top" ]] && return
    d="$(dirname "$d")"
  done
}
run_plugin() {  # $1=插件根绝对路径
  seen "$1" && return 0
  local r; r="$(rel "$1")"; ran=$((ran + 1))
  echo "== claude plugin test $r"
  claude plugin test "$1" 2>&1 | awk -v root="$r" '
    { print }
    /^[^ (].*\.test\.tsx?:$/ { f = substr($0, 1, length($0) - 1) }
    /^\(fail\) / { n = substr($0, 8); sub(/ \[[0-9.]+m?s\]$/, "", n); gsub(/ /, "_", n); out[++k] = "FAILED " root "/" f "::" n }
    END { for (i = 1; i <= k; i++) print out[i] }'
  (( PIPESTATUS[0] )) && { echo "FAILED $r"; fails=$((fails + 1)); }
  return 0
}
run_sh() {  # $1=脚本绝对路径
  [[ "$1" == "$self" ]] && return 0
  seen "$1" && return 0
  local r; r="$(rel "$1")"; ran=$((ran + 1))
  echo "== bash $r"
  bash "$1" 2>&1 | awk -v f="$r" '
    /^FAIL / { n = substr($0, 6); i = index(n, "："); if (i) n = substr(n, 1, i - 1); gsub(/ /, "_", n)
               print "FAILED " f "::" n " - " substr($0, 6); next }
    { print }'
  (( PIPESTATUS[0] )) && { echo "FAILED $r"; fails=$((fails + 1)); }
  return 0
}

for p in "$@"; do
  [[ -e "$p" ]] || { echo "路径不存在: $p" >&2; bad=1; continue; }
  a="$(abspath "$p")"
  [[ "$a" == "$top" || "$a" == "$top/"* ]] || { echo "路径不在仓库内: $p" >&2; bad=1; continue; }
  before=$ran
  case "$a" in
    *.sh) [[ -f "$a" ]] && run_sh "$a" ;;
    *.test.ts|*.test.tsx) r="$(plugin_root "$a")"; [[ -n "$r" ]] && run_plugin "$r" ;;
    *)
      if [[ -d "$a" ]]; then
        r="$(plugin_root "$a")"
        if [[ -n "$r" ]]; then run_plugin "$r"
        elif [[ "$(basename "$a")" == tests ]]; then for f in "$a"/*.sh; do [[ -f "$f" ]] && run_sh "$f"; done
        else for f in "$a"/*_test.sh; do [[ -f "$f" ]] && run_sh "$f"; done
        fi
      fi ;;
  esac
  # 认不出、或认出了却什么都没跑（且不是前面已经跑过的同一项）→ 不静默放过
  if (( ran == before )); then
    case "$a" in
      "$self") echo "不能只跑入口脚本本身: $p" >&2; bad=1 ;;
      *.sh|*.test.ts|*.test.tsx) [[ "$done_list" == *$'\n'"$a"$'\n'* || -n "$(plugin_root "$a")" ]] || { echo "认不出的路径: $p" >&2; bad=1; } ;;
      *) [[ -n "$(plugin_root "$a")" ]] || { echo "目录里没有可跑的测试: $p" >&2; bad=1; } ;;
    esac
  fi
done

echo
(( ran )) || { echo "没有跑任何测试" >&2; exit 2; }
if (( fails )); then echo "$fails 组测试失败"; exit 1; fi
(( bad )) && { echo "测试都通过了，但有路径认不出（见上）" >&2; exit 2; }
echo "全部通过"
