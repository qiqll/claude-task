#!/usr/bin/env bash
# 一次跑完 /task:loop C1 里除测试以外的机器验收，只输出结论行，调度员不用把每条 git 命令的原始输出搬进上下文。
#   用法：accept_checks.sh <current 文件> '<报告 COMMITS 原文>'（在项目根执行；task / start_sha / dirty 从 current 读）
#     没有报告（FAILED 回滚前核对）时 COMMITS 传 '—'：提交归属只看 message 是否含任务 ID
#   accept_checks.sh --dirty：输出此刻的脏文件路径（逗号分隔、原始 UTF-8、不转义），派发时记进 current 的 dirty=
#     与本脚本、worker_progress.sh 的比较口径一致；手拼 git status --porcelain 会把中文路径转义成 "\346…"，比不上
#   accept_checks.sh --def T-0NN：派发时冻结任务定义（优先级 / 标题 / 验收 / 验收方式 / 外部验证 / 默认通过）到 .claude/auto/def，
#     输出指纹（记进 current 的 def_hash=）；backlog 里找不到该任务行时退出码 2（此时 .claude/auto/def 已删，不留上一个任务的）
#   accept_checks.sh --evidence <current 文件>：把 verify_tests.sh 写的 .claude/auto/evidence/T-0NN.test 与 current 的
#     开工提交、定义指纹合成 .claude/auto/evidence/T-0NN.md（归档时抄进 dev-progress），run.log 追加 EVIDENCE 行
#     （带 testsec=<verify_tests.sh 的总耗时秒数>，面板据此算测试占任务的时间；旧版 .test 没有 TIME 行就不写）
#   accept_checks.sh --testtime <current 文件>：结论不是 待验证 / 已完成 时用：.test 里有 TIME 行就往 run.log 追加
#     TESTTIME testsec=N（失败、超时的验收往往最耗测试时间，不记会让测试占比偏低），然后删掉该任务的证据文件
#   输出（每项一行，顺序固定；列表项另起缩进行）：
#     ATTRIB OK <n> | ATTRIB EMPTY | ATTRIB FOREIGN <n>      区间提交都在 COMMITS 里且 message 含任务 ID；FOREIGN 后列出不认识的提交
#     SCOPE OK | SCOPE VIOLATION                              diff 碰了开工脏文件或 backlog / dev-plan / dev-progress
#     DEF OK | DEF NONE | DEF DRIFT | DEF MISSING            任务定义与派发时冻结的是否一致（NONE = current 没有 def_hash，旧版派发）；
#                                                             DRIFT 列出变了的字段，MISSING = backlog 里该任务行没了
#     LEFTOVER NONE | LEFTOVER <n>                            git status 相对 dirty 新增的脏文件（worker 遗留）
#     WEAKEN OK | WEAKEN WARN <n> | WEAKEN ERROR              check_test_weakening.sh 的结论，WARN 原文另起行
#     RISK NONE | RISK <n>                                    命中高风险区域的路径（依赖清单只在依赖段变化时算）
#     ONLY_TESTS yes|no                                       VERIFY §2(a)「只动测试」
#     REDGREEN yes|no                                         任务定义有「验收方式：红转绿」：verify_tests.sh 要加 --red-green
#     UI yes|no                                               改了界面 / 文案文件（.tsx/.vue/.html/.css/.svg/模板等，或 i18n/locales/templates/layout 目录下的，测试文件不算）：VERIFY §2(c) 不适用
#   退出码：0=跑完（结论看输出）  2=用法 / current 字段错误
# 兼容 macOS bash 3.2 + BSD 工具，也兼容 GNU。
set -uo pipefail

