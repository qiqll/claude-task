#!/usr/bin/env bash
# verify_tests.sh --red-green（先红后绿）：交付后新增 / 改过的测试叠到开工提交上重跑，必须是红的。
#   在临时仓库里用一个 pytest 风格的假运行器（FAILED 文件::用例）和一个 node --test 风格的（✖ 裸用例名）跑：
#   测试天然会过 → FAIL_NOT_RED；新测试先红后绿 → 通过并列出 REDGREEN 用例；裸用例名又改了两个测试文件 → RED_GREEN_AMBIGUOUS；
#   另有没改测试、失败都是开工提交上本来就有的、导入阶段就失败、cd 越出工作区、不带 --red-green 时行为不变、基线 worktree 清干净，
#   用例内 import 失败算先红、setup 出错不算、cd 子目录加绝对路径输出、复核重跑，
#   以及 accept_checks.sh 按冻结的任务定义输出 REDGREEN yes|no。
#   用法：bash tests/verify_tests_redgreen.sh（在仓库任意位置运行，需要 git、python3、perl）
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
check_wt() {  # $1=仓库目录：跑完不留基线 / 叠加 worktree
  if [[ $(git -C "$1" worktree list | wc -l) -eq 1 ]]; then echo "ok   worktree 都删掉了"; else echo "FAIL 留下了 worktree"; fails=$((fails + 1)); fi
}
check_not() {
  if grep -qE -- "$2" "$tmp/log"; then echo "FAIL $1：输出里不该有 /$2/"; fails=$((fails + 1)); else echo "ok   $1"; fi
}

# 假运行器：bash run.sh <目录|文件>…，逐个跑测试文件里的 t_* 函数（先 source src/calc.sh），失败时像 pytest 一样把用例输出加「E   」前缀打出来。
#   「# requires: <路径>」而该路径不存在 → 模拟 pytest 的收集错误（ERROR collecting … / ImportError while importing test module，整轮中断）；
#   「# setup: <命令>」不成立 → 模拟 fixture 出错（ERROR 文件::用例）。REPORT 换成三种失败行：pytest / 裸用例名（node --test）/ 绝对路径
runner='#!/usr/bin/env bash
fail=0
for arg in "$@"; do
  if [[ -d "$arg" ]]; then files=$(ls "$arg"/test_*.sh); else files="$arg"; fi
  for f in $files; do
    req=$(sed -n "s/^# requires: //p" "$f")
    if [[ -n "$req" && ! -e "$req" ]]; then
      echo "______ ERROR collecting $f ______"; echo "ImportError while importing test module $PWD/$f."; echo "E   ModuleNotFoundError: $req"
      echo "ERROR $f"; echo "!!!!!! Interrupted: 1 error during collection !!!!!!"; exit 2
    fi
    setup=$(sed -n "s/^# setup: //p" "$f")
    for t in $(grep -oE "^t_[a-z_]+" "$f"); do
      if [[ -n "$setup" ]] && ! eval "$setup"; then echo "ERROR $f::$t - setup failed"; fail=1; continue; fi
      if o=$( source src/calc.sh; source "$f"; "$t" 2>&1 ); then echo "PASSED $f::$t"; else printf "%s\n" "$o" | sed "s/^/E   /"; REPORT; fail=1; fi
    done
  done
