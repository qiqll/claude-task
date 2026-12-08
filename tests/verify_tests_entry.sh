#!/usr/bin/env bash
# verify_tests.sh 的入口脚本是本任务新加的（如 bash tests/run.sh tests/x.sh 的 tests/run.sh）时，基线用同一入口跑：
#   开工提交上没有入口、后面跟着开工提交上已有的路径 → 基线叠上 HEAD 里提交的入口（BASE_ENTRY:），失败名与交付同口径；
#   入口没提交 → UNVERIFIABLE；入口后面没有已有路径（入口本身就是新测试）不叠加，新测试的失败仍算新失败；入口开工就有不叠加。
#   用法：bash tests/verify_tests_entry.sh（在仓库任意位置运行，需要 git、python3、perl）
set -uo pipefail

vt="$(cd "$(dirname "$0")/.." && pwd)/plugins/task/skills/loop/verify_tests.sh"
# 不受外层 git 环境与用户配置影响（hook / rebase exec 里继承的 GIT_DIR、全局 hooksPath、模板 hooks、签名）
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 TASK_FLAKY_PROBE=0
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
check() {  # $1=说明 $2=期望出现的行（正则）
  if grep -qE -- "$2" "$tmp/log"; then echo "ok   $1"; else echo "FAIL $1：输出里没有 /$2/"; fails=$((fails + 1)); fi
}
check_not() {
  if grep -qE -- "$2" "$tmp/log"; then echo "FAIL $1：输出里不该有 /$2/"; fails=$((fails + 1)); else echo "ok   $1"; fi
}
vt_run() { bash "$vt" "$@" </dev/null >"$tmp/log" 2>&1; }

# 测试脚本只打「FAIL 用例」；入口把它改写成「FAILED 路径::用例」（同 tests/run.sh）。基线若绕过入口直接跑测试，失败名对不上
runner='#!/usr/bin/env bash
rc=0
for f in "$@"; do bash "$f" | sed -nE "s#^FAIL (.*)#FAILED $f::\1#p"; [[ ${PIPESTATUS[0]} -eq 0 ]] || rc=1; done
exit $rc'
mkrepo() {  # $1=目录：开工提交只有 tests/a_test.sh（case1 本来就红）
  rm -rf "$1"; mkdir -p "$1/tests"; cd "$1" || exit 1
  git init -q --template= && git config user.email t@t && git config user.name t && git config commit.gpgsign false && git config core.hooksPath /dev/null
  printf 'echo "FAIL case1"\nexit 1\n' >tests/a_test.sh
  git add -A && git commit -qm base && start=$(git rev-parse HEAD)
}

# 1. 新加入口，失败都是开工就有的 → 基线叠入口，PASS_PREEXISTING
mkrepo "$tmp/r1"
printf '%s\n' "$runner" >tests/run.sh
git add tests/run.sh && git commit -qm runner
vt_run "$start" 'bash tests/run.sh tests/a_test.sh'
check "新入口叠进基线" '^  BASE_ENTRY: tests/run.sh'
check "既有失败不算新失败 → PASS_PREEXISTING 1" '^VERDICT: PASS_PREEXISTING 1$'
check "按入口的用例名比对" '^  PREEXISTING: tests/a_test.sh::case1$'

# 2. 同上，交付还弄坏了 case2 → 只报 case2
printf 'echo "FAIL case1"\necho "FAIL case2"\nexit 1\n' >tests/a_test.sh
git commit -qam broke
vt_run "$start" 'bash tests/run.sh tests/a_test.sh'
check "真正的新失败照报 → FAIL_NEW 1" '^VERDICT: FAIL_NEW 1$'
check "新失败是 case2" '^  NEW: tests/a_test.sh::case2$'
check_not "case1 不算新失败" '^  NEW: tests/a_test.sh::case1$'

# 3. 直接执行入口（./tests/run.sh）→ 叠进去的入口保留可执行位
mkrepo "$tmp/r3"
printf '%s\n' "$runner" >tests/run.sh; chmod +x tests/run.sh
git add tests/run.sh && git commit -qm runner
vt_run "$start" './tests/run.sh tests/a_test.sh'
check "直接执行的新入口叠进基线" '^  BASE_ENTRY: tests/run.sh'
check "可执行位保留 → PASS_PREEXISTING 1" '^VERDICT: PASS_PREEXISTING 1$'

# 4. 新入口没提交 → UNVERIFIABLE
mkrepo "$tmp/r4"
printf '%s\n' "$runner" >tests/run.sh
vt_run "$start" 'bash tests/run.sh tests/a_test.sh'
check "入口未提交 → UNVERIFIABLE" '^VERDICT: UNVERIFIABLE 入口脚本 tests/run.sh 是本任务新加的但没提交'

# 5. 入口本身是新测试（后面没有开工就有的路径）→ 不叠加，它的失败是新失败
mkrepo "$tmp/r5"
printf 'echo "FAIL fresh"\nexit 1\n' >tests/new_test.sh
git add tests/new_test.sh && git commit -qm newtest
vt_run "$start" 'bash tests/new_test.sh'
check_not "新测试不当入口叠加" 'BASE_ENTRY'
check "新测试的失败 → FAIL_NEW 1" '^VERDICT: FAIL_NEW 1$'

# 6. 入口开工就有 → 不叠加，照原样比
mkrepo "$tmp/r6"
printf '%s\n' "$runner" >tests/run.sh
git add tests/run.sh && git commit -qm runner && start=$(git rev-parse HEAD)
printf '# touched\n' >>tests/a_test.sh; git commit -qam touch
vt_run "$start" 'bash tests/run.sh tests/a_test.sh'
check_not "开工就有的入口不叠加" 'BASE_ENTRY'
check "开工就有的入口 → PASS_PREEXISTING 1" '^VERDICT: PASS_PREEXISTING 1$'

if (( fails )); then echo "$fails failed"; exit 1; fi
echo "all passed"