SK="$(cd "$(dirname "$0")" && pwd)"
# porcelain -z：每条 "XY path\0"，重命名/复制后面多一条原路径；运行目录不算（已 gitignore，防万一）
porcelain_paths() {
  local entry st path skip_next=0
  while IFS= read -r -d '' entry; do
    if (( skip_next )); then skip_next=0; continue; fi
    st="${entry:0:2}"; path="${entry:3}"
    [[ "$st" == *R* || "$st" == *C* ]] && skip_next=1
    case "$path" in .claude/auto/*|.claude/inbox/*) continue ;; esac
    printf '%s\n' "$path"
  done < <(git --no-optional-locks status --porcelain -z)
}
if [[ "${1:-}" == "--dirty" ]]; then porcelain_paths | paste -sd, -; exit 0; fi

# 任务定义：所在优先级表、标题、备注里第一条「验收：」「外部验证：」「默认通过：」子句和全部「验收方式：」子句（子句按反引号外的 ；/;/ · 切，冒号全角半角都认），每行 key=value
def_text() {
  awk -v id="$1" '
    function trim(x) { gsub(/^[ \t]+|[ \t]+$/, "", x); return x }
    # 闭合的反引号段里的 ；/;/ · 先换成占位符，切完子句再还原（命令原样，与面板 noteClauses 同口径）
    function hide(x,   out, seg, t) {
      t = x; if (gsub(/`/, "`", t) % 2) return x   # 反引号数是奇数：有落单的，整条不保护（免得它和后面的配对、吞掉中间的子句）
      out = ""
      while (match(x, /`[^`]*`/)) {
        seg = substr(x, RSTART, RLENGTH); gsub(/ · /, "\003", seg); gsub(/；/, "\004", seg); gsub(/;/, "\005", seg)
        out = out substr(x, 1, RSTART - 1) seg; x = substr(x, RSTART + RLENGTH)
      }
      return out x
    }
    function show(x) { gsub(/\003/, " · ", x); gsub(/\004/, "；", x); gsub(/\005/, ";", x); return x }
    /^## / { sec = ""; if ($0 ~ /^## P[0-3]/) sec = substr($0, 4, 2); next }
    sec == "" || !/^\|/ { next }
    {
      line = $0; gsub(/\\\|/, "\001", line)
      n = split(line, c, "|"); if (n < 8 || trim(c[2]) != id) next
      note = hide(c[7]); gsub(/；|;| · /, "\002", note)
      m = split(note, cl, "\002"); acc = ""; how = ""; ext = ""; dp = ""
      for (i = 1; i <= m; i++) {
        t = show(trim(cl[i]))
        if (acc == "" && t ~ /^验收(：|:)/) acc = t
        else if (t ~ /^验收方式(：|:)/) how = how (how == "" ? "" : "、") t   # 自动 / 红转绿可能各写一条，都要冻结
        else if (ext == "" && t ~ /^外部验证(：|:)/) ext = t
        else if (dp == "" && t ~ /^默认通过(：|:)/) dp = t
      }
      # 宁严勿宽兜底：子句没认出、但整条备注里有的（被包进别的子句里），照样冻结（与面板 VERIFY_HOLD 的整条匹配同口径）
      raw = c[7]
      if (dp == "" && raw ~ /默认通过(：|:)[ \t]*否/) dp = "默认通过：否"
      if (ext == "" && match(raw, /外部验证(：|:)[^；;]*/)) { ext = substr(raw, RSTART, RLENGTH); sub(/ · .*/, "", ext); ext = trim(ext) }
      out = "优先级=" sec "\n任务=" trim(c[3]) "\n验收=" acc "\n验收方式=" how "\n外部验证=" ext "\n默认通过=" dp
      gsub(/\001/, "\\|", out); print out; found = 1; exit
    }
    END { exit found ? 0 : 1 }' .claude/backlog.md
}
sha() { { command -v shasum >/dev/null && shasum -a 256 || sha256sum; } | cut -c1-16; }
if [[ "${1:-}" == "--def" ]]; then
  [[ -n "${2:-}" ]] || { echo "用法: $0 --def T-0NN" >&2; exit 2; }
  rm -f .claude/auto/def
  d="$(def_text "$2")" || { echo "backlog 里找不到 $2" >&2; exit 2; }
  mkdir -p .claude/auto && printf '%s\n' "$d" >.claude/auto/def
  printf '%s\n' "$d" | sha; exit 0
fi