done
exit $fail'
mkrepo() {  # $1=仓库目录 $2=pytest|bare|abs [$3=子目录]：开工提交有个错的 add（实为减法）和对的 mul，tests/ 里一个会过的旧用例
  mkdir -p "$1/${3:-.}/tests" "$1/${3:-.}/src"; cd "$1" || exit 1
  git init -q --template= && git config user.email t@t && git config user.name t && git config commit.gpgsign false && git config core.hooksPath /dev/null
  cd "$1/${3:-.}" || exit 1
  case "$2" in
    bare) printf '%s\n' "${runner//REPORT/echo \"✖ \$t (0.1ms)\"}" >run.sh ;;
    abs) printf '%s\n' "${runner//REPORT/echo \"FAILED \$PWD/\$f::\$t\"}" >run.sh ;;
    *) printf '%s\n' "${runner//REPORT/echo \"FAILED \$f::\$t\"}" >run.sh ;;
  esac
  printf 'add() { echo $(( $1 - $2 )); }\nmul() { echo $(( $1 * $2 )); }\n' >src/calc.sh
  printf 't_old() { [[ "$(mul 2 2)" == 4 ]]; }\n' >tests/test_old.sh
  git add -A && git commit -qm base && start=$(git rev-parse HEAD)
}
fix_add() { printf 'add() { echo $(( $1 + $2 )); }\nmul() { echo $(( $1 * $2 )); }\n' >src/calc.sh; }
add_test() { printf 't_add() { [[ "$(add 2 3)" == 5 ]]; }\n' >tests/test_add.sh; }
mul_test() { printf 't_mul() { [[ "$(mul 2 3)" == 6 ]]; }\n' >tests/test_mul.sh; }
commit() { git add -A && git commit -qm "$1"; }
vtr() { bash "$vt" --red-green "$start" "$@" >"$tmp/log" 2>&1; }

# 1. 测试天然会过：只加了一个测 mul 的用例（mul 本来就对）→ 叠到开工提交上仍然全绿
mkrepo "$tmp/natural" pytest; mul_test; commit natural
vtr 'bash run.sh tests'; rc=$?
check "天然会过的测试 → FAIL_NOT_RED" '^VERDICT: FAIL_NOT_RED 改动的测试叠到开工提交上仍然全部通过'
[[ $rc -ne 0 ]] && echo "ok   FAIL_NOT_RED 退出码非 0" || { echo "FAIL FAIL_NOT_RED 退出码是 0"; fails=$((fails + 1)); }
check "原因里点名改动的测试" 'FAIL_NOT_RED .*tests/test_mul.sh'
bash "$vt" "$start" 'bash run.sh tests' >"$tmp/log" 2>&1
check "不带 --red-green 时行为不变 → PASS" '^VERDICT: PASS$'
check_wt "$tmp/natural"

# 2. 先红后绿：修了 add 并加了测 add 的用例 → 开工提交上 t_add 红、交付后绿
mkrepo "$tmp/fix" pytest; fix_add; add_test; commit fix
vtr 'bash run.sh tests' 900 "$tmp/fix.ev"
check "新测试先红后绿 → PASS" '^VERDICT: PASS$'
check "列出先红后绿的用例" '^  REDGREEN: tests/test_add.sh::t_add$'
check_not "开工提交上本来就过的旧用例不算" 'REDGREEN: .*t_old'
grep -q 'REDGREEN: tests/test_add.sh::t_add' "$tmp/fix.ev" && echo "ok   证据文件记下 REDGREEN 用例" || { echo "FAIL 证据文件没有 REDGREEN"; fails=$((fails + 1)); }
check_wt "$tmp/fix"

# 3. 无法归因：运行器只打裸用例名（✖ t_add），本次又改了两个测试文件 → 转待决策
mkrepo "$tmp/bare2" bare; fix_add; add_test; mul_test; commit bare2
vtr 'bash run.sh tests'
check "裸用例名 + 两个测试文件 → RED_GREEN_AMBIGUOUS" '^VERDICT: RED_GREEN_AMBIGUOUS .*裸用例名'
check "附上叠加后基线的输出" '^先红后绿基线（开工提交 \+ 交付后的测试）输出末 15 行'

# 4. 裸用例名但只改了一个测试文件 → 能归因，通过
mkrepo "$tmp/bare1" bare; fix_add; add_test; commit bare1
vtr 'bash run.sh tests'
check "裸用例名 + 一个测试文件 → PASS" '^VERDICT: PASS$'
check "裸用例名归到唯一改动的测试文件" '^  REDGREEN: t_add$'

