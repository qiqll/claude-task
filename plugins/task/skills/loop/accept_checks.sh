#!/usr/bin/env bash
# 一次跑完 /task:loop C1 里除测试以外的机器验收，只输出结论行，调度员不用把每条 git 命令的原始输出搬进上下文。
#   用法：accept_checks.sh <current 文件> '<报告 COMMITS 原文>'（在项目根执行；task / start_sha / dirty 从 current 读）
#     没有报告（FAILED 回滚前核对）时 COMMITS 传 '—'：提交归属只看 message 是否含任务 ID
#   输出（每项一行，顺序固定；列表项另起缩进行）：
#     ATTRIB OK <n> | ATTRIB EMPTY | ATTRIB FOREIGN <n>      区间提交都在 COMMITS 里且 message 含任务 ID；FOREIGN 后列出不认识的提交
#     SCOPE OK | SCOPE VIOLATION                              diff 碰了开工脏文件或 backlog / dev-plan / dev-progress
#     LEFTOVER NONE | LEFTOVER <n>                            git status 相对 dirty 新增的脏文件（worker 遗留）
#     WEAKEN OK | WEAKEN WARN <n> | WEAKEN ERROR              check_test_weakening.sh 的结论，WARN 原文另起行
#     RISK NONE | RISK <n>                                    命中高风险区域的路径（依赖清单只在依赖段变化时算）
#     ONLY_TESTS yes|no                                       VERIFY §2(a)「只动测试」
#   退出码：0=跑完（结论看输出）  2=用法 / current 字段错误
# 兼容 macOS bash 3.2 + BSD 工具，也兼容 GNU。
set -uo pipefail

SK="$(cd "$(dirname "$0")" && pwd)"
cur="${1:-}"; commits="${2:-}"
[[ -n "$cur" && -f "$cur" ]] || { echo "用法: $0 <current 文件> '<COMMITS>'" >&2; exit 2; }
field() { sed -n "s/^$1=//p" "$cur" | head -n 1; }
task="$(field task)"; start="$(field start_sha)"; dirty="$(field dirty)"
[[ -n "$task" ]] || { echo "current 缺少 task" >&2; exit 2; }
git rev-parse --verify -q "${start:-x}^{commit}" >/dev/null || { echo "current 的 start_sha 无效: $start" >&2; exit 2; }
in_dirty() { case ",$dirty," in *",$1,"*) return 0 ;; esac; return 1; }
list() { while IFS= read -r l; do [[ -n "$l" ]] && echo "  $l"; done; }

# ---- 提交归属
n=0; foreign=""
by_list=1; [[ -z "${commits//[[:space:]—-]/}" ]] && by_list=0
while IFS= read -r sha; do
  [[ -z "$sha" ]] && continue
  n=$((n + 1)); known=$(( ! by_list ))
  for c in $commits; do
    c="${c//[^0-9a-fA-F]/}"
    (( ${#c} >= 7 )) && [[ "$sha" == "$c"* ]] && { known=1; break; }
  done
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

# ---- 遗留（与开工时 dirty 同口径：git status --porcelain 的默认粒度）
left=""; skip_next=0
while IFS= read -r -d '' entry; do
  if (( skip_next )); then skip_next=0; continue; fi
  st="${entry:0:2}"; path="${entry:3}"
  [[ "$st" == *R* || "$st" == *C* ]] && skip_next=1
  case "$path" in .claude/auto/*|.claude/inbox/*) continue ;; esac
  in_dirty "$path" || left="$left$path"$'\n'
done < <(git --no-optional-locks status --porcelain -z)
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
deps_changed() {
  command -p python3 -c '' 2>/dev/null || return 0
  local old new
  old="$(git show "$start:$1" 2>/dev/null)"; new="$(git show "HEAD:$1" 2>/dev/null)"
  printf '%s\0%s' "$old" "$new" | command -p python3 -I -c '
import json, sys
old, new = sys.stdin.read().split("\0", 1)
name = sys.argv[1].rsplit("/", 1)[-1]
def deps(text):
    if not text.strip(): return {}
    if name == "package.json":
        d = json.loads(text)
        return {k: d.get(k) for k in ("dependencies", "devDependencies", "peerDependencies", "optionalDependencies", "bundledDependencies")}
    import tomllib
    d = tomllib.loads(text); p = d.get("project", {}); po = d.get("tool", {}).get("poetry", {})
    out = {"project": p.get("dependencies"), "optional": p.get("optional-dependencies"), "groups": d.get("dependency-groups"),
           "build": d.get("build-system", {}).get("requires")}
    for k, v in po.items():
        if k.endswith("dependencies"): out["poetry." + k] = v
    for g, v in (po.get("group") or {}).items(): out["poetry.group." + g] = (v or {}).get("dependencies")
    return out
try: sys.exit(0 if deps(old) != deps(new) else 1)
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
exit 0