# verify_tests.sh 自己写的 TIME 行（格式严格匹配，被测项目输出里碰巧以 TIME: 开头的行不算）
time_sec() { sed -n 's/^TIME: total=\([0-9][0-9]*\)s run=[0-9][0-9]*s base=[0-9][0-9]*s rerun=[0-9][0-9]*s$/\1/p' "$1" | tail -n 1; }
time_re='^TIME: total=[0-9]+s run=[0-9]+s base=[0-9]+s rerun=[0-9]+s$'
evidence=0; [[ "${1:-}" == "--evidence" ]] && { evidence=1; shift; }
testtime=0; [[ "${1:-}" == "--testtime" ]] && { testtime=1; shift; }
cur="${1:-}"; commits="${2:-}"
[[ -n "$cur" && -f "$cur" ]] || { echo "用法: $0 <current 文件> '<COMMITS>'" >&2; exit 2; }
field() { sed -n "s/^$1=//p" "$cur" | head -n 1; }
task="$(field task)"; start="$(field start_sha)"; dirty="$(field dirty)"; def_hash="$(field def_hash)"
[[ -n "$task" ]] || { echo "current 缺少 task" >&2; exit 2; }
if (( testtime )); then
  ev=".claude/auto/evidence/$task"
  tsec=""; [[ -f "$ev.test" ]] && tsec="$(time_sec "$ev.test")"
  [[ -n "$tsec" ]] && printf '%s | %s | TESTTIME | testsec=%s\n' "$(date '+%F %T')" "$task" "$tsec" >>.claude/auto/run.log
  rm -f "$ev".*
  echo "TESTTIME ${tsec:-NONE}"; exit 0
fi
if (( evidence )); then
  ev=".claude/auto/evidence/$task"
  # 可重跑：.test 在就（重新）合成 md；run.log 的 EVIDENCE 行同一开工提交只记一次；最后才删 .test
  if [[ -f "$ev.test" ]]; then
    verdict="$(sed -n 's/^VERDICT: //p' "$ev.test" | tail -n 1)"
    tsec="$(time_sec "$ev.test")"
    # 输出尾部按 4 空格缩进成代码块：里面的 ``` 或 ### T-xxx 不会切断 dev-progress 的记录
    # 报告的全部假设（backlog 备注只抄 [行为] 项，[实现] 项留在这里随证据归档）
    # 续行（下一个字段名之前的行）一并取，合成一行
    assume="$(awk '/^ASSUMPTIONS: /{on=1; sub(/^ASSUMPTIONS: /, ""); printf "%s", $0; next} on && (/^[A-Z_]+:/ || /^=== /){exit} on{printf " %s", $0}' .claude/auto/report 2>/dev/null)"
    { echo "开工提交 \`${start:0:7}\` · 定义指纹 \`${def_hash:-—}\` · 测试 ${verdict:-—}${tsec:+（耗时 ${tsec}s）}"
      [[ -n "$assume" && "$assume" != "—" ]] && echo "假设：$assume"
      echo
      grep -v '^VERDICT: ' "$ev.test" | grep -vE "$time_re" | sed 's/^/    /'; } >"$ev.md"
    grep -qF "| $task | EVIDENCE | start=${start:0:7} " .claude/auto/run.log 2>/dev/null ||
      printf '%s | %s | EVIDENCE | start=%s def=%s test=%s%s\n' "$(date '+%F %T')" "$task" "${start:0:7}" "${def_hash:-—}" "${verdict%% *}" "${tsec:+ testsec=$tsec}" >>.claude/auto/run.log
    rm -f "$ev.test"
  fi
  if [[ -f "$ev.md" ]]; then echo "$ev.md"; else echo "NONE"; fi   # 都不在：已归档过或没存证据，照常往下走
  exit 0
fi
git rev-parse --verify -q "${start:-x}^{commit}" >/dev/null || { echo "current 的 start_sha 无效: $start" >&2; exit 2; }
in_dirty() { case ",$dirty," in *",$1,"*) return 0 ;; esac; return 1; }
list() { while IFS= read -r l; do [[ -n "$l" ]] && echo "  $l"; done; }

# ---- 提交归属
n=0; foreign=""
# 报告里的 sha 常带逗号、括号说明（d79bf35（feat: …）），只取 ≥7 位的连续 hex 段当候选
cands="$(printf '%s' "$commits" | tr -cs '0-9a-fA-F' '\n' | awk 'length($0) >= 7')"
by_list=1; [[ -z "$cands" ]] && by_list=0
while IFS= read -r sha; do
  [[ -z "$sha" ]] && continue
  n=$((n + 1)); known=$(( ! by_list ))
  while IFS= read -r c; do
    [[ -n "$c" && "$sha" == "$c"* ]] && { known=1; break; }
  done <<< "$cands"
  git log -1 --format=%B "$sha" | grep -qF "$task" || known=0
  (( known )) || foreign="$foreign$(git log -1 --format='%h %s' "$sha")"$'\n'
