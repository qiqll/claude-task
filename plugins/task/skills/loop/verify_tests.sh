#!/usr/bin/env bash
# 调度员亲自验收 worker 的测试结果（不信 worker 自报的 TEST_RESULT / 既有失败名单）。
#   用法：verify_tests.sh <start_sha> '<test_cmd>' [timeout_sec=900] [evidence_file]
#   在项目根运行。输出最后一行是结论：
#     VERDICT: PASS                       退出码 0
#     VERDICT: PASS_PREEXISTING <n>       有失败但全部在 START 基线里就失败（列出用例）
#     VERDICT: FAIL_NEW <n>               出现基线之外的新失败（列出用例）
#     VERDICT: FAIL_TIMEOUT               超时（外网挂起等），按失败处理
#     VERDICT: REJECT_CMD <原因>          命令不合规（缩小范围 / 吞退出码 / 未覆盖改动的测试文件）
#     VERDICT: FAIL_UNPARSED              失败但解析不出用例名，无法与基线比对，按失败处理
#     VERDICT: FLAKY <n>                  新失败重跑后全是抖动（交付侧时红时绿，或基线侧也红过），退出码 0；
#                                         不算任务失败，但交付运行是红的，必须人工确认（列出 FLAKY: 用例）
#     VERDICT: UNVERIFIABLE <原因>        有失败，但 cd 越出工作区，或入口脚本是本任务新加的却叠不进基线（见下），
#                                         没法在开工版本上跑基线比对；不算任务失败，转待决策
#   入口脚本（解释器后第一支脚本，如 bash tests/run.sh tests/x.sh 的 tests/run.sh）开工提交上没有、后面还跟着开工提交上就有的路径参数时，
#   它是本任务新加的测试入口：基线 worktree 叠上 HEAD 里提交的版本，用同一入口跑（输出 BASE_ENTRY: 路径），不再剔掉它让基线命令退化。
#   叠加后基线失败只认归属到那些已有路径参数的用例（「路径::用例」「路径 > 用例」或路径本身）：入口自己报的、裸用例名、签名都按新失败算，
#   新入口（或带参数的新测试）在开工提交上也红，不会被当成既有失败。
#   入口没提交 / HEAD 里不是普通文件 / 目录经符号链接指出 worktree → UNVERIFIABLE（带 --red-green 时交付通过也一样）。
#   入口后面没有开工提交上已有的路径（入口本身就是新测试或被测脚本）、或是被忽略的环境文件（.venv/bin/python）不叠加。
#   先红后绿：verify_tests.sh --red-green <start_sha> '<test_cmd>' …（任务冻结的定义里有「验收方式：红转绿」时调度员这样调）。
#   上面判出 PASS / PASS_PREEXISTING / FLAKY 之后，再把交付后新增 / 改过的测试文件（含 conftest.py）、测试配置
#   （pytest.ini、package.json、vitest.config.* 等）和 TEST_CMD 的入口脚本（解释器后第一支脚本，参数位不算：可能就是本次修的源码）
#   叠到开工提交的另一份临时 worktree 上重跑。入口后面跟着 HEAD 里的测试文件或含测试的目录时（bash tests/run.sh tests/x_test.sh）它是运行器：
#   照样叠加，但不算改过的测试文件（否则改了「两个测试文件」，裸用例名归不了属）。入口文件名本身像测试（*_test.* / *.test.* / test_*）、
#   前面有 --test（node --test a.test.js b.test.js），或后面只跟数据 / fixtures / 被测文件、什么都不跟的，入口本身算测试。
#   叠完（不写字节码、先清 __pycache__ / .pytest_cache），要求新测试在那里是红的：
#     基线失败里至少一个用例归属到改过的测试文件、且不在未叠加的开工基线失败里 → 原结论不变，列出 REDGREEN: 用例
#     VERDICT: FAIL_NOT_RED <原因>        没改测试文件 / 叠上去仍全绿 / 失败都是开工提交上本来就有的 / 失败归属不到改过的测试
#     VERDICT: RED_GREEN_AMBIGUOUS <原因> 基线红了，但机器没法把失败归到改过的测试（只有裸用例名而改了多个测试文件、
#                                         只有文件级失败、路径只在文件名上一致、解析不出用例名）；转待决策，同一任务只给一次
#     pytest 的 ERROR 项（setup / fixture 出错）不算先红；TASK_FLAKY_PROBE>0 且预算够时叠加那遍再跑一次，两遍都红才算。
#     收集阶段就失败（测试没跑起来；用例里 import 失败不算）或命令本身跑不起来 → FAIL_UNPARSED；超时 → FAIL_TIMEOUT；
#     cd 越出工作区 → UNVERIFIABLE（交付运行通过也一样：没法在开工版本上核对）。
#   归属：pytest 的「文件::用例」、vitest 的「文件 > 用例」按文件判；没有文件的裸用例名（go test、node --test）只在本次只改了一个测试文件时算。
#   有新失败时，交付命令与基线命令各重跑 TASK_FLAKY_PROBE 次（默认 2，0 = 不重跑，最多 5）。判抖动只认确凿的证据：
#   交付侧某次重跑整体通过（退出码 0）→ 全部新失败都算抖动；重跑红了但某个新失败用例没出现，只在能确定它跑过时才算转绿
#   （用例名模式、命令不带 -x / --exitfirst / --maxfail / --bail、输出没有 stopping after / Interrupted 等提前停的标记）；
#   基线侧某次重跑同一用例（签名模式：同一签名）也红 → 该用例算抖动。稳定的仍是 FAIL_NEW，抖动的列为 FLAKY:。
#   重跑有总预算 TASK_VERIFY_BUDGET 秒（默认 540，留在 Bash 工具 10 分钟上限内）：下一轮估计会超就不再重跑，没证据的按稳定算。
#   重跑超时 → FAIL_TIMEOUT，重跑红了却解析不出用例 → FAIL_UNPARSED；首次基线已超时就不重跑。
#   [evidence_file]：把交付运行输出最后 15 行、TIME 行与 VERDICT 行写进该文件（验收证据，见 /task:loop C4）。
#   跑过测试的结论前一行是 TIME: total=<s>s run=<s>s base=<s>s rerun=<s>s（本脚本总耗时、交付运行、基线、重跑），供统计测试占任务的时间。
#   绿基线缓存：交付运行 PASS、且跑之前工作区干净（backlog / dev-plan / dev-progress 除外）时，把「代码指纹 + 命令」记进
#   .claude/auto/green（该目录存在才记；指纹 = HEAD 的完整文件树去掉这三个文件，调度员的 docs 提交不改变它）。
#   用法：verify_tests.sh --green → 输出此刻代码上已验证全绿的命令，每行一条；工作区不干净或没有就不输出。
#     只认本次 /task:loop 启动（.claude/auto/session 的 run_started）之后、且 12 小时内记的；含 # 的命令不输出。
#     /task:loop 派发时把它交给 worker，worker 据此跳过开工基线（/task:auto Step 1.4）。调度员验收不读它：
#     worker 也能写这个文件，所以它只用来跳过参考性的开工基线。
# 兼容 macOS（无 timeout 命令，用 perl alarm）。
set -uo pipefail

