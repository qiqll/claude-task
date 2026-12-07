#!/usr/bin/env bash
# record.sh —— 一条命令录出 claude-task 演示 GIF：生成临时沙盒 → 在沙盒里用 vhs 跑 demo.tape（真实 Claude 会话）→ GIF 挪到目标路径。
#   用法：record.sh [-o <输出.gif>] [--keep] [--check]
#     -o       输出路径（默认仓库的 docs/assets/demo.gif；已存在则拒绝，先自己挪走）
#     --keep   录完保留沙盒目录（默认删掉），方便看 worker 实际做了什么
#     --check  只检查依赖和 tape 语法，不录
#   需要：vhs（v0.8+，brew install vhs）、claude（已登录）、git、python3；可选 gifsicle 压缩体积。
#   录制会真实调用 Claude（/task:add 两次 + /task:loop 交付第一个小任务），通常 10–30 分钟，消耗对应额度。
set -euo pipefail

usage() { sed -n '2,8p' "$0" | sed 's/^# \{0,1\}//'; exit "${1:-0}"; }

here="$(cd "$(dirname "$0")" && pwd)"
repo="$(cd "$here/../../.." && pwd)"
out="$repo/docs/assets/demo.gif"; keep=0; check=0
VHS="${VHS:-vhs}"
MAX_BYTES=$((5 * 1024 * 1024))

while [[ $# -gt 0 ]]; do
  case "$1" in
    -o) [[ $# -ge 2 && -n "$2" ]] || { echo "-o 需要参数" >&2; exit 1; }; out="$2"; shift 2 ;;
    --keep) keep=1; shift ;;
    --check) check=1; shift ;;
    -h|--help) usage 0 ;;
    *) echo "未知参数: $1" >&2; usage 1 >&2 ;;
  esac
done

missing=""
for bin in "$VHS" claude git python3; do
  command -v "$bin" >/dev/null 2>&1 || missing="$missing $bin"
done
if [[ -n "$missing" ]]; then
  echo "缺少依赖:${missing}（vhs: brew install vhs；claude: https://claude.com/claude-code）" >&2
  exit 2
fi
"$VHS" validate "$here/demo.tape" >/dev/null || { echo "demo.tape 语法检查失败" >&2; exit 1; }
command -v gifsicle >/dev/null 2>&1 || echo "提示：没装 gifsicle（brew install gifsicle），超过 5MB 时没法自动压缩" >&2
if [[ $check -eq 1 ]]; then echo "依赖齐全，demo.tape 语法通过"; exit 0; fi

[[ "$out" == /* ]] || out="$PWD/$out"
[[ -e "$out" ]] && { echo "输出文件已存在，拒绝覆盖: $out" >&2; exit 1; }
mkdir -p "$(dirname "$out")"

sandbox="$(mktemp -d "${TMPDIR:-/tmp}/claude-task-demo.XXXXXX")/textkit"
cleanup() {
  if [[ $keep -eq 1 ]]; then echo "沙盒保留在: $sandbox"; else rm -rf "$(dirname "$sandbox")"; fi
}
trap cleanup EXIT

bash "$here/make-sandbox.sh" "$sandbox"
export TASK_PLUGIN_DIR="$repo/plugins/task"
echo "开始录制（真实 Claude 会话，耐心等；中途 Ctrl+C 放弃）…"
(cd "$sandbox" && "$VHS" "$here/demo.tape")

gif="$sandbox/demo.gif"
[[ -s "$gif" ]] || { echo "vhs 没有产出 GIF: $gif" >&2; exit 1; }
size=$(wc -c < "$gif" | tr -d ' ')
if (( size > MAX_BYTES )) && command -v gifsicle >/dev/null 2>&1; then
  gifsicle -O3 --lossy=80 --colors 128 "$gif" -o "$gif.min" && mv "$gif.min" "$gif"
  size=$(wc -c < "$gif" | tr -d ' ')
fi
mv -n "$gif" "$out"
[[ -e "$gif" ]] && { echo "录制期间 $out 被别人生成了，没有覆盖；GIF 在 $gif（加 --keep 才会保留）" >&2; exit 1; }
echo "已生成: ${out}（$((size / 1024)) KB）"
(( size <= MAX_BYTES )) || echo "⚠ 超过 5MB：调小 demo.tape 的 Width/Height/FontSize，或装 gifsicle 后重录" >&2
