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
#     VERDICT: UNVERIFIABLE <原因>        有失败，但 cd 越出工作区，没法在开工版本上跑基线比对；不算任务失败，转待决策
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

start="${1:-}"; cmd="${2:-}"; tmo="${3:-900}"; evid="${4:-}"
[[ -n "$evid" && "$evid" != /* ]] && evid="$PWD/$evid"   # 相对调用目录，别等 cd 到 git 顶层后才解析
[[ -n "$start" && -n "$cmd" ]] || { echo "用法: $0 <start_sha> '<test_cmd>' [timeout]" >&2; exit 2; }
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
tmpd=$(mktemp -d); wt=""
cleanup() { [[ -n "$wt" ]] && git worktree remove --force "$wt" >/dev/null 2>&1; rm -rf "$tmpd"; }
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
git worktree add -q --detach "$tmpd/base" "$start" || verdict 1 "FAIL_UNPARSED 无法建基线 worktree"
wt="$tmpd/base"
for d in venv .venv backend/venv backend/.venv node_modules frontend/node_modules; do
  [[ -e "$root/$d" && ! -e "$wt/$d" ]] && ln -s "$root/$d" "$wt/$d"
done
bbody="$(base_body "$wt")"
fails_of() {  # $1=输出文件 $2=退出码 → 失败集合（与 $now 同口径）；解析不出返回 1
  [[ $2 -eq 0 ]] && return 0
  if [[ $mode == sig ]]; then sig_of "$1"; echo; return 0; fi
  local ids; ids="$(failed_ids "$1")"
  [[ -n "$ids" ]] || return 1
  printf '%s\n' "$ids"
}
bout="$tmpd/bout"; t0=$SECONDS; run "$wt" "$bout" "$bbody"; brc=$?; t_base=$((SECONDS - t0)); t_run=$((t_del + t_base))
base_fail="$(fails_of "$bout" 1)"
new=$(comm -23 <(printf '%s\n' "$now") <(printf '%s\n' "$base_fail") | grep -v '^$' || true)

# ---- 4. 新失败重跑：交付侧重跑整体通过、或基线侧也红过 → 抖动（FLAKY），不算本任务弄坏的
flaky=""
probe="${TASK_FLAKY_PROBE:-2}"; [[ "$probe" =~ ^[0-9]+$ ]] && probe=$((10#$probe)) || probe=2
(( probe > 5 )) && probe=5
budget="${TASK_VERIFY_BUDGET:-540}"; [[ "$budget" =~ ^[0-9]+$ ]] && budget=$((10#$budget)) || budget=540
# 能否按单个用例判转绿：签名模式不行（签名常带端口 / 路径等随机内容）；带提前停参数的不行（没出现可能是没跑到）
full_run=1
[[ $mode == sig ]] && full_run=0
for tok in $body; do case "$tok" in -x|--exitfirst|--maxfail*|--bail*|-[a-zA-Z]*x*) [[ "$tok" == --* || "$tok" == -x || "$tok" =~ ^-[a-wyzA-Z]*x ]] && full_run=0 ;; esac; done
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
    f="$(fails_of "$o" 1)"   # 基线侧只认同一用例 / 同一签名红过；解析不出就当没红过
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
[[ -n "$flaky" ]] && verdict 0 "FLAKY $(printf '%s\n' "$flaky" | wc -l | tr -d ' ')"
verdict 0 "PASS_PREEXISTING $(printf '%s\n' "$now" | wc -l | tr -d ' ')"