GREEN_TTL=43200
green_fp() {  # 代码指纹：HEAD 的文件树（路径 + blob），去掉调度员 docs 提交会改的三个文件
  git ls-tree -r HEAD | grep -vE $'\t\\.claude/(backlog|dev-plan|dev-progress)\\.md$' | git hash-object --stdin
}
green_clean() {  # 工作区（含未跟踪、不含已忽略）除这三个文件外没有改动，HEAD 就是实际跑测试的代码；口径写死，不受用户的 status / 子模块配置影响
  [[ -z "$(git --no-optional-locks status --porcelain --untracked-files=all --ignore-submodules=none -- . ':(exclude).claude/backlog.md' ':(exclude).claude/dev-plan.md' ':(exclude).claude/dev-progress.md')" ]]
}
if [[ "${1:-}" == "--green" ]]; then
  cd "$(git rev-parse --show-toplevel)" || exit 2
  [[ -f .claude/auto/green ]] && green_clean || exit 0
  fp="$(green_fp)"; now=$(date +%s)
  rs="$(sed -n 's/^run_started=\([0-9][0-9]*\)$/\1/p' .claude/auto/session 2>/dev/null | head -n 1)"
  awk -F '\t' -v fp="$fp" -v now="$now" -v ttl="$GREEN_TTL" -v rs="${rs:-0}" \
    '$2 == fp && now - $1 <= ttl && $1 + 0 >= rs + 0 && $3 !~ /#/ { print $3 }' .claude/auto/green | sort -u
  exit 0
fi

