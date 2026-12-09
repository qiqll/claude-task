#!/usr/bin/env bash
# auto_accept.sh：VERIFY §2 自动验收的机器判定。公共条件任一不满足 → AUTO no <原因>；满足后按 a / b / c 顺序判。
#   用法：bash tests/auto_accept_test.sh（在仓库任意位置运行）
set -uo pipefail

aa="$(cd "$(dirname "$0")/.." && pwd)/plugins/task/skills/loop/auto_accept.sh"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
eq() {  # $1=说明 $2=期望 $3=实际
  if [[ "$3" == "$2" ]]; then echo "ok   $1"; else echo "FAIL $1：期望「$2」，实际「$3」"; fails=$((fails + 1)); fi
}
cd "$tmp" || exit 1
mkdir -p .claude/auto

CHECKS_OK=$'ATTRIB OK 2\nSCOPE OK\nDEF OK\nLEFTOVER NONE\nWEAKEN OK\nRISK NONE\nONLY_TESTS no\nREDGREEN no\nUI no'
# $1=checks 内容 $2=def 的「验收方式」 $3=def 的「验收」 $4=优先级 $5=报告 ASSUMPTIONS $6=报告 VERIFY_HUMAN $7=DERIVED 行 $8=ACCEPTANCE 来源 $9=外部验证/默认通过附加行
setup() {
  printf '%s\n' "$1" > .claude/auto/checks
  printf '优先级=%s\n任务=t\n验收=%s\n验收方式=%s\n%s\n' "$4" "$3" "$2" "${9:-$'外部验证=\n默认通过='}" > .claude/auto/def
  cat > .claude/auto/report <<R
=== TASK-AUTO REPORT ===
NONCE: ab12
RESULT: DONE
TASK: T-001
TEST_CMD: bash tests/run.sh tests
ACCEPTANCE: ${3#验收：}（来源：$8）
ASSUMPTIONS: $5
VERIFY_MACHINE: TEST_CMD 覆盖了全部验收检查
VERIFY_HUMAN: $6
DERIVED:
$7
GATE: code-reviewer 无发现；已修 —；未复现 —；跳过 —
BRIEF:
做完了
=== END REPORT ===
R
  printf 'task=T-001\nnonce=ab12\ndef_hash=%s\n' "$(shasum -a 256 < .claude/auto/def | cut -c1-16)" > .claude/auto/current
}
run() { bash "$aa" .claude/auto/checks "VERDICT: ${1:-PASS}" ${2:-}; }
base() { setup "$CHECKS_OK" "" "验收：跑 \`x\` 全过" P2 "—" "—" "—" backlog; }

base; eq "规则 c：机器可验全过、没有需人判断项" "AUTO c" "$(run)"
setup "${CHECKS_OK/ONLY_TESTS no/ONLY_TESTS yes}" "" "验收：x" P0 "—" "看界面" "—" backlog
eq "规则 a：只动测试（P0、有需人项也免）" "AUTO a" "$(run)"
setup "${CHECKS_OK/UI no/UI yes}" "验收方式：自动（AI 判定，可改）" "验收：跑 \`x\` 全过" P3 "—" "看界面" "—" backlog
eq "规则 b：录入时标了免验、需求方给的验收" "AUTO b" "$(run)"
setup "${CHECKS_OK/UI no/UI yes}" "验收方式：自动（AI 判定，可改）" "验收：跑 \`x\` 全过（AI 拟，可改）" P3 "—" "看界面" "—" backlog
eq "规则 b 不认 AI 拟的验收，规则 c 又挡在需人项和界面上" "AUTO no 有需人判断项、改了界面 / 文案文件" "$(run)"
setup "$CHECKS_OK" "" "验收：跑 \`x\` 全过（AI 拟，可改）" P1 "—" "—" "—" backlog
eq "规则 c 不要求验收是需求方给的" "AUTO c" "$(run)"

base; eq "PASS_PREEXISTING 不免验" "AUTO no 测试结论 PASS_PREEXISTING（须为 PASS）" "$(run 'PASS_PREEXISTING 1')"
base; eq "本轮挂了待决策" "AUTO no 本轮挂了待决策" "$(run PASS --decision-added)"
setup "${CHECKS_OK/WEAKEN OK/WEAKEN WARN 1}" "" "验收：x" P2 "—" "—" "—" backlog
eq "测试有改动（WARN 也不行）" "AUTO no 测试有改动" "$(run)"
setup "${CHECKS_OK/RISK NONE/RISK 1}" "" "验收：x" P2 "—" "—" "—" backlog
eq "高风险区域" "AUTO no 高风险区域改动" "$(run)"
setup "${CHECKS_OK/DEF OK/DEF DRIFT}" "" "验收：x" P2 "—" "—" "—" backlog
eq "定义被改" "AUTO no 任务定义被改动" "$(run)"
setup "$CHECKS_OK" "" "验收：x" P2 "[实现] 放 a.py；[行为] 缺省 3" "确认取舍：缺省 3" "—" backlog
eq "[行为] 假设挡全部规则" "AUTO no 有影响行为的取舍（[行为] 假设）" "$(run)"
setup "$CHECKS_OK" "" "验收：x" P2 "[实现] 放 a.py" "—" "—" backlog
eq "[实现] 假设不挡" "AUTO c" "$(run)"
setup "$CHECKS_OK" "" "验收：x" P2 "—" "—" "- [P2] 修 y | 涉及文件 a | 来源 review H1 | 级别 High | 审查原文 …" backlog
eq "遗留未修 High" "AUTO no 遗留未修 High/Critical" "$(run)"
setup "$CHECKS_OK" "" "验收：x" P2 "—" "—" "- [P2] 修 y | 涉及文件 a | 来源 review M1 | 级别 一般 | 审查原文 —" backlog
eq "一般级别的衍生不挡" "AUTO c" "$(run)"
setup "$CHECKS_OK" "" "验收：x" P2 "—" "—" "—" backlog $'外部验证=外部验证：看 staging\n默认通过=默认通过：否'
eq "外部验证" "AUTO no 有外部验证" "$(run)"
setup "$CHECKS_OK" "" "验收：x" P0 "—" "—" "—" backlog
eq "规则 c 不收 P0" "AUTO no P0 由人收口" "$(run)"
setup "$CHECKS_OK" "" "验收：x" P2 "—" "—" "—" backlog $'外部验证=\n默认通过=默认通过：否'
eq "默认通过：否 挡规则 c" "AUTO no 默认通过：否" "$(run)"
base; sed -i.bak 's/^ACCEPTANCE: .*/ACCEPTANCE: 换了个说法（来源：AI 拟定）/' .claude/auto/report
eq "worker 换了验收标准" "AUTO no 验收标准与任务行不一致" "$(run)"
base; sed -i.bak 's/^VERIFY_HUMAN: .*/VERIFY_HUMAN: 打开面板看颜色/' .claude/auto/report
eq "有需人判断项" "AUTO no 有需人判断项" "$(run)"
base; rm .claude/auto/def
eq "没有冻结定义：不免验" "AUTO no 冻结的任务定义缺失或对不上" "$(run | sed 's/、.*//')"

# ---- 宁严勿宽（review 修复）
for w in '- [P2] 修 y | 级别：High' '- [P2] 修 y | 级别 high' $'- [P2] 修 y | 级别 安全\n  CRITICAL'; do
  setup "$CHECKS_OK" "" "验收：x" P2 "—" "—" "$w" backlog
  eq "DERIVED 的 High/Critical 各种写法：$(printf '%s' "$w" | head -1)" "AUTO no 遗留未修 High/Critical" "$(run)"
done
base; sed -i.bak 's/^DERIVED:$/DERIVED: - [P2] 修 y | 级别 Critical/' .claude/auto/report
eq "DERIVED 写在同一行" "AUTO no 遗留未修 High/Critical" "$(run)"
base; sed -i.bak 's/未复现 —/未复现 H1 并发场景跑不出/' .claude/auto/report
eq "审查发现未复现" "AUTO no 审查发现未复现未修" "$(run)"
base; sed -i.bak 's/^NONCE: ab12/NONCE: zz99/' .claude/auto/report
eq "报告口令对不上：按有 [行为] 假设、需人判断处理" "AUTO no 有影响行为的取舍（[行为] 假设）" "$(run)"
base; { printf '=== TASK-AUTO REPORT ===\nNONCE: ab12\nTASK: T-001\nDERIVED: —\n=== END REPORT ===\n'; cat .claude/auto/report; } > r && mv r .claude/auto/report
sed -i.bak 's/^DERIVED:$/DERIVED: - [P2] 修 y | 级别 Critical/' .claude/auto/report
eq "多个报告块只认最后一块" "AUTO no 遗留未修 High/Critical" "$(run)"
setup "${CHECKS_OK/UI no/UI yes}" "验收方式：非自动" "验收：跑 \`x\` 全过" P3 "—" "看界面" "—" backlog
eq "「非自动」不算规则 b" "AUTO no 有需人判断项、改了界面 / 文案文件" "$(run)"
base; echo "优先级=P0" >> .claude/auto/def
eq "冻结定义指纹对不上：不免验" "AUTO no 冻结的任务定义缺失或对不上" "$(run)"
setup "$CHECKS_OK" "" "验收：" P2 "—" "—" "—" backlog
eq "空验收标准不算一致" "AUTO no 验收标准与任务行不一致" "$(run)"

bash "$aa" nope 'VERDICT: PASS' >/dev/null 2>&1; eq "用法错误退出码 2" 2 "$?"

(( fails == 0 )) && echo "全部通过" || { echo "失败 $fails 项"; exit 1; }
