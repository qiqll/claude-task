#!/usr/bin/env bash
# verify_tests.sh 能从 pytest-xdist（-n）的输出里提取失败用例名：
#   short test summary 的 FAILED / ERROR 行、-v 的 [gwN] [ nn%] FAILED 进度行都能取到用例名，进度行的 [gwN] / 百分比不进用例名；
#   失败顺序随 worker 调度变化，与基线比对不受影响；-q 又关掉 summary（取不到用例名）判 FAIL_UNPARSED，不做签名比对。
#   输出样本按 pytest 8 + pytest-xdist 3.8 的实际输出删减。
#   用法：bash tests/verify_tests_xdist.sh（在仓库任意位置运行，需要 git、python3、perl）
set -uo pipefail

vt="$(cd "$(dirname "$0")/.." && pwd)/plugins/task/skills/loop/verify_tests.sh"
# 不受外层 git 环境与用户配置影响（hook / rebase exec 里继承的 GIT_DIR、全局 hooksPath、模板 hooks、签名）
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
check() {  # $1=说明 $2=期望出现的行（正则）
  if grep -qE -- "$2" "$tmp/log"; then echo "ok   $1"; else echo "FAIL $1：输出里没有 /$2/"; fails=$((fails + 1)); fi
}
check_not() {
  if grep -qE -- "$2" "$tmp/log"; then echo "FAIL $1：输出里不该有 /$2/"; fails=$((fails + 1)); else echo "ok   $1"; fi
}

# 基线：-n 2 -q 的输出，2 个失败 + 1 个 ERROR
base_out='..FFE[gw1] node down: Not properly terminated
==================================== ERRORS ====================================
__________________________ ERROR at setup of test_err __________________________
[gw0] darwin -- Python 3.12.11 /tmp/v/bin/python3
E       RuntimeError: fx
=================================== FAILURES ===================================
_________________________________ test_bad _____________________________________
[gw1] darwin -- Python 3.12.11 /tmp/v/bin/python3
E   assert 1 == 2
_________________________________ TestK.test_m _________________________________
[gw0] darwin -- Python 3.12.11 /tmp/v/bin/python3
E   ValueError: boom - x
=========================== short test summary info ============================
FAILED tests/test_a.py::TestK::test_m - ValueError: boom - x
FAILED tests/test_a.py::test_bad - assert 1 == 2
ERROR tests/test_a.py::test_err - RuntimeError: fx
=================== 2 failed, 2 passed, 1 error in 0.34s ======================='

# 交付：-n 2 -v 的输出，基线那 3 个换了顺序，另有参数化用例与 worker 崩溃两个新失败
head_out='[gw1] [ 14%] PASSED tests/test_a.py::test_param[1]
[gw0] [ 28%] PASSED tests/test_a.py::test_ok
[gw1] [ 42%] FAILED tests/test_a.py::test_param[2]
[gw0] [ 57%] FAILED tests/test_a.py::test_bad
[gw1] [ 71%] FAILED tests/test_a.py::TestK::test_m
[gw0] [ 85%] ERROR tests/test_a.py::test_err
tests/test_b.py::test_crash
[gw1] node down: Not properly terminated
[gw1] [100%] FAILED tests/test_b.py::test_crash
replacing crashed worker gw1
=========================== short test summary info ============================
FAILED tests/test_a.py::test_param[2] - assert 2 == 1
FAILED tests/test_a.py::test_bad - assert 1 == 2
FAILED tests/test_b.py::test_crash - worker '"'"'gw1'"'"' crashed while running '"'"'test...
FAILED tests/test_a.py::TestK::test_m - ValueError: boom - x
ERROR tests/test_a.py::test_err - RuntimeError: fx
===================== 4 failed, 2 passed, 1 error in 0.34s ====================='

repo="$tmp/repo"; mkdir -p "$repo/tests"; cd "$repo" || exit 1
git init -q --template= && git config user.email t@t && git config user.name t && git config commit.gpgsign false && git config core.hooksPath /dev/null
printf '#!/usr/bin/env bash\ncat tests/out.txt\nexit 1\n' >run_tests.sh   # 假测试运行器：吐出样本输出、退出码 1
printf '%s\n' "$base_out" >tests/out.txt
git add -A && git commit -qm base && start=$(git rev-parse HEAD)

# 1. 交付输出与基线相同（-q：进度行与 [gw1] node down 混在一行）→ 全是既有失败
TASK_FLAKY_PROBE=0 bash "$vt" "$start" 'bash run_tests.sh tests' >"$tmp/log" 2>&1
check "-q 进度行输出、基线同一批失败 → PASS_PREEXISTING 3" '^VERDICT: PASS_PREEXISTING 3$'
check "ERROR 行也算用例" '^  PREEXISTING: tests/test_a.py::test_err$'

# 2. 交付输出多了新失败 → 只报新的那两个，[gwN] 进度行不当用例
printf '%s\n' "$head_out" >tests/out.txt
git commit -qam head
TASK_FLAKY_PROBE=0 bash "$vt" "$start" 'bash run_tests.sh tests' >"$tmp/log" 2>&1
check "多出两个新失败 → FAIL_NEW 2" '^VERDICT: FAIL_NEW 2$'
check "参数化用例名完整保留" '^  NEW: tests/test_a.py::test_param\[2\]$'
check "worker 崩溃的用例按用例名报" '^  NEW: tests/test_b.py::test_crash$'
check_not "基线里就失败的不算新失败" '^  NEW: tests/test_a.py::(test_bad|TestK::test_m|test_err)$'
check_not "进度行不当用例" 'NEW: .*(\[gw|%\]|node down)'

# 3. -v 但关掉 summary（-rN）：从 [gwN] [ nn%] FAILED 进度行取用例名，结论同 2
printf '%s\n' "$head_out" | grep -vE '^(FAILED|ERROR) |short test summary' >tests/out.txt
git commit -qam head-v-no-summary
TASK_FLAKY_PROBE=0 bash "$vt" "$start" 'bash run_tests.sh tests' >"$tmp/log" 2>&1
check "-v 无 summary 也按用例名比对 → FAIL_NEW 2" '^VERDICT: FAIL_NEW 2$'
check "-v 无 summary 取到新失败用例名" '^  NEW: tests/test_a.py::test_param\[2\]$'
check_not "-v 无 summary 进度行的 worker / 百分比不进用例名" 'NEW: .*(\[gw|%\]|node down)'

# 4. -q 又关掉 summary：取不到用例名，签名随 worker 完成先后变化 → FAIL_UNPARSED，不报 FAIL_NEW
printf '%s\n' "$base_out" | grep -vE '^(FAILED|ERROR) |short test summary' >tests/out.txt
git commit -qam head-q-no-summary
TASK_FLAKY_PROBE=0 bash "$vt" "$start" 'bash run_tests.sh tests' >"$tmp/log" 2>&1
check "-q 无 summary → FAIL_UNPARSED" '^VERDICT: FAIL_UNPARSED'
check_not "-q 无 summary 不做签名比对" '^VERDICT: FAIL_NEW'

[[ $fails -eq 0 ]] && echo "all passed" || { echo "$fails failed"; cat "$tmp/log"; exit 1; }
