#!/usr/bin/env bash
# verify_tests.sh 的入口脚本是本任务新加的（如 bash tests/run.sh tests/x.sh 的 tests/run.sh）时，基线用同一入口跑：
#   开工提交上没有入口、后面跟着开工提交上已有的路径 → 基线叠上 HEAD 里提交的入口（BASE_ENTRY:），失败名与交付同口径；
#   叠加后入口自己报的、裸用例名不算既有失败；入口没提交 → UNVERIFIABLE；入口后面没有已有路径（入口本身就是新测试）、
#   入口开工就有、入口是被忽略的环境文件都不叠加；红转绿时带已有路径参数的新测试仍能判出 REDGREEN；
#   红转绿经运行器入口（后面跟测试文件 / 目录）跑时入口不算改过的测试文件，裸用例名照样归给新测试。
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

# 7. 入口是被忽略的环境文件（.venv 里的脚本，基线经软链也有）→ 不叠加、不判 UNVERIFIABLE
mkrepo "$tmp/r7"
printf '.venv/\n' >.gitignore; git add .gitignore && git commit -qm ignore && start=$(git rev-parse HEAD)
mkdir -p .venv/bin; printf '%s\n' "$runner" >.venv/bin/run; chmod +x .venv/bin/run
printf '# touched\n' >>tests/a_test.sh; git commit -qam touch
vt_run "$start" '.venv/bin/run tests/a_test.sh'
check_not "环境目录里的入口不叠加" 'BASE_ENTRY|UNVERIFIABLE'
check "环境目录里的入口 → PASS_PREEXISTING 1" '^VERDICT: PASS_PREEXISTING 1$'

# 8. 带已有路径参数的新测试（bash tests/check_test.sh README.md）在开工提交上也红 → 不能当既有失败
mkrepo "$tmp/r8"
printf 'readme\n' >README.md; git add README.md && git commit -qm readme && start=$(git rev-parse HEAD)
printf 'grep -q feature "$1" || { echo "FAIL has_feature"; exit 1; }\n' >tests/check_test.sh
git add tests/check_test.sh && git commit -qm check
vt_run "$start" 'bash tests/check_test.sh README.md'
check "新测试叠进基线也红 → 仍是 FAIL_NEW 1" '^VERDICT: FAIL_NEW 1$'
check "新测试的用例报为新失败" '^  NEW: has_feature$'

# 9. 新入口自己报错（失败归到入口本身）→ 不能当既有失败
mkrepo "$tmp/r9"
printf '%s\necho "FAILED tests/run.sh::selfcheck"\n' "${runner%exit \$rc}" >tests/run.sh; echo 'exit 1' >>tests/run.sh
git add tests/run.sh && git commit -qm runner
vt_run "$start" 'bash tests/run.sh tests/a_test.sh'
check "入口自己的失败 → FAIL_NEW 1" '^VERDICT: FAIL_NEW 1$'
check "入口自己的失败报为新失败" '^  NEW: tests/run.sh::selfcheck$'
check_not "已有路径的失败仍算既有" '^  NEW: tests/a_test.sh::case1$'

# 10. 红转绿：带已有路径参数的新测试，交付通过、开工提交上红 → REDGREEN，不被叠加的 plain 基线抵消
mkrepo "$tmp/r10"
printf 'readme\n' >README.md; git add README.md && git commit -qm readme && start=$(git rev-parse HEAD)
printf 'grep -q feature "$1" || { echo "FAIL has_feature"; exit 1; }\n' >tests/check_test.sh
printf 'readme feature\n' >README.md
git add tests/check_test.sh README.md && git commit -qm feature
vt_run --red-green "$start" 'bash tests/check_test.sh README.md'
check "新测试先红后绿" '^  REDGREEN: has_feature$'
check "红转绿通过 → PASS" '^VERDICT: PASS$'

