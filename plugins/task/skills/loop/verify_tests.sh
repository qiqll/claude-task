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
#   有新失败时，交付命令与基线命令各重跑 TASK_FLAKY_PROBE 次（默认 2，0 = 不重跑）：稳定的仍是 FAIL_NEW，抖动的
#   列为 FLAKY:（部分抖动时 FAIL_NEW 只算稳定的）。重跑超时 → FAIL_TIMEOUT，重跑红了却解析不出用例 → FAIL_UNPARSED。
#   [evidence_file]：把交付运行输出最后 15 行与 VERDICT 行写进该文件（验收证据，见 /task:loop C4）。
# 兼容 macOS（无 timeout 命令，用 perl alarm）。
set -uo pipefail

start="${1:-}"; cmd="${2:-}"; tmo="${3:-900}"; evid="${4:-}"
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
failed_ids() {  # pytest / vitest / jest / go test / node --test 的失败用例名
  {
    # pytest / vitest / jest
    grep -oE '^(FAILED|ERROR) [^ ]+|^ *(FAIL|×|✗) .+' "$1" | sed -E 's/^(FAILED|ERROR) //; s/^ *(FAIL|×|✗) //; s/ - .*$//'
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
verdict() {  # $1=退出码 $2=VERDICT 行正文；有证据文件就把交付输出尾部与结论写进去
  echo "VERDICT: $2"
  [[ -n "$evid" ]] && { mkdir -p "$(dirname "$evid")" && printf '%s\nVERDICT: %s\n' "$tail15" "$2" >"$evid"; }
  exit "$1"
}
out=$(mktemp); run "$root" "$out"; rc=$?
tail15="$(tail -n 15 "$out")"; printf '%s\n' "$tail15"
[[ $rc -eq 0 ]] && { rm -f "$out"; verdict 0 "PASS"; }
[[ $rc -eq 142 ]] && { rm -f "$out"; verdict 1 "FAIL_TIMEOUT（${tmo}s）"; }
now=$(failed_ids "$out"); mode=ids
[[ -z "$now" ]] && { now="$(sig_of "$out")"; mode=sig; }
rm -f "$out"
[[ "$now" == "SIG: " ]] && verdict 1 "FAIL_UNPARSED rc=$rc"
(( outside )) && verdict 1 "UNVERIFIABLE cd 越出工作区（${cddir}），无法在开工版本上跑基线比对"

# ---- 3. 有失败：在 START 的临时 worktree 跑基线比对（软链未跟踪的环境目录）
wt=$(mktemp -d)/base
git worktree add -q --detach "$wt" "$start" || verdict 1 "FAIL_UNPARSED 无法建基线 worktree"
cleanup() { git worktree remove --force "$wt" >/dev/null 2>&1; }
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
bout=$(mktemp); run "$wt" "$bout" "$bbody"; brc=$?
base_fail="$(fails_of "$bout" 1)"
rm -f "$bout"
new=$(comm -23 <(printf '%s\n' "$now") <(printf '%s\n' "$base_fail") | grep -v '^$' || true)

# ---- 4. 新失败重跑：交付侧不是每次都红、或基线侧红过 → 抖动（FLAKY），不算本任务弄坏的
flaky=""
probe="${TASK_FLAKY_PROBE:-2}"; [[ "$probe" =~ ^[0-9]+$ ]] || probe=2
if [[ -n "$new" && $probe -gt 0 ]]; then
  seen_green=""; seen_base_red=""
  export RERUN=1
  for ((i = 1; i <= probe; i++)); do
    o=$(mktemp); run "$root" "$o"; r=$?
    [[ $r -eq 142 ]] && { rm -f "$o"; cleanup; verdict 1 "FAIL_TIMEOUT（重跑 ${tmo}s）"; }
    f="$(fails_of "$o" $r)" || { rm -f "$o"; cleanup; verdict 1 "FAIL_UNPARSED 重跑失败但解析不出用例 rc=$r"; }
    rm -f "$o"
    seen_green="$seen_green$(comm -23 <(printf '%s\n' "$new") <(printf '%s\n' "$f" | sort -u) | grep -v '^$')"$'\n'
    o=$(mktemp); run "$wt" "$o" "$bbody"; r=$?
    [[ $r -eq 142 ]] && { rm -f "$o"; cleanup; verdict 1 "FAIL_TIMEOUT（基线重跑 ${tmo}s）"; }
    f="$(fails_of "$o" 1)"   # 基线侧只看红过哪些，解析不出就当没红过
    rm -f "$o"
    seen_base_red="$seen_base_red$(comm -12 <(printf '%s\n' "$new") <(printf '%s\n' "$f" | sort -u) | grep -v '^$')"$'\n'
  done
  unset RERUN
  flaky="$(printf '%s%s' "$seen_green" "$seen_base_red" | grep -v '^$' | sort -u)"
  new="$(comm -23 <(printf '%s\n' "$new") <(printf '%s\n' "$flaky") | grep -v '^$' || true)"
fi
cleanup

[[ -n "$flaky" ]] && printf '%s\n' "$flaky" | sed 's/^/  FLAKY: /'
if [[ -n "$new" ]]; then
  echo "$new" | sed 's/^/  NEW: /'
  verdict 1 "FAIL_NEW $(printf '%s\n' "$new" | wc -l | tr -d ' ')"
fi
[[ $brc -eq 142 ]] && verdict 1 "FAIL_TIMEOUT（基线超时，无法比对）"
comm -23 <(printf '%s\n' "$now") <(printf '%s\n' "$flaky") | grep -v '^$' | sed 's/^/  PREEXISTING: /'
[[ -n "$flaky" ]] && verdict 0 "FLAKY $(printf '%s\n' "$flaky" | wc -l | tr -d ' ')"
verdict 0 "PASS_PREEXISTING $(printf '%s\n' "$now" | wc -l | tr -d ' ')"
