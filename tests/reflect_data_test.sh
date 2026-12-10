#!/usr/bin/env bash
# reflect_data.sh：/task:reflect 的取数。异常事件只按事件列判（描述里出现 FAILED 不算）、重复派发按 nonce 计、
#   审查返工按任务计提交数、待决策 / 失败与打回取自 backlog、--since 与 .claude/auto/reflected 限定范围、中文截断不切坏字符。
#   用法：bash tests/reflect_data_test.sh（在仓库任意位置运行，需要 git、perl）
set -uo pipefail

rd="$(cd "$(dirname "$0")/.." && pwd)/plugins/task/skills/reflect/reflect_data.sh"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
eq() { if [[ "$3" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1：期望「$2」，实际「$3」"; fails=$((fails + 1)); fi; }
section() { awk -v h="## $1" '$0 == h {on=1; next} /^## /{on=0} on' <<<"$out"; }

cd "$tmp" || exit 1
git init -q . && git config user.email t@t && git config user.name t
mkdir -p .claude/auto
cat > .claude/backlog.md <<'MD'
## P1 — 重要

| ID | 任务 | 模块 | 状态 | 依赖 | 备注 |
|----|------|------|------|------|------|
| T-001 | a | m | 待开始 | — | 验收：x · 自动失败×1：超时 · 打回（2026-12-02）：颜色不对 |
| T-002 | b | m | 待开始 | — | 验收：y |
| T-003 | 支持 a \| b 语法 | m | 待开始 | — | 验收：`x \| y` · 自动失败×2：`run; check` 超时 |

## 待决策

| 任务 | 问题 | 选项（推荐在前） | 挂起时间 |
|------|------|-----------------|---------|
| T-002 | 超限按扩列还是拒绝？ | A / B | 2026-12-02 |
| T-003 | 用 a \| b 还是 c？ | A / B | 2026-12-02 |
MD
cat > .claude/auto/run.log <<'L'
2026-11-01 10:00:00 | T-000 | DISPATCH | nonce=aa
2026-11-01 10:30:00 | T-000 | FAILED→待开始 | 旧的
2026-12-01 10:00:00 | T-001 | DISPATCH | nonce=bb
2026-12-01 10:00:01 | T-001 | DISPATCH | nonce=bb
2026-12-01 10:20:00 | T-001 | DONE→待验证 | commits 2 | 20m | 衍生 0 | 中位周期计入带括号 FAILED
2026-12-01 11:00:00 | T-002 | DISPATCH | nonce=cc
2026-12-01 11:05:00 | T-002 | WATCHDOG | IDLE out=31m | 已催促
2026-12-01 11:40:00 | T-002 | WATCHDOG | IDLE out=31m | 正常（长测试在跑）
2026-12-01 12:00:00 | STOP | 池空
2026-12-01 12:10:00 | STOP | 连续 3 轮无进展
L
git commit -q --allow-empty -m "feat: T-001 a"
git commit -q --allow-empty -m "fix: review 修复 — T-001 再修"
git commit -q --allow-empty -m "fix: review 修复 — T-001 $(printf '边界%.0s' {1..100})"
git commit -q --allow-empty -m "fix: review 修复 — 没带任务号"
# 起始当天、早于此刻的提交（git 的 --since=日期 会补成当前时刻，曾漏掉它）
GIT_COMMITTER_DATE="$(date +%F)T00:00:01" git commit -q --allow-empty -m "fix: review 修复 — T-009 当天凌晨"

out="$(bash "$rd" --since 2026-12-01)"
eq "范围按 --since 计任务" "起：2026-12-01 · 止：$(date +%F) · 派发过的任务 2 个" "$(section 范围)"
eq "异常事件只认事件列，看门狗判正常、池空停机不算" "2026-12-01 11:05:00 | T-002 | WATCHDOG | IDLE out=31m | 已催促
2026-12-01 12:10:00 | STOP | 连续 3 轮无进展" "$(section 异常事件)"
eq "重复派发" "T-001 nonce=bb × 2" "$(section 重复派发)"
eq "审查返工计数，没带任务号的单独计" "T-001 × 2
未标任务 × 1" "$(section 审查返工 | sed 's/ · .*//' | grep -v T-009)"
eq "截断后是合法 UTF-8" "" "$(section 审查返工 | perl -MEncode -ne 'eval { decode("UTF-8", $_, Encode::FB_CROAK); 1 } or print "BAD"')"
eq "长标题截到 140 字加省略号" "141 …" "$(section 审查返工 | grep '^T-001' | perl -CSD -Mutf8 -ne 'chomp; print length($_), " ", substr($_, -1)')"
eq "起始当天早于此刻的提交也算（今天为起点）" "T-009 × 1" "$(bash "$rd" --since "$(date +%F)" | awk '/^## 审查返工/{on=1;next} /^## /{on=0} on' | sed 's/ · .*//' | grep T-009)"
eq "待决策，转义竖线不切列" "T-002 · 超限按扩列还是拒绝？
T-003 · 用 a \\| b 还是 c？" "$(section 待决策)"
eq "在池任务的失败与打回，转义竖线不错列、反引号里的 ; 不切" "T-001 · 自动失败×1：超时
T-001 · 打回（2026-12-02）：颜色不对
T-003 · 自动失败×2：\`run; check\` 超时" "$(section '在池任务的失败与打回（不限日期；已归档任务的失败看上面的异常事件）')"
eq "插件不在这个仓库" "IN_REPO no" "$(section 插件源码)"
eq "规则体量有 loop 技能且不重复" "1" "$(section 规则体量 | grep -c 'skills/loop/SKILL.md$')"

echo 2026-12-02 > .claude/auto/reflected
out="$(bash "$rd")"
eq "缺省从上次反思之后算" "起：2026-12-02 · 止：$(date +%F) · 派发过的任务 0 个" "$(section 范围)"
eq "没有内容写「无」" "无" "$(section 重复派发)"

eq "--since=日期 写法也认" "起：2026-12-01" "$(bash "$rd" --since=2026-12-01 | awk '/^## 范围/{getline; print}' | sed 's/ · .*//')"
bash "$rd" --since 12/01 >/dev/null 2>&1; eq "日期格式错误退出码 2" 2 "$?"
bash "$rd" 2026-12-01 >/dev/null 2>&1; eq "不认识的参数退出码 2" 2 "$?"
nop="$tmp/nop"; mkdir -p "$nop"; for c in awk sed git grep sort date cat cut head tr wc mkdir dirname; do ln -sf "$(command -v $c)" "$nop/$c"; done
eq "没有 perl 不截断但不丢内容" "T-001 × 2" "$(PATH="$nop" /bin/bash "$rd" --since 2026-12-01 | awk '/^## 审查返工/{on=1;next} /^## /{on=0} on' | sed 's/ · .*//' | grep '^T-001')"
(cd / && bash "$rd" >/dev/null 2>&1); eq "不在项目根退出码 2" 2 "$?"

(( fails == 0 )) && echo "全部通过" || { echo "失败 $fails 项"; exit 1; }