# 5. 只修了源码、没动测试 → FAIL_NOT_RED
mkrepo "$tmp/notest" pytest; fix_add; commit notest
vtr 'bash run.sh tests'
check "没改测试文件 → FAIL_NOT_RED" '^VERDICT: FAIL_NOT_RED 交付没有新增或改动测试文件'

# 6. 开工提交上本来就有失败（t_broken），新加的测试天然会过 → 交付侧 PASS_PREEXISTING，先红后绿仍然不过
mkrepo "$tmp/pre" pytest
printf 't_broken() { false; }\n' >tests/test_broken.sh; commit broken; start=$(git rev-parse HEAD)
mul_test; commit pre
vtr 'bash run.sh tests'
check "基线红的全是既有失败 → FAIL_NOT_RED" '^VERDICT: FAIL_NOT_RED 基线上的失败都是开工提交上本来就有的'
# 同一仓库再修 add + 加用例：既有失败仍在，新用例先红后绿 → 保持 PASS_PREEXISTING
fix_add; add_test; commit pre-fix
vtr 'bash run.sh tests'
check "有既有失败时先红后绿照样核对 → PASS_PREEXISTING" '^VERDICT: PASS_PREEXISTING 1$'
check "既有失败不当先红后绿的证据" '^  REDGREEN: tests/test_add.sh::t_add$'
check_not "既有失败不进 REDGREEN" 'REDGREEN: .*t_broken'

# 7. 新测试依赖本次新增的文件：开工提交上收集阶段就失败（测试没跑起来）→ FAIL_UNPARSED
mkrepo "$tmp/collect" pytest; fix_add
printf '# requires: src/new.sh\nt_add() { [[ "$(add 2 3)" == 5 ]]; }\n' >tests/test_add.sh; : >src/new.sh; commit collect
vtr 'bash run.sh tests'
check "开工提交上收集就失败 → FAIL_UNPARSED" '^VERDICT: FAIL_UNPARSED 先红后绿：基线在收集阶段就失败'

# 7b. 新函数的 import 写在用例里：开工提交上用例内报 ImportError（E   ImportError…），这是用例红了，不是收集错误 → 通过
mkrepo "$tmp/incase" pytest
printf 'add() { echo $(( $1 + $2 )); }\nmul() { echo $(( $1 * $2 )); }\nnewf() { echo 1; }\n' >src/calc.sh
printf 't_newf() { type newf >/dev/null 2>&1 || { echo "ImportError: cannot import name newf"; return 1; }; [[ "$(newf)" == 1 ]]; }\n' >tests/test_newf.sh; commit incase
vtr 'bash run.sh tests'
check "用例内 import 失败算先红 → PASS" '^VERDICT: PASS$'
check "用例内 import 失败的用例列为 REDGREEN" '^  REDGREEN: tests/test_newf.sh::t_newf$'

# 7c. 新测试的 fixture 依赖本次新增的数据文件：开工提交上 setup 出错（ERROR 文件::用例），用例没跑到断言 → 不算先红，转待决策
mkrepo "$tmp/setup" pytest; fix_add; : >src/fixture.dat
printf '# setup: [[ -e src/fixture.dat ]]\nt_add() { [[ "$(add 2 3)" == 5 ]]; }\n' >tests/test_add.sh; commit setup
vtr 'bash run.sh tests'
check "只有 setup 出错 → RED_GREEN_AMBIGUOUS" '^VERDICT: RED_GREEN_AMBIGUOUS .*setup'
check_not "setup 出错不进 REDGREEN" 'REDGREEN:'

# 7d. cd 进子目录、运行器打印绝对路径：去掉 worktree 前缀后按相对 cd 目录归因
mkrepo "$tmp/sub" abs sub; fix_add; add_test; commit sub
vtr 'cd sub && bash run.sh tests'
check "cd 子目录 + 绝对路径输出 → PASS" '^VERDICT: PASS$'
check "绝对路径归一成相对 cd 目录" '^  REDGREEN: tests/test_add.sh::t_add$'

