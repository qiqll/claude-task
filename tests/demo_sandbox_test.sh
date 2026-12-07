#!/usr/bin/env bash
# docs/promo/demo 的录制工具自测（不依赖真实 Claude 会话的部分）：
#   make-sandbox.sh 生成的沙盒文件齐全、在 demo 分支、工作区干净、沙盒自带测试通过、运行目录被忽略、待办池能被面板解析；
#   用户全局 git 配置（签名 / hooks）不干扰；--seed 预录两条待开始任务；拒绝覆盖非空目录 / 缺参数；
#   record.sh 缺依赖时报错退出、用假 vhs 跑通主流程（-o / 拒绝覆盖 / 清理沙盒 / --keep）；demo.tape 含关键步骤，等待正则对得上面板真实提示。
#   用法：bash tests/demo_sandbox_test.sh（在仓库任意位置运行，需要 git、python3；有 bun 时校验面板解析，有 vhs 时校验 tape 语法）
set -uo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
demo="$repo/docs/promo/demo"
# 不受外层 git 环境与用户配置影响（hook / rebase exec 里继承的 GIT_DIR、全局 hooksPath、模板 hooks、签名）
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_COMMON_DIR
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }
check() {  # $1=说明，其余是要成功的命令
  local d="$1"; shift
  if "$@" >/dev/null 2>&1; then ok "$d"; else bad "$d"; fi
}
check_fails() {
  local d="$1"; shift
  if "$@" >/dev/null 2>&1; then bad "${d}（应失败却成功了）"; else ok "$d"; fi
}

# ---- 空待办池沙盒
sb="$tmp/plain"
check "生成沙盒" bash "$demo/make-sandbox.sh" "$sb"
for f in textkit/__init__.py tests/test_textkit.py CLAUDE.md README.md .gitignore .claude/backlog.md .claude/dev-plan.md .claude/dev-progress.md; do
  check "沙盒有 $f" test -s "$sb/$f"
done
check "沙盒在 demo 分支（/task:loop 不在 main 上跑）" test "$(git -C "$sb" branch --show-current)" = demo
check "沙盒工作区干净" test -z "$(git -C "$sb" status --porcelain)"
check ".claude/auto 被忽略" git -C "$sb" check-ignore -q .claude/auto/x
check ".claude/inbox 被忽略" git -C "$sb" check-ignore -q .claude/inbox/x
check "沙盒自带测试通过" bash -c "cd '$sb' && PYTHONDONTWRITEBYTECODE=1 python3 -m unittest discover -s tests -q"
check "backlog 有待决策章节" grep -q '^## 待决策' "$sb/.claude/backlog.md"
check "dev-plan 日期已替换" bash -c "! grep -q 'YYYY-MM-DD' '$sb/.claude/dev-plan.md'"
check "dev-progress 月份已替换" grep -q "^## $(date +%Y-%m)\$" "$sb/.claude/dev-progress.md"
check "CLAUDE.md 写了测试口径" grep -q 'python3 -m unittest discover -s tests -q' "$sb/CLAUDE.md"
check "空待办池没有任务行" bash -c "! grep -qE '^\| T-[0-9]+ \|' '$sb/.claude/backlog.md'"

# ---- 用户全局 git 配置开了签名、全局 hooks 会拒绝提交时也能生成
mkdir -p "$tmp/hooks"; printf '#!/bin/sh\nexit 1\n' > "$tmp/hooks/pre-commit"; chmod +x "$tmp/hooks/pre-commit"
printf '[commit]\n\tgpgsign = true\n[core]\n\thooksPath = %s\n[gpg]\n\tprogram = /nonexistent-gpg\n' "$tmp/hooks" > "$tmp/gitconfig"
check "全局 git 配置不干扰沙盒生成" env GIT_CONFIG_GLOBAL="$tmp/gitconfig" bash "$demo/make-sandbox.sh" "$tmp/hostile"