redgreen=0; [[ "${1:-}" == "--red-green" ]] && { redgreen=1; shift; }
start="${1:-}"; cmd="${2:-}"; tmo="${3:-900}"; evid="${4:-}"
[[ -n "$evid" && "$evid" != /* ]] && evid="$PWD/$evid"   # 相对调用目录，别等 cd 到 git 顶层后才解析
[[ -n "$start" && -n "$cmd" ]] || { echo "用法: $0 [--red-green] <start_sha> '<test_cmd>' [timeout]" >&2; exit 2; }
root="$(git rev-parse --show-toplevel)" || exit 2
cd "$root"

# ---- 1. 命令合规：只允许「[cd <dir> && ]<单条测试命令>」
cddir="."; body="$cmd"
if [[ "$cmd" =~ ^cd[[:space:]]+([^[:space:];|&]+)[[:space:]]*\&\&[[:space:]]*(.*)$ ]]; then
  cddir="${BASH_REMATCH[1]}"; body="${BASH_REMATCH[2]}"
fi
case "$body" in
  *';'*|*'|'*|*'&'*|*'`'*|*'$('*|*'>'*|*'<'*) echo "VERDICT: REJECT_CMD 只允许单条测试命令（可带 cd X && 前缀），不得含 ; | & \` \$( 重定向"; exit 1 ;;
esac
body_chk="${body//-p no:cacheprovider/}"  # 只关缓存，不缩范围，放行
for bad in ' -k' '--deselect' '--ignore' '--lf' '--last-failed' '--co' '--collect-only' '-p no:' '--exitfirst=0' '--testNamePattern' ' -t ' '--passWithNoTests' 'exit ' ' true' 'echo '; do
  [[ " $body_chk " == *"$bad"* ]] && { echo "VERDICT: REJECT_CMD 含禁止参数「${bad# }」（不得缩小范围或伪造成功）"; exit 1; }
done
[[ -d "$cddir" ]] || { echo "VERDICT: REJECT_CMD cd 目录不存在: $cddir"; exit 1; }
# cd 到工作区内的绝对路径 → 换成相对路径（基线 worktree 里才找得到同一目录）；越出工作区的记下，失败时无从比对
outside=0
cdabs="$(cd "$cddir" && pwd -P)"; rootabs="$(pwd -P)"
if [[ "$cdabs" == "$rootabs" ]]; then cddir="."
elif [[ "$cdabs" == "$rootabs/"* ]]; then cddir="${cdabs#"$rootabs/"}"
else outside=1; fi

# 改动/新增的测试文件必须落在命令的路径参数之内（无路径参数 = 跑 cd 目录全部，视为覆盖）
test_re='(^|/)(tests?|__tests__|spec)/|(^|/)test_[^/]*$|_test\.[a-z]+$|\.(test|spec)\.[a-z]+$'
paths=""
for tok in $body; do
  [[ "$tok" == -* ]] && continue
  tok="${tok%%::*}"
  [[ -e "$cddir/$tok" ]] && paths="$paths $(cd "$cddir" && python3 -c 'import os,sys;print(os.path.relpath(os.path.abspath(sys.argv[1]),sys.argv[2]))' "$tok" "$root")"
done
[[ -z "$paths" ]] && paths="$(python3 -c 'import os,sys;print(os.path.relpath(os.path.abspath(sys.argv[1]),sys.argv[2]))' "$cddir" "$root")"
uncovered=""
while IFS= read -r f; do
  [[ -z "$f" ]] && continue
  printf '%s\n' "$f" | grep -qE "$test_re" || continue
  ok=0
  for p in $paths; do
    [[ "$p" == "." || "$f" == "$p" || "$f" == "$p/"* ]] && { ok=1; break; }
  done
  # 前端/其他栈的测试不归这条 pytest 命令管时不强求（只校验与命令同一 cd 目录下的）
  [[ $ok -eq 0 && "$cddir" != "." && "$f" != "${cddir#./}/"* ]] && ok=1
  [[ $ok -eq 0 ]] && uncovered="$uncovered $f"
done < <(git diff --name-only --diff-filter=AMR "$start" HEAD)
[[ -n "$uncovered" ]] && { echo "VERDICT: REJECT_CMD 改动的测试文件不在命令范围内:$uncovered"; exit 1; }

# ---- 2. 运行
run() {  # $1=工作目录 $2=输出文件 [$3=命令体，默认 $body]；RERUN=1 时不写字节码缓存（重跑不往工作区落文件）
  ( [[ -n "${RERUN:-}" ]] && export PYTHONDONTWRITEBYTECODE=1
    d="$1/$cddir"; [[ "$cddir" == /* ]] && d="$cddir"   # 越出工作区的绝对路径只能原样进（只在交付侧跑）
    cd "$d" && perl -e 'alarm shift; exec @ARGV' "$tmo" bash -c "${3:-$body}" ) >"$2" 2>&1
}
base_body() {  # 基线版本里不存在的路径参数（本任务新增的测试文件）要剔除，否则整条命令在基线上报「文件不存在」而解析不出失败名单
  local out="" tok p
  for tok in $body; do
    p="${tok%%::*}"
    if [[ "$tok" != -* && "$tok" == */* && -e "$root/$cddir/$p" && ! -e "$1/$cddir/$p" ]]; then continue; fi
    out="$out $tok"
  done
  printf '%s' "${out# }"
}
failed_ids() {  # pytest（含 xdist -n）/ vitest / jest / go test / node --test 的失败用例名
  {
    # pytest / vitest / jest
    grep -oE '^(FAILED|ERROR) [^ ]+|^ *(FAIL|×|✗) .+' "$1" | sed -E 's/^(FAILED|ERROR) //; s/^ *(FAIL|×|✗) //; s/ - .*$//'
    # pytest-xdist -v 的进度行（[gw0] [ 42%] FAILED tests/x.py::t）：关掉 short test summary（-rN）时靠它取用例名
    grep -oE '^\[gw[0-9]+\] \[ *[0-9]+%\] (FAILED|ERROR) [^ ]+' "$1" | sed -E 's/^.*(FAILED|ERROR) //'
    # go test：子测试与顶层用例（--- FAIL: TestX/sub (0.01s)）
    grep -oE '^[[:space:]]*--- FAIL: [^ ]+' "$1" | sed -E 's/^[[:space:]]*--- FAIL: /go:/'
    # go test：包级失败但没有任何 --- FAIL（编译错误 / panic / 超时 / TestMain 失败）→ 以包名为失败单位
    awk '/^[[:space:]]*--- FAIL: /{f=1} /^FAIL[[:space:]]+[^ ]+[[:space:]]/{ if(!f) print "gopkg:" $2; f=0 } /^(ok|---)[[:space:]]/ && !/--- FAIL/{}' "$1"
    # node --test：✖ 用例名 (耗时)
    grep -E '^[[:space:]]*✖ ' "$1" | grep -vE '✖ failing tests:' | sed -E 's/^[[:space:]]*✖ //; s/ \([0-9.]+ms\)$//'
  } | grep -v '^$' | sort -u
}
# 解析不出用例名（如 node 检查脚本）：以「最后一条 Error/AssertionError 行」作为失败签名，与基线比对
sig_of() { printf 'SIG: %s' "$(grep -E '(Error|assert)' "$1" | grep -vE '^[[:space:]]+at ' | tail -1 | sed -E 's#(/[^ :]*/)?(frontend|backend|src|tests?)/#\2/#g')"; }
tail15=""
t_begin=$SECONDS; t_del=0; t_base=0; t_re=0; re_from=""
verdict() {  # $1=退出码 $2=VERDICT 行正文；有证据文件就把交付输出尾部、耗时与结论写进去
  local re=$t_re tl
  [[ -n "$re_from" ]] && re=$((SECONDS - re_from))   # 重跑中途就下结论（超时 / 解析不出）
  tl="TIME: total=$((SECONDS - t_begin))s run=${t_del}s base=${t_base}s rerun=${re}s"
  echo "$tl"; echo "VERDICT: $2"
  [[ -n "$evid" ]] && { mkdir -p "$(dirname "$evid")" && printf '%s\n%s\nVERDICT: %s\n' "$tail15" "$tl" "$2" >"$evid"; }
  exit "$1"
}
tmpd=$(mktemp -d); wt=""; wts=()
cleanup() { local w; for w in ${wts[@]+"${wts[@]}"}; do git worktree remove --force "$w" >/dev/null 2>&1; done; rm -rf "$tmpd"; }
mkbase() {  # $1=目录：在 START 建临时 worktree（软链未跟踪的环境目录），记进 wts 供退出时删除
  git worktree add -q --detach "$1" "$start" || return 1
  wts+=("$1")
  local d
  for d in venv .venv backend/venv backend/.venv node_modules frontend/node_modules; do
    [[ -e "$root/$d" && ! -e "$1/$d" ]] && ln -s "$root/$d" "$1/$d"
  done
  return 0
}
entry_scope=""; entry_self=""   # 叠了新入口时：开工就有的路径参数（相对 cd 目录，每行一个）与入口自己
mkplain() {  # $1=目录：开工基线 worktree；TEST_CMD 的入口脚本是本任务新加的测试入口时叠上交付版本（见文件头），叠不上 → UNVERIFIABLE
  mkbase "$1" || verdict 1 "FAIL_UNPARSED 无法建基线 worktree"
  local e raw tok mode scope=""
  raw="$(rg_entry)"; [[ -n "$raw" ]] || return 0
  e="$(repo_rel "$raw")"
  [[ "$e" == ../* || "$e" == /* ]] && return 0             # 越出仓库：不归本任务
  [[ -f "$root/$e" ]] || return 0                         # pytest / npx 之类的命令名，不是脚本
  git cat-file -e "$start:$e" 2>/dev/null && return 0     # 开工提交上就有：照原样跑
  [[ -e "$1/$cddir/$raw" ]] && return 0                   # 基线里已有（mkbase 软链的 venv / node_modules）
  git check-ignore -q -- "$e" && return 0                 # 被忽略的环境文件，不是本任务的代码
  for tok in $(base_body "$1"); do
    [[ "$tok" == -* || "$tok" == "$raw" ]] && continue
    tok="${tok%%::*}"; tok="${tok#./}"; tok="${tok%/}"
    [[ -e "$1/$cddir/$tok" ]] && scope="$scope${tok:-.}"$'\n'
  done
  [[ -n "$scope" ]] || return 0
  git cat-file -e "HEAD:$e" 2>/dev/null || verdict 1 "UNVERIFIABLE 入口脚本 $e 是本任务新加的但没提交，无法叠进开工基线用同一入口比对"
  mode="$(git ls-tree HEAD -- "$e" | cut -c1-6)"
  [[ "$mode" == 100644 || "$mode" == 100755 ]] || verdict 1 "UNVERIFIABLE 入口脚本 $e 在 HEAD 里不是普通文件（mode $mode），无法叠进开工基线"
  rg_inside "$e" "$1" || verdict 1 "UNVERIFIABLE 入口脚本 $e 的目录经符号链接指到基线 worktree 之外，无法叠进开工基线"
  mkdir -p "$1/$(dirname "$e")" && git show "HEAD:$e" >"$1/$e" || verdict 1 "UNVERIFIABLE 入口脚本 $e 叠进开工基线失败"
  [[ "$mode" == 100755 ]] && chmod +x "$1/$e"
  entry_scope="$scope"; entry_self="${raw#./}"
  printf '  BASE_ENTRY: %s（开工提交上没有，基线叠加交付版本、用同一入口跑）\n' "$e"
  tail15="$tail15"$'\n'"  BASE_ENTRY: $e"
}
in_scope() {  # stdin=基线失败：叠了新入口时只留归属到开工就有的路径参数的用例；入口自己的、签名、裸用例名归属不了，按新失败算（新入口也可能是错的）
  [[ -z "$entry_scope" ]] && { cat; return; }
  local id f p
  while IFS= read -r id; do
    [[ -z "$id" ]] && continue
    f="${id%%::*}"; f="${f%% > *}"; f="${f#./}"
    [[ "$f" == "$entry_self" || "$f" == "$entry_self/"* ]] && continue
    while IFS= read -r p; do
      [[ -z "$p" ]] && continue
      if [[ "$f" == "$p" || "$f" == "$p/"* ]] || [[ "$p" == "." && "$f" != "$id" ]]; then printf '%s\n' "$id"; break; fi
    done <<<"$entry_scope"
  done
}
stops_early() {  # 命令带提前停的参数（-x / --exitfirst / --maxfail / --bail）：没出现在失败里的用例可能只是没跑到
  local tok
  for tok in $body; do case "$tok" in -x|--exitfirst|--maxfail*|--bail*|-[a-zA-Z]*x*) [[ "$tok" == --* || "$tok" == -x || "$tok" =~ ^-[a-wyzA-Z]*x ]] && return 0 ;; esac; done
  return 1
}

# ---- 先红后绿（--red-green）：交付后的测试叠到开工提交上必须是红的
rg_test_re="$test_re|(^|/)conftest\.py$"
rg_data_re='\.(json|ya?ml|toml|ini|cfg|txt|csv|tsv|md|xml|html?|snap|lock|dat|bin|png|jpe?g|gif)$'   # tests/ 下的数据 / 快照：照样叠加，但不算「测试文件」
rg_cfg_re='(^|/)(pytest\.ini|pyproject\.toml|setup\.cfg|tox\.ini|\.coveragerc|Makefile|package\.json|(vitest|vite|jest|playwright|karma)\.config\.[a-z]+)$'
# 收集阶段的错误（测试根本没跑起来）：只认运行器自己的收集标记。用例里 import 失败打出的「E   ImportError」不算，那是用例红了
rg_collect_re='ImportError while importing test module|[0-9]+ errors? during collection|ERROR collecting |^collected 0 items|^no tests ran|^No tests? (files )?found|Failed to load url|^[[:space:]]*Error \[ERR_MODULE_NOT_FOUND\]'
rg_shell_re='^[[:space:]]*(bash|sh|zsh|/bin/[a-z]+):.*(is a directory|command not found|No such file or directory|Permission denied)'
repo_rel() {  # $1=相对 cd 目录的路径 → 相对项目根的规范路径
  python3 -c 'import os,sys;print(os.path.normpath(os.path.join(sys.argv[1],sys.argv[2])))' "$cddir" "$1"
}
rg_entry_at() {  # TEST_CMD 入口脚本在命令体 token 里的下标（见 rg_entry）；没有入口不输出
  local toks i=0
  read -ra toks <<<"$body"
  if [[ "${toks[0]:-}" =~ ^([^[:space:]/]*/)?(bash|sh|zsh|dash|node|nodejs|python3?|ruby|perl|deno|bun)$ ]]; then
    i=1; while [[ "${toks[i]:-}" == -* ]]; do i=$((i + 1)); done
  fi
  [[ -n "${toks[i]:-}" && "${toks[i]}" != -* ]] && printf '%s' "$i"
}
rg_entry() {  # TEST_CMD 的入口脚本：解释器后第一个非选项参数（bash run.sh … 的 run.sh），否则是第一个 token；参数位一律不认
  local toks i
  i="$(rg_entry_at)"; [[ -n "$i" ]] || return 0
  read -ra toks <<<"$body"
  printf '%s' "${toks[i]%%::*}"
}
rg_name_re='(^|/)test_[^/]*$|_test\.[a-z]+$|\.(test|spec)\.[a-z]+$'   # 按文件名就认得出的测试（不看所在目录）
rg_fixture_re='(^|/)(fixtures?|testdata|data|snapshots?|__snapshots__)/'
rg_runner() {  # 入口是测试运行器（如 bash tests/run.sh tests/x_test.sh）：入口文件名不像测试、前面没有 --test，后面的参数里有
  # HEAD 里的测试文件（数据 / 快照 / fixtures 目录下的不算）或含测试文件的目录。只跟数据 / 被测文件或什么都不跟的，入口本身就是测试
  local toks i tok rel self
  i="$(rg_entry_at)"; [[ -n "$i" ]] || return 1
  read -ra toks <<<"$body"
  [[ " ${toks[*]:1:i-1} " == *' --test '* ]] && return 1   # node / deno --test a.test.js b.test.js：入口就是测试文件
  self="$(repo_rel "${toks[i]%%::*}")"
  printf '%s\n' "$self" | grep -qE "$rg_name_re" && return 1
  for tok in "${toks[@]:i+1}"; do
    [[ "$tok" == -* ]] && continue
    rel="$(repo_rel "${tok%%::*}")"
    [[ "$rel" == "$self" || "$rel" == ../* || "$rel" == /* ]] && continue
    # 文件取它自己，目录取 HEAD 里它下面的文件（. 也算）；入口自己不算
    git ls-tree -r --name-only HEAD -- "$rel" | grep -vxF -- "$self" | grep -E "$rg_test_re" |
      grep -viE "$rg_data_re" | grep -qvE "$rg_fixture_re" && return 0
  done
  return 1
}
rg_norm() {  # stdin 的用例名去掉绝对路径前缀，变成相对 cd 目录的（与运行器输出相对路径时同口径），两次基线（不同 worktree）才比得上
  # 先比真实路径（/private/var/…）再比原路径（/var/…）：反过来会在真实路径中间命中，切出半截
  local cdp=""; [[ "$cddir" != "." ]] && cdp="$cddir/"
  P1="$(pwd -P)/$cdp" P2="$root/$cdp" P3="$(cd "$tmpd" && pwd -P)/" P4="$tmpd/" CDP="$cdp" awk '
    { for (k = 1; k <= 4; k++) { p = ENVIRON["P" k]; i = index($0, p)
        if (i) { r = substr($0, i + length(p))
          if (k >= 3) { sub(/^[^\/]+\//, "", r); c = ENVIRON["CDP"]; if (c != "" && index(r, c) == 1) r = substr(r, length(c) + 1) }
          $0 = substr($0, 1, i - 1) r } }
      sub(/^[ \t]+/, ""); sub(/^\.\//, ""); if ($0 != "") print }' | sort -u
}
rg_ids() { failed_ids "$1" | rg_norm; }
rg_errs() {  # pytest 的 ERROR 项（setup / fixture 出错）：用例没跑到断言，不能当先红的证据
  grep -oE '^ERROR [^ ]+|^\[gw[0-9]+\] \[ *[0-9]+%\] ERROR [^ ]+' "$1" | sed -E 's/^.*ERROR //' | rg_norm
}
rg_inside() {  # $1=相对项目根的路径 [$2=worktree，默认叠加那份]：它的上级目录（解析符号链接后）落在该 worktree 里，且不经过 mkbase 软链的环境目录
  python3 -c '
import os, sys
w = os.path.realpath(sys.argv[1]); d = os.path.realpath(os.path.join(w, os.path.dirname(sys.argv[2])))
sys.exit(0 if d == w or d.startswith(w + os.sep) else 1)' "${2:-$rgw}" "$1"
}
rg_tail() {  # $1=叠加后基线的输出：证据与屏幕上在交付输出尾部之后再附它的尾部，人要看的是它
  local t="先红后绿基线（开工提交 + 交付后的测试）输出末 15 行："$'\n'"$(tail -n 15 "$1")"
  printf '%s\n' "$t"; tail15="$tail15"$'\n'"$t"
}
rg_fail() { [[ -n "${2:-}" && -f "$2" ]] && rg_tail "$2"; verdict 1 "$1"; }
rg_attr() {  # $1=新失败（每行一个，已去掉开工基线本来就有的）$2=ERROR 项 → 设置 attributed / bare / fileonly / alias / setup
  local id file name rel t top
  attributed=""; bare=""; fileonly=""; alias=""; setup=""
  while IFS= read -r id; do
    [[ -z "$id" ]] && continue
    printf '%s\n' "$2" | grep -qxF -- "$id" && { setup="$setup $id"; continue; }
    file=""; name=""
    case "$id" in
      gopkg:*) fileonly="$fileonly $id"; continue ;;        # go 包级失败：没有用例名
      go:*) name="${id#go:}" ;;
      *::*) file="${id%%::*}"; name="${id#*::}" ;;          # pytest
      *' > '*) file="${id%% > *}"; name="${id#* > }" ;;     # vitest
      *) if [[ -e "$rgw/$cddir/$id" ]] || printf '%s\n' "$id" | grep -qE "$rg_test_re"; then file="$id"; else name="$id"; fi ;;
    esac
    if [[ -n "$file" ]]; then
      rel="$(repo_rel "$file")"
      for t in "${tests[@]}"; do
        if [[ "$rel" == "$t" ]]; then
          [[ -n "$name" ]] && attributed="$attributed$id"$'\n' || fileonly="$fileonly $id"
          continue 2
        fi
        [[ "${rel##*/}" == "${t##*/}" ]] && alias="$alias $id"
      done
      [[ -z "$name" ]] && fileonly="$fileonly $id"
    elif (( ${#tests[@]} == 1 )); then
      # 裸用例名（go test / node --test）：只改了一个测试文件，且用例名出现在它这次新增的行里，才归给它
      top="${name%%/*}"
      if git diff "$start" HEAD -- "${tests[0]}" | grep '^+' | grep -qF -- "$top"; then attributed="$attributed$id"$'\n'
      else bare="$bare $id"; fi
    else bare="$bare $id"; fi
  done <<<"$1"
}
red_green() {  # 判出 PASS / PASS_PREEXISTING / FLAKY 之后调用；不过关就直接下结论退出，过了打印 REDGREEN: 用例
  (( redgreen )) || return 0
  (( outside )) && verdict 1 "UNVERIFIABLE 先红后绿：cd 越出工作区（${cddir}），无法在开工版本上重跑测试"
  local f entry tests=() overlay=() t0 rgw="$tmpd/rg" rout="$tmpd/rgout" rr plain ids fresh why="" again
  local attributed bare fileonly alias setup
  entry="$(rg_entry)"; [[ -n "$entry" ]] && entry="$(repo_rel "$entry")"
  local runner=0; [[ -n "$entry" ]] && rg_runner && runner=1
  while IFS= read -r -d '' f; do
    if (( runner )) && [[ "$f" == "$entry" ]]; then overlay+=("$f")   # 运行器入口（tests/run.sh）：照样叠加，但不算改过的测试文件，免得裸用例名归不了属
    elif printf '%s\n' "$f" | grep -qE "$rg_test_re"; then
      overlay+=("$f"); printf '%s\n' "$f" | grep -qiE "$rg_data_re" || tests+=("$f")
    elif printf '%s\n' "$f" | grep -qE "$rg_cfg_re" || [[ "$f" == "$entry" ]]; then overlay+=("$f"); fi
  done < <(git -c core.quotePath=false diff --name-only -z --diff-filter=AMR "$start" HEAD)
  (( ${#tests[@]} )) || verdict 1 "FAIL_NOT_RED 交付没有新增或改动测试文件，证明不了测试覆盖了本次改动"
  # 未叠加的开工基线：失败了的才算「本来就红」；收集阶段就失败的红不算（测试根本没跑起来）
  if [[ -z "$wt" ]]; then
    mkplain "$tmpd/base"
    wt="$tmpd/base"; bbody="$(base_body "$wt")"; bout="$tmpd/bout"
    t0=$SECONDS; RERUN=1 run "$wt" "$bout" "$bbody"; brc=$?; t_base=$((t_base + SECONDS - t0))
    [[ $brc -eq 142 ]] && verdict 1 "FAIL_TIMEOUT（先红后绿：开工基线 ${tmo}s）"
  fi
  plain=""
  [[ $brc -ne 0 ]] && ! grep -qE "$rg_collect_re" "$bout" && plain="$(rg_ids "$bout" | in_scope)"
  # 叠加：另一份 worktree，与上面那遍隔离（别让它留下的状态文件把新测试垫红）；内容取 HEAD 里提交的，不取工作区
  mkbase "$rgw" || verdict 1 "FAIL_UNPARSED 无法建先红后绿基线 worktree"
  for f in "${overlay[@]}"; do
    rg_inside "$f" || verdict 1 "FAIL_UNPARSED 先红后绿：$f 的目录经符号链接指到基线 worktree 之外，不叠加"
    mkdir -p "$rgw/$(dirname "$f")" && git show "HEAD:$f" >"$rgw/$f" || verdict 1 "FAIL_UNPARSED 先红后绿：叠加 $f 失败"
    rm -rf "$rgw/$(dirname "$f")/__pycache__"
  done
  rm -rf "$rgw/.pytest_cache" "$rgw/$cddir/.pytest_cache" "$rgw/$cddir/__pycache__"
  t0=$SECONDS; RERUN=1 run "$rgw" "$rout" "$(base_body "$rgw")"; rr=$?; t_base=$((t_base + SECONDS - t0))
  [[ $rr -eq 142 ]] && rg_fail "FAIL_TIMEOUT（先红后绿基线 ${tmo}s）" "$rout"
  [[ $rr -eq 0 ]] && rg_fail "FAIL_NOT_RED 改动的测试叠到开工提交上仍然全部通过，没有覆盖本次改动：${tests[*]}" "$rout"
  grep -qE "$rg_collect_re" "$rout" &&
    rg_fail "FAIL_UNPARSED 先红后绿：基线在收集阶段就失败，测试没跑起来（新函数 / 模块的 import 放进用例里，让失败落在用例上）" "$rout"
  ids="$(rg_ids "$rout")"
  if [[ -z "$ids" ]]; then
    grep -qiE "$rg_shell_re" "$rout" && rg_fail "FAIL_UNPARSED 先红后绿：基线上命令没跑起来（脚本 / 目录问题） rc=$rr" "$rout"
    rg_fail "RED_GREEN_AMBIGUOUS 基线失败（rc=${rr}），但输出里没有可识别的用例名，无法判断是不是改动的测试变红" "$rout"
  fi
  fresh="$(comm -23 <(printf '%s\n' "$ids") <(printf '%s\n' "$plain") | grep -v '^$')"
  if [[ -z "$fresh" ]]; then
    stops_early && rg_fail "RED_GREEN_AMBIGUOUS 基线的失败都是开工提交上本来就有的，命令带提前停参数，改动的测试可能没跑到" "$rout"
    rg_fail "FAIL_NOT_RED 基线上的失败都是开工提交上本来就有的，没有一条来自改动的测试（${tests[*]}）" "$rout"
  fi
  rg_attr "$fresh" "$(rg_errs "$rout")"
  # 先红要稳：重跑一遍叠加的基线（TASK_FLAKY_PROBE=0 或预算不够就不复核），两遍都红的用例才算
  if [[ -n "$attributed" && $probe -gt 0 ]] && (( SECONDS - t_begin + t_del <= budget )); then
    t0=$SECONDS; RERUN=1 run "$rgw" "$tmpd/rgout2" "$(base_body "$rgw")"; again=$?; t_base=$((t_base + SECONDS - t0))
    [[ $again -eq 142 ]] && rg_fail "FAIL_TIMEOUT（先红后绿基线复核 ${tmo}s）" "$tmpd/rgout2"
    again="$(comm -12 <(printf '%s' "$attributed" | sort -u) <(rg_ids "$tmpd/rgout2"))"
    [[ -z "$again" ]] && rg_fail "RED_GREEN_AMBIGUOUS 先红不稳：改动的测试在开工提交上第一遍红、复核那遍没红（$(printf '%s' "$attributed" | paste -sd ' ' - | cut -c1-120)）" "$tmpd/rgout2"
    attributed="$again"$'\n'
  fi
  if [[ -n "$attributed" ]]; then
    attributed="$(printf '%s' "$attributed" | grep -v '^$' | sed 's/^/  REDGREEN: /')"
    printf '%s\n' "$attributed"; tail15="$tail15"$'\n'"$attributed"   # 证据里也记下是哪些用例先红后绿
    return 0
  fi
  [[ -n "$setup" ]] && why="${why}；只有 setup / fixture 出错（$(printf '%s' "${setup# }" | cut -c1-120)），用例没跑到断言"
  [[ -n "$bare" ]] && why="${why}；只有裸用例名（$(printf '%s' "${bare# }" | cut -c1-120)），本次改了 ${#tests[@]} 个测试文件或用例名不在改动的测试里，无法判断归属"
  [[ -n "$fileonly" ]] && why="${why}；只有文件级失败（$(printf '%s' "${fileonly# }" | cut -c1-120)），没有用例名"
  [[ -n "$alias" ]] && why="${why}；失败路径与改动的测试只在文件名上一致（$(printf '%s' "${alias# }" | cut -c1-120)）"
  [[ -n "$why" ]] && rg_fail "RED_GREEN_AMBIGUOUS 基线红了，但无法把失败归到改动的测试：${why#；}" "$rout"
  rg_fail "FAIL_NOT_RED 基线上的新失败没有一条来自改动的测试（${tests[*]}）：$(printf '%s\n' "$fresh" | head -n 8 | paste -sd ' ' -)" "$rout"
}
# 重跑次数与预算：新失败判抖动（第 4 步）和先红后绿复核共用
probe="${TASK_FLAKY_PROBE:-2}"; [[ "$probe" =~ ^[0-9]+$ ]] && probe=$((10#$probe)) || probe=2
(( probe > 5 )) && probe=5
budget="${TASK_VERIFY_BUDGET:-540}"; [[ "$budget" =~ ^[0-9]+$ ]] && budget=$((10#$budget)) || budget=540
trap cleanup EXIT; trap 'exit 130' INT TERM   # 被 Bash 工具杀掉也不留基线 worktree / 临时文件
gfp=""; [[ -d .claude/auto ]] && green_clean && gfp="$(green_fp)"   # 跑之前取：测试可能往工作区落文件
out="$tmpd/out"; t0=$SECONDS; run "$root" "$out"; rc=$?; t_del=$((SECONDS - t0)); t_run=$t_del
tail15="$(tail -n 15 "$out")"; printf '%s\n' "$tail15"
if [[ $rc -eq 0 ]]; then
  # 跑的过程中 HEAD 没变、已跟踪文件没被改才记（测试自己落下的未跟踪文件不管）；命令含制表符 / 换行就不记（按 \t 分列、一行一条）
  if [[ -n "$gfp" && "$gfp" == "$(green_fp)" && "$cmd" != *$'\t'* && "$cmd" != *$'\n'* ]] && (( ! outside )) &&
     git diff --quiet HEAD -- . ':(exclude).claude/backlog.md' ':(exclude).claude/dev-plan.md' ':(exclude).claude/dev-progress.md'; then
    now=$(date +%s); g=.claude/auto/green; gt="$(mktemp "$g.XXXXXX")" || gt=""
    # 命令经 ENVIRON 传给 awk：-v 会把反斜杠当转义，比不上原文
    { [[ -f "$g" ]] && GCMD="$cmd" awk -F '\t' -v fp="$gfp" -v now="$now" -v ttl="$GREEN_TTL" '$2 == fp && now - $1 <= ttl && $3 != ENVIRON["GCMD"]' "$g"
      printf '%s\t%s\t%s\n' "$now" "$gfp" "$cmd"; } >"$gt" && mv "$gt" "$g"
  fi
  red_green
  verdict 0 "PASS"
fi
[[ $rc -eq 142 ]] && verdict 1 "FAIL_TIMEOUT（${tmo}s）"
now=$(failed_ids "$out"); mode=ids
[[ -z "$now" ]] && { now="$(sig_of "$out")"; mode=sig; }
(( outside )) && verdict 1 "UNVERIFIABLE cd 越出工作区（${cddir}），无法在开工版本上跑基线比对"
[[ "$now" == "SIG: " ]] && verdict 1 "FAIL_UNPARSED rc=$rc"
# xdist 的失败详情按 worker 完成先后输出，「最后一条 Error 行」每次不同，签名比对会误报新失败
[[ $mode == sig ]] && grep -qE '^\[gw[0-9]+\]' "$out" && verdict 1 "FAIL_UNPARSED rc=${rc}（pytest-xdist 输出里没有 short test summary，去掉 -rN / --no-summary 再交）"

# ---- 3. 有失败：在 START 的临时 worktree 跑基线比对（软链未跟踪的环境目录）
mkplain "$tmpd/base"
wt="$tmpd/base"
bbody="$(base_body "$wt")"
fails_of() {  # $1=输出文件 $2=退出码 → 失败集合（与 $now 同口径）；解析不出返回 1
  [[ $2 -eq 0 ]] && return 0
  if [[ $mode == sig ]]; then sig_of "$1"; echo; return 0; fi
  local ids; ids="$(failed_ids "$1")"
  [[ -n "$ids" ]] || return 1
  printf '%s\n' "$ids"
}
bout="$tmpd/bout"; t0=$SECONDS; run "$wt" "$bout" "$bbody"; brc=$?; t_base=$((SECONDS - t0)); t_run=$((t_del + t_base))
base_fail="$(fails_of "$bout" 1 | in_scope)"
new=$(comm -23 <(printf '%s\n' "$now") <(printf '%s\n' "$base_fail") | grep -v '^$' || true)

# ---- 4. 新失败重跑：交付侧重跑整体通过、或基线侧也红过 → 抖动（FLAKY），不算本任务弄坏的
flaky=""
# 能否按单个用例判转绿：签名模式不行（签名常带端口 / 路径等随机内容）；带提前停参数的不行（没出现可能是没跑到）
full_run=1
[[ $mode == sig ]] && full_run=0
stops_early && full_run=0
if [[ -n "$new" && $probe -gt 0 && $brc -ne 142 ]]; then
  seen=""; re_from=$SECONDS
  export RERUN=1
  for ((i = 1; i <= probe; i++)); do
    (( SECONDS + t_run > budget )) && { echo "  （重跑预算 ${budget}s 不够第 $i 轮，余下按稳定失败算）"; break; }
    o="$tmpd/re"; run "$root" "$o"; r=$?
    [[ $r -eq 142 ]] && verdict 1 "FAIL_TIMEOUT（重跑 ${tmo}s）"
    (( r == 0 )) && { seen="$seen$new"$'\n'; break; }   # 整体通过：全部新失败都是抖动
    f="$(fails_of "$o" $r)" || verdict 1 "FAIL_UNPARSED 重跑失败但解析不出用例 rc=$r"
    if (( full_run )) && ! grep -qiE 'stopping after|interrupted|bail' "$o"; then
      seen="$seen$(comm -23 <(printf '%s\n' "$new") <(printf '%s\n' "$f" | sort -u) | grep -v '^$')"$'\n'
    fi
    run "$wt" "$o" "$bbody"; r=$?
    [[ $r -eq 142 ]] && verdict 1 "FAIL_TIMEOUT（基线重跑 ${tmo}s）"
    f="$(fails_of "$o" 1 | in_scope)"   # 基线侧只认同一用例 / 同一签名红过；解析不出就当没红过
    seen="$seen$(comm -12 <(printf '%s\n' "$new") <(printf '%s\n' "$f" | sort -u) | grep -v '^$')"$'\n'
  done
  unset RERUN
  t_re=$((SECONDS - re_from)); re_from=""
  flaky="$(printf '%s' "$seen" | grep -v '^$' | sort -u)"
  new="$(comm -23 <(printf '%s\n' "$new") <(printf '%s\n' "$flaky") | grep -v '^$' || true)"
fi

[[ -n "$flaky" ]] && printf '%s\n' "$flaky" | sed 's/^/  FLAKY: /'
if [[ -n "$new" ]]; then
  echo "$new" | sed 's/^/  NEW: /'
  verdict 1 "FAIL_NEW $(printf '%s\n' "$new" | wc -l | tr -d ' ')"
fi
[[ $brc -eq 142 ]] && verdict 1 "FAIL_TIMEOUT（基线超时，无法比对）"
comm -23 <(printf '%s\n' "$now") <(printf '%s\n' "$flaky") | grep -v '^$' | sed 's/^/  PREEXISTING: /'
red_green
[[ -n "$flaky" ]] && verdict 0 "FLAKY $(printf '%s\n' "$flaky" | wc -l | tr -d ' ')"
verdict 0 "PASS_PREEXISTING $(printf '%s\n' "$now" | wc -l | tr -d ' ')"