# 7e. 复核：TASK_FLAKY_PROBE=1 时叠加的基线再跑一遍，两遍都红才算
cd "$tmp/fix" || exit 1; start=$(git rev-parse HEAD~1)
TASK_FLAKY_PROBE=1 bash "$vt" --red-green "$start" 'bash run.sh tests' >"$tmp/log" 2>&1
check "复核一遍仍然红 → PASS" '^VERDICT: PASS$'
check "复核后仍列出 REDGREEN" '^  REDGREEN: tests/test_add.sh::t_add$'
check_wt "$tmp/fix"

# 8. cd 越出工作区：交付运行通过也没法在开工版本上核对 → UNVERIFIABLE
mkrepo "$tmp/outside" pytest; fix_add; add_test; commit outside
mkdir -p "$tmp/elsewhere/tests" "$tmp/elsewhere/src"; cp run.sh "$tmp/elsewhere/"; cp src/calc.sh "$tmp/elsewhere/src/"; cp tests/test_old.sh "$tmp/elsewhere/tests/"
vtr "cd $tmp/elsewhere && bash run.sh tests"
check "cd 越出工作区 → UNVERIFIABLE" '^VERDICT: UNVERIFIABLE 先红后绿'

# 9. 调度员靠 accept_checks.sh 的 REDGREEN 行决定加不加 --red-green：「验收方式：自动」「验收方式：红转绿」都冻结，删掉标记也关不掉
ac="$(dirname "$vt")/accept_checks.sh"
mkrepo "$tmp/accept" pytest; mkdir -p .claude/auto
printf '## P2\n\n| ID | 任务 | 模块 | 状态 | 依赖 | 备注 |\n|----|------|------|------|------|------|\n| T-001 | 修 add | calc | 进行中 | — | 验收：bash run.sh tests 全过；验收方式：自动；验收方式：红转绿 |\n| T-002 | 改 mul | calc | 待开始 | — | 验收：bash run.sh tests 全过 |\n' >.claude/backlog.md
commit backlog; start=$(git rev-parse HEAD)
h1=$(bash "$ac" --def T-001)
grep -q '^验收方式=验收方式：自动、验收方式：红转绿$' .claude/auto/def && echo "ok   两条验收方式都冻结" || { echo "FAIL 冻结的定义里没有两条验收方式：$(cat .claude/auto/def)"; fails=$((fails + 1)); }
fix_add; add_test; commit "fix: T-001 add"; sha=$(git rev-parse HEAD)
printf 'task=T-001\nstart_sha=%s\ndirty=\ndef_hash=%s\n' "$start" "$h1" >.claude/auto/current
bash "$ac" .claude/auto/current "$sha" >"$tmp/log" 2>&1
check "冻结的定义有红转绿 → REDGREEN yes" '^REDGREEN yes$'
sed -i.bak 's/；验收方式：红转绿//' .claude/backlog.md && rm -f .claude/backlog.md.bak
bash "$ac" .claude/auto/current "$sha" >"$tmp/log" 2>&1
check "任务行删掉标记 → DEF DRIFT" '^DEF DRIFT$'
check "任务行删掉标记仍按冻结的定义 → REDGREEN yes" '^REDGREEN yes$'
h2=$(bash "$ac" --def T-002)
printf 'task=T-002\nstart_sha=%s\ndirty=\ndef_hash=%s\n' "$start" "$h2" >.claude/auto/current
bash "$ac" .claude/auto/current "$sha" >"$tmp/log" 2>&1
check "没标红转绿 → REDGREEN no" '^REDGREEN no$'

[[ $fails -eq 0 ]] && echo "all passed" || { echo "$fails failed"; cat "$tmp/log"; exit 1; }
