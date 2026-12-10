#!/usr/bin/env bash
# VERIFY §2 规则 (c)「机器可验全过、没有需人判断项 → 自动验收」的机器部分：
#   verify_split.sh 从 worker 报告拆出 VERIFY_MACHINE / VERIFY_HUMAN，判报告侧条件并给出「怎么验」（不含调度员已跑过的 TEST_CMD）；
#   accept_checks.sh 的 UI 行（改了界面文件 → 规则 (c) 不适用）。
#   用法：bash tests/verify_split_test.sh（在仓库任意位置运行，需要 git）
set -uo pipefail

sk="$(cd "$(dirname "$0")/.." && pwd)/plugins/task/skills/loop"
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
eq() {  # $1=说明 $2=期望 $3=实际
  if [[ "$3" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1：期望「$2」，实际「$3」"; fails=$((fails + 1)); fi
}
line() { printf '%s\n' "$2" | grep "^$1 " | head -n 1; }  # $1=输出行前缀 $2=全部输出

# $1=VERIFY_MACHINE 行（空 = 不写这一行） $2=VERIFY_HUMAN 行（空 = 不写，改写旧的 VERIFY: $3） $4=ASSUMPTIONS
report() {
  local f="$tmp/report"
  { echo "前面的说明文字"
    echo "=== TASK-AUTO REPORT ==="
    echo "NONCE: abcd1234"
    echo "RESULT: DONE"
    echo "TASK: T-001"
    echo 'TEST_CMD: bash tests/run.sh tests'
    echo "ASSUMPTIONS: ${4:-—}"
    [[ -n "$1" ]] && echo "VERIFY_MACHINE: $1"
    if [[ -n "$2" ]]; then echo "VERIFY_HUMAN: $2"; else echo "VERIFY: ${3:-—}"; fi
    echo "DERIVED:"
    echo "—"
    echo "BRIEF:"
    echo "VERIFY_HUMAN: 简报里同名的行不算字段"
    echo "=== END REPORT ==="; } > "$f"
  bash "$sk/verify_split.sh" "$f" 2>&1
}

# ---- 1. 只有命令（需人判断项为 —）→ 规则 (c) 报告侧满足，怎么验为空
out="$(report '`bash tests/run.sh tests` 覆盖 verify_tests 的入口叠加与先红后绿判定' '—')"
eq "只有命令：新格式" "FORMAT NEW" "$(line FORMAT "$out")"
eq "只有命令：机器可验有内容" "MACHINE yes" "$(line MACHINE "$out")"
eq "只有命令：无需人判断项" "HUMAN 0" "$(line HUMAN "$out")"
eq "只有命令：RULE_C yes" "RULE_C yes" "$(line RULE_C "$out")"
eq "只有命令：怎么验为空" "HOWTO —" "$(line HOWTO "$out")"

# ---- 2. 需人判断项里只是把 TEST_CMD 再写一遍 → 删掉后没有剩下的，仍满足
out="$(report '入口叠加与先红后绿判定' '跑 `bash  tests/run.sh   tests` 看末行全部通过')"
eq "人工项只是重跑 TEST_CMD（空白不同）：删掉" "HUMAN 0" "$(line HUMAN "$out")"
eq "人工项只是重跑 TEST_CMD：RULE_C yes" "RULE_C yes" "$(line RULE_C "$out")"

# ---- 3. 有需人判断项 → 不满足，怎么验只剩人要看的步骤，不含已跑命令
out="$(report '`bash tests/run.sh tests` 覆盖解析' '跑 `bash tests/run.sh tests` 看全部通过 → 打开 /task-dash 看待验证卡片有「怎么验」一栏 → 核对 README 新增段落的措辞')"
eq "有需人判断项：2 步" "HUMAN 2" "$(line HUMAN "$out")"
eq "有需人判断项：RULE_C no" "RULE_C no" "$(line RULE_C "$out")"
eq "有需人判断项：怎么验不含已跑命令" "HOWTO 打开 /task-dash 看待验证卡片有「怎么验」一栏 → 核对 README 新增段落的措辞" "$(line HOWTO "$out")"

# 同一步里有别的命令 → 整步保留（那条命令调度员没跑过）
out="$(report 'x' '跑 `bash tests/run.sh tests` 和 `bun test hooks`')"
eq "一步里有未跑过的命令：保留" "HOWTO 跑 \`bash tests/run.sh tests\` 和 \`bun test hooks\`" "$(line HOWTO "$out")"

# ---- 4. VERIFY_MACHINE 写了 TEST_CMD 以外的命令：调度员没跑 → 算需人判断，排最前
out="$(report '`bash tests/run.sh tests` 与 `bash scripts/smoke.sh`' '—')"
eq "机器可验里有额外命令：1 步" "HUMAN 1" "$(line HUMAN "$out")"
eq "机器可验里有额外命令：RULE_C no" "RULE_C no" "$(line RULE_C "$out")"
eq "机器可验里有额外命令：怎么验是跑它" "HOWTO 跑 \`bash scripts/smoke.sh\`" "$(line HOWTO "$out")"

# ---- 5. 机器可验为 —（worker 没说测试覆盖了什么）→ 不满足
out="$(report '—' '—')"
eq "机器可验为 —：RULE_C no" "RULE_C no" "$(line RULE_C "$out")"

# ---- 6. 假设：全是 [实现] 不挡；有 [行为] 或没标签的挡
out="$(report 'x' '—' '' '[实现] 解析放进新脚本；【实现】复用 norm 函数')"
eq "假设全是实现细节" "ASSUME IMPL 2" "$(line ASSUME "$out")"
eq "假设全是实现细节：RULE_C yes" "RULE_C yes" "$(line RULE_C "$out")"
out="$(report 'x' '—' '' '[实现] 解析放进新脚本；[行为] 缺省超时从 40 改 30 分钟')"
eq "有行为取舍" "ASSUME BEHAVIOR 1" "$(line ASSUME "$out")"
eq "有行为取舍：RULE_C no" "RULE_C no" "$(line RULE_C "$out")"
out="$(report 'x' '—' '' '解析放进新脚本; [实现] 复用 norm')"
eq "没标签的假设按行为取舍算" "ASSUME BEHAVIOR 1" "$(line ASSUME "$out")"

# ---- 7. 旧格式（只有 VERIFY）→ 不判规则 (c)，怎么验同样去掉已跑命令
out="$(report '' '' '跑 `bash tests/run.sh tests` → 看 CHANGELOG 新增一条')"
eq "旧格式" "FORMAT LEGACY" "$(line FORMAT "$out")"
eq "旧格式：RULE_C no" "RULE_C no" "$(line RULE_C "$out")"
eq "旧格式：怎么验去掉已跑命令" "HOWTO 看 CHANGELOG 新增一条" "$(line HOWTO "$out")"

# ---- 8. 多块取最后一块；没有报告块退出 2
{ echo "=== TASK-AUTO REPORT ==="; echo 'TEST_CMD: bash a.sh'; echo "VERIFY_MACHINE: x"; echo "VERIFY_HUMAN: 看界面"; echo "=== END REPORT ==="
  echo "=== TASK-AUTO REPORT ==="; echo 'TEST_CMD: bash a.sh'; echo "VERIFY_MACHINE: x"; echo "VERIFY_HUMAN: —"; echo "=== END REPORT ==="; } > "$tmp/two"
eq "多块取最后一块" "RULE_C yes" "$(line RULE_C "$(bash "$sk/verify_split.sh" "$tmp/two")")"
echo "没有报告" > "$tmp/none"
bash "$sk/verify_split.sh" "$tmp/none" >/dev/null 2>&1; eq "没有报告块退出 2" "2" "$?"

# ---- 8b. 同一步里重跑 TEST_CMD 之外还有人要看的：保留人看的部分，只去掉命令
out="$(report 'x' '跑 `bash tests/run.sh tests` 后打开 /task-dash 看按钮颜色是否变蓝')"
eq "命令 + 人工判断同一步：保留" "HUMAN 1" "$(line HUMAN "$out")"
eq "命令 + 人工判断同一步：RULE_C no" "RULE_C no" "$(line RULE_C "$out")"
eq "命令 + 人工判断同一步：只去掉命令" "HOWTO 打开 /task-dash 看按钮颜色是否变蓝" "$(line HOWTO "$out")"
out="$(report 'x' '跑 `bash tests/run.sh tests` 并核对输出第 3 行文案')"
eq "命令 + 核对文案：保留" "HOWTO 核对输出第 3 行文案" "$(line HOWTO "$out")"
out="$(report 'x' '跑 `bash tests/run.sh tests` 看 62 项全部通过 -> 看界面')"
eq "ASCII 箭头也切步骤" "HOWTO 看界面" "$(line HOWTO "$out")"
out="$(report 'x' '跑 `echo a→b` 看输出')"
eq "反引号里的 → 不切" "HOWTO 跑 \`echo a→b\` 看输出" "$(line HOWTO "$out")"

# ---- 8c. 多行写法：续行算内容，不能当成空值放过
f="$tmp/multi"
{ echo "=== TASK-AUTO REPORT ==="; echo 'TEST_CMD: bash a.sh'; echo "ASSUMPTIONS:"; echo "- [行为] 默认值改 30"
  echo "VERIFY_MACHINE: a.sh 覆盖解析"; echo "VERIFY_HUMAN:"; echo "1. 打开面板看颜色"; echo "2. 核对文案"; echo "DERIVED: —"; echo "=== END REPORT ==="; } > "$f"
out="$(bash "$sk/verify_split.sh" "$f")"
eq "多行 ASSUMPTIONS 读到续行" "ASSUME BEHAVIOR 1" "$(line ASSUME "$out")"
eq "多行 VERIFY_HUMAN 读到续行" "HOWTO 打开面板看颜色 → 核对文案" "$(line HOWTO "$out")"
eq "多行写法：RULE_C no" "RULE_C no" "$(line RULE_C "$out")"
{ echo "=== TASK-AUTO REPORT ==="; echo 'TEST_CMD: bash a.sh'; echo "ASSUMPTIONS:"; echo "VERIFY_MACHINE: a.sh 覆盖解析"; echo "VERIFY_HUMAN:"; echo "=== END REPORT ==="; } > "$f"
out="$(bash "$sk/verify_split.sh" "$f")"
eq "空值的 ASSUMPTIONS 不算无" "ASSUME BEHAVIOR 1" "$(line ASSUME "$out")"
eq "空值的 VERIFY_HUMAN 不算无" "HUMAN 1" "$(line HUMAN "$out")"

# ---- 8d. 逗号里藏的 [行为] 也挡
out="$(report 'x' '—' '' '[实现] 放新文件，[行为] 默认值改 30')"
eq "逗号连写的 [行为]" "ASSUME BEHAVIOR 1" "$(line ASSUME "$out")"

# ---- 8e. VERIFY_MACHINE 里的文件名 / 函数名不算命令；HOWTO 按表格格式转义
out="$(report '`tests/verify_split_test.sh` 第 6 组覆盖，`norm()` 覆盖空白' '—')"
eq "文件名函数名不算命令：RULE_C yes" "RULE_C yes" "$(line RULE_C "$out")"
out="$(report '另跑 `cd web; npm test | tail -3`' '—')"
eq "HOWTO：命令里的 ; 原样保留（面板不切反引号里的），| 照样转义" "HOWTO 跑 \`cd web; npm test \\| tail -3\`" "$(line HOWTO "$out")"
out="$(report 'x' '运行 `python3 -c "import a; a.go()"` 看输出；再核对文案 · 措辞')"
eq "HOWTO：反引号外的 ; ； · 换逗号，反引号里的不动" "HOWTO 运行 \`python3 -c \"import a; a.go()\"\` 看输出，再核对文案，措辞" "$(line HOWTO "$out")"
out="$(report 'x' '跑 `x；y 看结果；核对文案')"
eq "HOWTO：没闭合的反引号去掉、不保护后面的分隔符（不往 backlog 写落单的反引号）" "HOWTO 跑 x，y 看结果，核对文案" "$(line HOWTO "$out")"
f="$tmp/pipe"
{ echo "=== TASK-AUTO REPORT ==="; echo 'TEST_CMD: bash t.sh | cat'; echo "VERIFY_MACHINE: x"; echo 'VERIFY_HUMAN: 跑 `bash t.sh \| cat` 看通过'; echo "=== END REPORT ==="; } > "$f"
eq "TEST_CMD 含 | 时 \\| 写法也认得" "RULE_C yes" "$(line RULE_C "$(bash "$sk/verify_split.sh" "$f")")"

# ---- 8f. 给了任务 ID 和口令：对不上退出 2
f="$tmp/report"; report 'x' '—' >/dev/null
bash "$sk/verify_split.sh" "$f" T-001 abcd1234 >/dev/null 2>&1; eq "TASK / NONCE 一致" "0" "$?"
bash "$sk/verify_split.sh" "$f" T-002 abcd1234 >/dev/null 2>&1; eq "TASK 对不上退出 2" "2" "$?"
bash "$sk/verify_split.sh" "$f" T-001 ffff0000 >/dev/null 2>&1; eq "NONCE 对不上退出 2" "2" "$?"

# ---- 9. accept_checks.sh 的 UI 行（临时项目）
repo="$tmp/repo"; mkdir -p "$repo/.claude/auto" "$repo/src" "$repo/tests"
cd "$repo" || exit 1
git init -q . && git config user.email t@t && git config user.name t
printf '# 任务待办池\n' > .claude/backlog.md
echo 'echo hi' > src/run.sh
git add .claude/backlog.md src/run.sh && git commit -qm init
start="$(git rev-parse HEAD)"
cur() { printf 'task=T-001\nstart_sha=%s\ndirty=\n' "$start" > .claude/auto/current; }
ac() { cur; bash "$sk/accept_checks.sh" .claude/auto/current '—' 2>&1; }
echo 'echo hello' > src/run.sh; echo 'x' > tests/run_test.sh
git add src/run.sh tests/run_test.sh && git commit -qm 'feat: T-001 脚本'
eq "只改脚本与测试：UI no" "UI no" "$(line UI "$(ac)")"
echo 'it()' > src/pane.test.tsx; git add src/pane.test.tsx && git commit -qm 'test: T-001 界面测试'
eq "界面测试文件不算：UI no" "UI no" "$(line UI "$(ac)")"
mkdir -p src/i18n; echo 'hi' > src/i18n/zh.json; git add src/i18n/zh.json && git commit -qm 'feat: T-001 文案'
eq "改了 i18n 目录：UI yes" "UI yes" "$(line UI "$(ac)")"
git rm -q src/i18n/zh.json && git commit -qm 'chore: T-001 撤文案'
eq "撤掉后：UI no" "UI no" "$(line UI "$(ac)")"
echo '<div/>' > src/Pane.tsx; git add src/Pane.tsx && git commit -qm 'feat: T-001 界面'
eq "改了 .tsx：UI yes" "UI yes" "$(line UI "$(ac)")"

echo
if (( fails )); then echo "$fails 项失败"; exit 1; fi
echo "全部通过"