# ---- --seed
ss="$tmp/seed"
check "生成 --seed 沙盒" bash "$demo/make-sandbox.sh" --seed "$ss"
check "--seed 录入 T-001 待开始" grep -qE '^\| T-001 \|.*\| 待开始 \|' "$ss/.claude/backlog.md"
check "--seed 录入 T-002 待开始" grep -qE '^\| T-002 \|.*\| 待开始 \|' "$ss/.claude/backlog.md"
check "--seed 下一个可用 ID 改为 T-003" grep -q '下一个可用 ID：\*\*T-003\*\*' "$ss/.claude/backlog.md"
check "--seed 沙盒工作区干净" test -z "$(git -C "$ss" status --porcelain)"

if command -v bun >/dev/null 2>&1; then
  cat > "$tmp/parse.ts" <<EOF
import { readFileSync } from 'node:fs'
import { parseBacklog } from '$repo/plugins/task/hooks/data.ts'
const plain = parseBacklog(readFileSync('$sb/.claude/backlog.md', 'utf8'))
const seed = parseBacklog(readFileSync('$ss/.claude/backlog.md', 'utf8'))
const ids = seed.tasks.map(t => t.id + ':' + t.status + ':' + t.priority).join(',')
if (plain.tasks.length !== 0 || ids !== 'T-001:待开始:P2,T-002:待开始:P2') { console.error(plain.tasks.length, ids); process.exit(1) }
EOF
  check "面板解析：空池 0 条、--seed 两条 P2 待开始" bun "$tmp/parse.ts"
else
  echo "skip 面板解析（没装 bun）"
fi

# ---- 拒绝覆盖 / 参数错误
mkdir -p "$tmp/busy"; echo keep > "$tmp/busy/f"
check_fails "拒绝非空目录" bash "$demo/make-sandbox.sh" "$tmp/busy"
check "非空目录原样保留" test "$(cat "$tmp/busy/f")" = keep
check_fails "缺目录参数报错" bash "$demo/make-sandbox.sh"
check_fails "未知参数报错" bash "$demo/make-sandbox.sh" --nope "$tmp/x"
mkdir -p "$tmp/empty"
check "接受已存在的空目录" bash "$demo/make-sandbox.sh" "$tmp/empty"

# ---- record.sh
VHS="$tmp/no-such-vhs" bash "$demo/record.sh" --check >"$tmp/rec.log" 2>&1; rc=$?
check "record.sh 缺 vhs 退出码 2" test "$rc" -eq 2
check "record.sh 报出缺的是 vhs" grep -q "缺少依赖:.*no-such-vhs" "$tmp/rec.log"
check_fails "record.sh 未知参数报错" bash "$demo/record.sh" --nope

# ---- record.sh 主流程：PATH 里放假的 vhs（validate 直接过，录制时在当前目录写 demo.gif）和假的 claude
mkdir -p "$tmp/bin" "$tmp/rt"
printf '#!/usr/bin/env bash\n[[ "$1" == validate ]] && exit 0\nprintf GIF89a > demo.gif\n' > "$tmp/bin/vhs"
printf '#!/usr/bin/env bash\nexit 0\n' > "$tmp/bin/claude"
chmod +x "$tmp/bin/vhs" "$tmp/bin/claude"
rec() { PATH="$tmp/bin:$PATH" TMPDIR="$tmp/rt" bash "$demo/record.sh" "$@"; }
check "record.sh --check 依赖齐全时通过" rec --check
check "record.sh 录制产出 GIF" rec -o "$tmp/out/demo.gif"
check "GIF 挪到 -o 指定路径" test -s "$tmp/out/demo.gif"
check "录完删掉临时沙盒" test -z "$(ls -A "$tmp/rt")"
check_fails "输出已存在时拒绝覆盖" rec -o "$tmp/out/demo.gif"
check "拒绝时原文件不变" test "$(cat "$tmp/out/demo.gif")" = GIF89a
check "相对 -o 按当前目录解析" bash -c "cd '$tmp/out' && PATH='$tmp/bin:$PATH' TMPDIR='$tmp/rt' bash '$demo/record.sh' -o rel.gif && test -s rel.gif"
check "--keep 保留沙盒" rec --keep -o "$tmp/out/keep.gif"
check "--keep 的沙盒是生成的 textkit 项目" test -f "$(ls -d "$tmp"/rt/claude-task-demo.*/textkit 2>/dev/null | head -n 1)/.claude/backlog.md"

