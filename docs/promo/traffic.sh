#!/usr/bin/env bash
# 存档 GitHub Traffic 与 star 等计数（见 LAUNCH.md 第 7 节）。GitHub 的 views / clones / referrers / paths 只保留最近 14 天，
# 至少每 14 天跑一次（建议每周一），否则中间那几天的数据就永久丢了。
#   写入 <out>/snapshots/<UTC 日期>/*.json（原始返回）、<out>/views.csv 和 clones.csv（按天合并，跨 14 天累积）、
#   <out>/summary.csv（每次运行一行）、<out>/weekly.md（周记录表，自动追加一行，「本周发了哪些渠道」等列手填）。
# 用法：docs/promo/traffic.sh [--repo owner/name] [--out 目录]
#   默认 --repo qiqll/claude-task，--out <仓库根>/docs/promo/traffic。需要 gh 已登录、对仓库有 push 权限（Traffic API 的要求）。
set -euo pipefail

repo=qiqll/claude-task
out="$(cd "$(dirname "$0")/../.." && pwd)/docs/promo/traffic"
gh="${GH:-gh}"  # 测试里换成假 gh
while [ $# -gt 0 ]; do
  case "$1" in
    --repo) repo="${2:?--repo 需要 owner/name}"; shift 2 ;;
    --out) out="${2:?--out 需要目录}"; shift 2 ;;
    -h|--help) sed -n '2,7p' "$0"; exit 0 ;;
    *) echo "未知参数：$1（用 --help 看用法）" >&2; exit 2 ;;
  esac
done

today="$(date -u +%F)"
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
# 任何一个接口失败（没登录 / 没 push 权限 / 断网）就整体退出，什么都不写
for ep in views clones popular/referrers popular/paths; do
  "$gh" api "repos/$repo/traffic/$ep" > "$tmp/${ep#popular/}.json"
done
"$gh" api "repos/$repo" > "$tmp/repo.json"

# 先把原始数据落盘（.new），合并失败时快照还在，可以照着重放；成功后才替换当天的旧快照
mkdir -p "$out/snapshots"
snap="$out/snapshots/$today.new"
rm -rf "$snap"
mv "$tmp" "$snap"
trap - EXIT
python3 -I - "$out" "$snap" "$today" <<'EOF'
import csv, io, json, os, sys

out, snap, today = sys.argv[1:4]
load = lambda name: json.load(open(os.path.join(snap, name + ".json"), encoding="utf-8"))
views, clones, refs, repo = load("views"), load("clones"), load("referrers"), load("repo")
pending = {}  # 文件名 → 新内容；全部算完再写，算到一半出错不会动已有文件

def read_csv(name):
    path = os.path.join(out, name)
    if not os.path.exists(path):
        return []
    with open(path, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))

def to_csv(fields, rows):
    buf = io.StringIO()
    w = csv.DictWriter(buf, fields, extrasaction="ignore", lineterminator="\n")
    w.writeheader()
    w.writerows(rows)
    return buf.getvalue()

def merge_daily(name, data, key):
    """按 UTC 日期合并。同一天取较大的数：当天没过完、或窗口最早那天不完整时，接口返回的数只会偏小。"""
    rows = {r["date"]: {k: int(r[k]) for k in ("count", "uniques")} for r in read_csv(name)}
    for d in data.get(key, []):
        old = rows.get(d["timestamp"][:10], {"count": 0, "uniques": 0})
        rows[d["timestamp"][:10]] = {k: max(old[k], d[k]) for k in ("count", "uniques")}
    pending[name] = to_csv(["date", "count", "uniques"], ({"date": k, **rows[k]} for k in sorted(rows)))

merge_daily("views.csv", views, "views")
merge_daily("clones.csv", clones, "clones")

top = "；".join(f"{r['referrer']} {r['count']}/{r['uniques']}" for r in refs[:5]) or "—"
summary = {
    "date": today, "stars": repo["stargazers_count"], "forks": repo["forks_count"],
    "watchers": repo["subscribers_count"],
    "views_14d": views["count"], "views_uniques_14d": views["uniques"],
    "clones_14d": clones["count"], "clones_uniques_14d": clones["uniques"], "top_referrers": top,
}
rows = [r for r in read_csv("summary.csv") if r["date"] != today] + [summary]
pending["summary.csv"] = to_csv(list(summary), sorted(rows, key=lambda r: r["date"]))

# 周记录表：表头与 LAUNCH.md §7.3 一致（tests/launch_schedule_test.sh 比对）
HEADER = ("| 日期（UTC） | Star | Fork | Watch | 14 天访问（独立） | 14 天 clone（独立） | 主要来源（次数/独立） "
          "| 本周发了哪些渠道 | 评论 / issue / 反馈 | 备注 |")
row = (f"| {today} | {repo['stargazers_count']} | {repo['forks_count']} | {repo['subscribers_count']} "
       f"| {views['count']}（{views['uniques']}） | {clones['count']}（{clones['uniques']}） | {top} |  |  |  |")
path = os.path.join(out, "weekly.md")
if os.path.exists(path):
    weekly = open(path, encoding="utf-8").read()
else:
    weekly = ("# 推广数据周记录\n\n由 `docs/promo/traffic.sh` 追加，后三列手填。口径见 LAUNCH.md §7.3。\n\n"
              + HEADER + "\n|" + "---|" * (HEADER.count("|") - 1) + "\n")
if any(l.startswith(f"| {today} |") for l in weekly.splitlines()):
    print(f"weekly.md 已有 {today} 这一行，没有重复追加（summary.csv 已更新为最新数字）")
else:
    pending["weekly.md"] = weekly + ("" if weekly.endswith("\n") else "\n") + row + "\n"

for name, text in pending.items():  # 逐个文件原子替换
    path = os.path.join(out, name)
    with open(path + ".tmp", "w", encoding="utf-8", newline="") as f:
        f.write(text)
    os.replace(path + ".tmp", path)
print(row)
EOF

rm -rf "$out/snapshots/$today"
mv "$snap" "$out/snapshots/$today"
echo "已存档到 ${out}（快照 snapshots/${today}）"