done < <(git rev-list --reverse "$start..HEAD")
if (( n == 0 )); then echo "ATTRIB EMPTY"
elif [[ -n "$foreign" ]]; then echo "ATTRIB FOREIGN $(printf '%s' "$foreign" | grep -c .)"; printf '%s' "$foreign" | list
else echo "ATTRIB OK $n"; fi

# ---- 越界
changed="$(git -c core.quotePath=false diff --name-only "$start" HEAD)"
bad=""
while IFS= read -r p; do
  [[ -z "$p" ]] && continue
  case "$p" in .claude/backlog.md|.claude/dev-plan.md|.claude/dev-progress.md) bad="$bad$p"$'\n'; continue ;; esac
  in_dirty "$p" && bad="$bad${p}（开工脏文件）"$'\n'
done <<< "$changed"
if [[ -n "$bad" ]]; then echo "SCOPE VIOLATION"; printf '%s' "$bad" | list; else echo "SCOPE OK"; fi

# ---- 任务定义（派发后被改窄 / 删掉）
if [[ -z "$def_hash" ]]; then echo "DEF NONE"
elif ! now_def="$(def_text "$task")"; then echo "DEF MISSING"
elif [[ "$(printf '%s\n' "$now_def" | sha)" == "$def_hash" ]]; then echo "DEF OK"
else
  echo "DEF DRIFT"
  if [[ -f .claude/auto/def ]]; then
    diff <(cat .claude/auto/def) <(printf '%s\n' "$now_def") | sed -n 's/^< /派发时 /p; s/^> /现在 /p' | list
  else echo "  （.claude/auto/def 不在，无法列出差异）"; fi
fi

# ---- 遗留（与开工时 dirty 同口径：git status --porcelain 的默认粒度）
left=""
while IFS= read -r path; do
  [[ -n "$path" ]] && ! in_dirty "$path" && left="$left$path"$'\n'
done < <(porcelain_paths)
if [[ -n "$left" ]]; then echo "LEFTOVER $(printf '%s' "$left" | grep -c .)"; printf '%s' "$left" | list; else echo "LEFTOVER NONE"; fi

# ---- 测试改弱
w="$(bash "$SK/check_test_weakening.sh" "$start" 2>&1)"; rc=$?
case $rc in
  0) echo "WEAKEN OK" ;;
  1) echo "WEAKEN WARN $(printf '%s\n' "$w" | grep -c '^WARN:')"; printf '%s\n' "$w" | grep '^WARN:' | list ;;
  *) echo "WEAKEN ERROR"; printf '%s\n' "$w" | head -n 3 | list ;;
esac