# 11–13. 红转绿经 tests/ 下的运行器入口跑：入口不算改过的测试文件，新测试只打裸用例名（node --test 风格 ✖ 用例）也能归属
#   运行器原样转发测试输出（不改写成「路径::用例」）；目录参数跑其中每支 *_test.sh。开工提交：src/lib.sh 的 feature 是错的，a_test.sh 会过
passthru='#!/usr/bin/env bash
rc=0
for a in "$@"; do
  if [[ -d "$a" ]]; then fs=$(ls "$a"/*_test.sh); else fs="$a"; fi
  for f in $fs; do bash "$f" || rc=1; done
done
exit $rc'
mkrg() {  # $1=目录：开工提交 + 交付（新运行器 tests/run.sh、新测试 tests/b_test.sh、修好 feature）
  rm -rf "$1"; mkdir -p "$1/tests" "$1/src"; cd "$1" || exit 1
  git init -q --template= && git config user.email t@t && git config user.name t && git config commit.gpgsign false && git config core.hooksPath /dev/null
  printf 'feature() { echo no; }\n' >src/lib.sh
  printf 'echo ok\n' >tests/a_test.sh
  git add -A && git commit -qm base && start=$(git rev-parse HEAD)
  printf '%s\n' "$passthru" >tests/run.sh
  printf 'source src/lib.sh\n[[ "$(feature)" == yes ]] || { echo "✖ case_b (0.1ms)"; exit 1; }\n' >tests/b_test.sh
  printf 'feature() { echo yes; }\n' >src/lib.sh
  git add -A && git commit -qm feature
}
mkrg "$tmp/r11"
vt_run --red-green "$start" 'bash tests/run.sh tests/a_test.sh tests/b_test.sh'
check "运行器入口 + 裸用例名 → 归给新测试" '^  REDGREEN: case_b$'
check_not "运行器入口不让归属变模糊" 'RED_GREEN_AMBIGUOUS'
check "运行器入口红转绿 → PASS" '^VERDICT: PASS$'

mkrg "$tmp/r12"
vt_run --red-green "$start" 'bash tests/run.sh tests'
check "运行器入口跟测试目录 → 同样归给新测试" '^  REDGREEN: case_b$'
check "运行器入口跟测试目录 → PASS" '^VERDICT: PASS$'

# 13. 只改了运行器入口、测试没动 → 入口不算测试文件，FAIL_NOT_RED
mkrepo "$tmp/r13"
printf 'echo ok\n' >tests/a_test.sh; git commit -qam green && start=$(git rev-parse HEAD)
printf '%s\n' "$passthru" >tests/run.sh
git add tests/run.sh && git commit -qm runner
vt_run --red-green "$start" 'bash tests/run.sh tests/a_test.sh'
check "只加运行器 → FAIL_NOT_RED 没改测试文件" '^VERDICT: FAIL_NOT_RED 交付没有新增或改动测试文件'

# 14. node --test 新测试排第一（tests/a.test.js 是新的，后面跟开工就有的 tests/b.test.js）→ 第一个文件是测试不是运行器
#   用假的 node（跳过 --test，逐个 bash 跑），不依赖本机装 node
mkdir -p "$tmp/bin"; printf '#!/usr/bin/env bash\nrc=0\nfor f in "$@"; do [[ "$f" == --test ]] && continue; bash "$f" || rc=1; done\nexit $rc\n' >"$tmp/bin/node"
chmod +x "$tmp/bin/node"
rm -rf "$tmp/r14"; mkdir -p "$tmp/r14/tests" "$tmp/r14/src"; cd "$tmp/r14" || exit 1
git init -q --template= && git config user.email t@t && git config user.name t && git config commit.gpgsign false && git config core.hooksPath /dev/null
printf 'feature() { echo no; }\n' >src/lib.sh; printf 'echo ok\n' >tests/b.test.js
git add -A && git commit -qm base && start=$(git rev-parse HEAD)
printf 'source src/lib.sh\n[[ "$(feature)" == yes ]] || { echo "✖ case_a (0.1ms)"; exit 1; }\n' >tests/a.test.js
printf 'feature() { echo yes; }\n' >src/lib.sh
git add -A && git commit -qm feature
PATH="$tmp/bin:$PATH" vt_run --red-green "$start" 'node --test tests/a.test.js tests/b.test.js'
check "node --test 第一个新测试不当运行器 → REDGREEN" '^  REDGREEN: case_a$'
check "node --test 新测试排第一 → PASS" '^VERDICT: PASS$'

# 15. 入口是新测试、参数是 tests/ 下的数据（tests/fixtures/expect.txt）→ 入口仍算测试，不当运行器
mkrepo "$tmp/r15"
mkdir -p tests/fixtures; printf 'yes\n' >tests/fixtures/expect.txt; printf 'feature() { echo no; }\n' >lib.sh
git add -A && git commit -qm fixture && start=$(git rev-parse HEAD)
printf 'source lib.sh\n[[ "$(feature)" == "$(cat "$1")" ]] || { echo "FAIL matches"; exit 1; }\n' >tests/check_test.sh
printf 'feature() { echo yes; }\n' >lib.sh
git add -A && git commit -qm feature
vt_run --red-green "$start" 'bash tests/check_test.sh tests/fixtures/expect.txt'
check "参数是 tests/ 下的数据 → 入口仍是测试，REDGREEN" '^  REDGREEN: matches$'
check "参数是 tests/ 下的数据 → PASS" '^VERDICT: PASS$'

if (( fails )); then echo "$fails failed"; exit 1; fi
echo "all passed"
