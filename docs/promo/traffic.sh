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
# 任何一个接口失败（没登录 / 没 push 权限 / 断网）就整体退出，不留半份快照
for ep in views clones popular/referrers popular/paths; do
  "$gh" api "repos/$repo/traffic/$ep" > "$tmp/${ep#popular/}.json"
done
"$gh" api "repos/$repo" > "$tmp/repo.json"

mkdir -p "$out/snapshots"
python3 -I - "$out" "$tmp" "$today" <<'EOF'
import csv, json, os, sys

out, snap, today = sys.argv[1:4]
load = lambda name: json.load(open(os.path.join(snap, name + ".json"), encoding="utf-8"))
views, clones, refs, repo = load("views"), load("clones"), load("referrers"), load("repo")

def merge_daily(name, data, key):
    """按 UTC 日期合并；同一天以新数据为准（上次存档时当天可能还没过完）。"""
    path = os.path.join(out, name + ".csv")
    rows = {}
    if os.path.exists(path):
        with open(path, newline="", encoding="utf-8") as f:
            rows = {r["date"]: r for r in csv.DictReader(f)}
    for d in data.get(key, []):
        rows[d["timestamp"][:10]] = {"date": d["timestamp"][:10], "count": d["count"], "uniques": d["uniques"]}
    with open(path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, ["date", "count", "uniques"])
        w.writeheader()
        w.writerows(rows[k] for k in sorted(rows))

merge_daily("views", views, "views")
merge_daily("clones", clones, "clones")

top = "；".join(f"{r['referrer']} {r['count']}/{r['uniques']}" for r in refs[:5]) or "—"
summary = {
    "date": today, "stars": repo["stargazers_count"], "forks": repo["forks_count"],
    "watchers": repo["subscribers_count"],
    "views_14d": views["count"], "views_uniques_14d": views["uniques"],
    "clones_14d": clones["count"], "clones_uniques_14d": clones["uniques"], "top_referrers": top,
}
path = os.path.join(out, "summary.csv")
rows = []
if os.path.exists(path):
    with open(path, newline="", encoding="utf-8") as f:
        rows = [r for r in csv.DictReader(f) if r["date"] != today]
rows.append(summary)
with open(path, "w", newline="", encoding="utf-8") as f:
    w = csv.DictWriter(f, list(summary))
    w.writeheader()
    w.writerows(sorted(rows, key=lambda r: r["date"]))

# 周记录表：表头与 LAUNCH.md §7.3 一致（tests/launch_schedule_test.sh 比对）
HEADER = ("| 日期（UTC） | Star | Fork | Watch | 14 天访问（独立） | 14 天 clone（独立） | 主要来源（次数/独立） "
          "| 本周发了哪些渠道 | 评论 / issue / 反馈 | 备注 |")
row = (f"| {today} | {repo['stargazers_count']} | {repo['forks_count']} | {repo['subscribers_count']} "
       f"| {views['count']}（{views['uniques']}） | {clones['count']}（{clones['uniques']}） | {top} |  |  |  |")
path = os.path.join(out, "weekly.md")
if not os.path.exists(path):
    with open(path, "w", encoding="utf-8") as f:
        f.write("# 推广数据周记录\n\n由 `docs/promo/traffic.sh` 追加，后三列手填。口径见 LAUNCH.md §7.3。\n\n")
        f.write(HEADER + "\n|" + "---|" * (HEADER.count("|") - 1) + "\n")
with open(path, encoding="utf-8") as f:
    lines = f.read().splitlines()
if any(l.startswith(f"| {today} |") for l in lines):
    print(f"weekly.md 已有 {today} 这一行，没有重复追加（summary.csv 已更新为最新数字）")
else:
    with open(path, "a", encoding="utf-8") as f:
        f.write(row + "\n")
print(row)
EOF

rm -rf "$out/snapshots/$today"
mv "$tmp" "$out/snapshots/$today"
trap - EXIT
echo "已存档到 ${out}（快照 snapshots/${today}）"