# ---- demo.tape
tape="$demo/demo.tape"
for pat in '^Output demo\.gif$' '^Require claude$' 'claude --plugin-dir "\$TASK_PLUGIN_DIR"' '^Type "/task-dash"$' '^Type "/task:add ' '^Type "/task:loop '; do
  check "demo.tape 含 /$pat/" grep -qE -- "$pat" "$tape"
done
check "demo.tape 打字内容只用 ASCII（vhs 模拟按键）" bash -c "! grep -E '^Type ' '$tape' | LC_ALL=C grep -q '[^ -~]'"
if command -v bun >/dev/null 2>&1; then
  # 用面板真实的提示文字（i18n.ts 的 toast）校验 tape 的等待正则：该命中的命中，筛选栏常驻字样和聊天里的同样字样不命中
  cat > "$tmp/waits.ts" <<TS
import { readFileSync } from 'node:fs'
import { STRINGS } from '$repo/plugins/task/hooks/i18n.ts'
const waits = readFileSync('$tape', 'utf8').split('\n').filter(l => l.startsWith('Wait+Screen')).map(l => new RegExp(l.replace(/^\S+\s+\//, '').replace(/\/\s*$/, '')))
const toast = (lang: 'zh' | 'en', id: string, kind: 'new' | 'move', status: string) => STRINGS[lang].toast({ id, kind, status, title: 'demo task' })
const want: [string, string[]][] = [
  ['T-001 (added', [toast('en', 'T-001', 'new', '待开始'), toast('zh', 'T-001', 'new', '待开始')]],
  ['T-002 (added', [toast('en', 'T-002', 'new', '待开始'), toast('zh', 'T-002', 'new', '待开始')]],
  ['(In progress', [toast('en', 'T-001', 'move', '进行中'), toast('zh', 'T-002', 'move', '进行中')]],
  ['(To verify', [toast('en', 'T-002', 'move', '待验证'), toast('zh', 'T-001', 'move', '待验证')]],
]
let bad = 0
for (const [key, lines] of want) {
  const re = waits.find(r => r.source.includes(key))
  if (!re) { console.error('tape 里没有等待', key); bad++; continue }
  for (const line of lines) if (!re.test(line)) { console.error(re.source, '不命中', line); bad++ }
  for (const noise of ['Active  To do  To verify  Decision', 'T-001 → To verify', 'T-001 → 待验证', '/task:add T-001 T-002'])
    if (re.test(noise)) { console.error(re.source, '误命中', noise); bad++ }
}
process.exit(bad ? 1 : 0)
TS
  check "demo.tape 等待正则命中面板真实提示、不误命中" bun "$tmp/waits.ts"
else
  echo "skip 等待正则校验（没装 bun）"
fi
check "demo.tape 的 Show/Hide 成对出现在等待前后" python3 - "$tape" <<'EOF'
import sys
hidden = False
for line in open(sys.argv[1], encoding='utf-8'):
    w = line.split()
    if not w: continue
    if w[0] == 'Hide': hidden = True
    elif w[0] == 'Show': hidden = False
    elif w[0].startswith('Wait') and not hidden: sys.exit(f'可见状态下等待: {line.strip()}')
EOF
if command -v vhs >/dev/null 2>&1; then
  check "vhs validate demo.tape" vhs validate "$tape"
else
  echo "skip vhs validate（没装 vhs）"
fi

[[ $fails -eq 0 ]] && echo "all passed" || { echo "$fails failed"; exit 1; }