# ---- 高风险区域
risk_re='migration|alembic|/models/|auth|security|crypto|secret|billing|quota|pricing|Dockerfile|docker-compose|nginx|\.github/|requirements.*\.txt'
lock_re='(^|/)([^/]+\.lock|[^/]+-lock\.(json|ya?ml)|npm-shrinkwrap\.json|bun\.lockb?)$'
# 依赖段有没有变：解析两侧的 package.json / pyproject.toml 比较依赖表；解析不了就按命中算（宁可多问）
py="$(command -v python3 2>/dev/null || command -p -v python3 2>/dev/null)"
deps_changed() {
  [[ -n "$py" ]] || return 0
  local old new
  old="$(git show "$start:$1" 2>/dev/null)"; new="$(git show "HEAD:$1" 2>/dev/null)"
  printf '%s\0%s' "$old" "$new" | "$py" -I -c '
import json, sys
old, new = sys.stdin.read().split("\0", 1)
name = sys.argv[1].rsplit("/", 1)[-1]
def deps(text):
    if not text.strip(): return {}
    if name == "package.json":
        d = json.loads(text)
        return {k: d.get(k) for k in ("dependencies", "devDependencies", "peerDependencies", "optionalDependencies", "bundledDependencies")}
    try: import tomllib
    except ImportError:
        try: import tomli as tomllib
        except ImportError: return toml_text(text)
    d = tomllib.loads(text); p = d.get("project", {}); po = d.get("tool", {}).get("poetry", {})
    out = {"project": p.get("dependencies"), "optional": p.get("optional-dependencies"), "groups": d.get("dependency-groups"),
           "build": d.get("build-system", {}).get("requires")}
    for k, v in po.items():
        if k.endswith("dependencies"): out["poetry." + k] = v
    for g, v in (po.get("group") or {}).items(): out["poetry.group." + g] = (v or {}).get("dependencies")
    return out
def toml_text(text):
    # 没有 TOML 解析器（macOS 自带 3.9）：按 [表头] 切段，依赖表整段比较，[project] 里只取 dependencies / optional-dependencies 键（值可跨行）
    import re
    out, sec, key, depth = {}, "", None, 0
    for line in text.splitlines():
        t = line.split("#", 1)[0].strip()
        if key is None:
            h = re.match(r"^\[\[?([^\]]+)\]\]?$", t)
            if h: sec = h.group(1).strip(); continue
        if re.search(r"(^|\.)(dependencies|dev-dependencies|optional-dependencies|dependency-groups)$|^build-system$", sec):
            out.setdefault(sec, []).append(t); continue
        if sec == "project":
            if key is None:
                m = re.match(r"^(dependencies|optional-dependencies)\s*=", t)
                if not m: continue
                key = m.group(1)
            out.setdefault("project." + key, []).append(t)
            depth += t.count("[") + t.count("{") - t.count("]") - t.count("}")
            if depth <= 0: key, depth = None, 0
    return out
def norm(d): return {k: v for k, v in d.items() if v not in (None, [], {})}
try: sys.exit(0 if norm(deps(old)) != norm(deps(new)) else 1)
except Exception: sys.exit(0)
' "$1"
}
risk=""
while IFS= read -r p; do
  [[ -z "$p" ]] && continue
  if printf '%s\n' "$p" | grep -qE "$risk_re|$lock_re"; then risk="$risk$p"$'\n'
  else case "$p" in package.json|*/package.json|pyproject.toml|*/pyproject.toml) deps_changed "$p" && risk="$risk${p}（依赖段）"$'\n' ;; esac; fi
done <<< "$changed"
if [[ -n "$risk" ]]; then echo "RISK $(printf '%s' "$risk" | grep -c .)"; printf '%s' "$risk" | list; else echo "RISK NONE"; fi

# ---- 只动测试（VERIFY §2(a)）
only=no
if [[ -n "$changed" ]]; then
  only=yes
  while IFS= read -r p; do
    [[ -z "$p" ]] && continue
    printf '%s\n' "$p" | grep -qE '\.(ya?ml|json)$' && { only=no; break; }
    printf '%s\n' "$p" | grep -qE '(^|/)(tests?|__tests__)/|_test\.|\.test\.|\.spec\.|(^|/)test_[^/]*$|conftest\.py$' || { only=no; break; }
  done <<< "$changed"
fi
echo "ONLY_TESTS $only"

# ---- 先红后绿：派发时冻结的定义或现在的任务行里有「验收方式：红转绿」就要（两处取并集：删掉标记也关不掉）
rg=no
# 冻结文件只在指纹对得上本任务的 def_hash 时采信（旧版派发 / 上一个任务留下的不算）
[[ -n "$def_hash" && -f .claude/auto/def && "$(sha <.claude/auto/def)" == "$def_hash" ]] &&
  grep -qE '^验收方式=.*红转绿' .claude/auto/def && rg=yes
[[ -n "${now_def:-}" ]] || now_def="$(def_text "$task")" || now_def=""   # DEF NONE 时上面没取
printf '%s\n' "$now_def" | grep -qE '^验收方式=.*红转绿' && rg=yes
echo "REDGREEN $rg"

# ---- 界面文件（VERIFY §2(c)：样子要人看，测试过了也不免验）
ui=no
while IFS= read -r p; do
  [[ -z "$p" ]] && continue
  printf '%s\n' "$p" | grep -qE '(^|/)(tests?|__tests__)/|_test\.|\.test\.|\.spec\.' && continue
  printf '%s\n' "$p" | grep -qiE '\.(tsx|jsx|vue|svelte|astro|html?|css|scss|sass|less|svg|mdx|erb|hbs|ejs|j2|njk|liquid|twig|dart|swift|xib|storyboard)$|(^|/)(i18n|locales?|lang|templates|layouts?)/' && { ui=yes; break; }
done <<< "$changed"
echo "UI $ui"
exit 0
