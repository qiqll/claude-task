#!/usr/bin/env bash
# 版本号一致性自测：plugin.json 的 version 在 CHANGELOG 里有自己的一节，且是最新的版本段（Unreleased 之外排第一）；
#   messaging.md / posts.md / submissions.md 的「文案对齐」版本与 plugin.json 一致。
#   用法：bash tests/release_version_test.sh（在仓库任意位置运行，需要 python3）
set -uo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
exec python3 -I - "$repo" <<'EOF'
import json, re, sys

repo = sys.argv[1]
read = lambda p: open(f"{repo}/{p}", encoding="utf-8").read()
version = json.loads(read("plugins/task/.claude-plugin/plugin.json"))["version"]
fails = 0
def check(desc, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + desc)
    if not cond:
        fails += 1

check(f"plugin.json 版本是 x.y.z（{version}）", re.fullmatch(r"\d+\.\d+\.\d+", version) is not None)
heads = re.findall(r"^## (\d+\.\d+\.\d+) — \d{4}-\d{2}-\d{2}[ \t]*$", read("CHANGELOG.md"), re.M)
check(f"CHANGELOG 有 {version} 一节", version in heads)
check(f"CHANGELOG 最新版本段是 {version}", heads[:1] == [version])
check("CHANGELOG 版本段不重复", len(heads) == len(set(heads)))
bad = [h for h in re.findall(r"^## (\S.*?)[ \t]*$", read("CHANGELOG.md"), re.M)
       if re.match(r"\d", h) and not re.fullmatch(r"\d+\.\d+\.\d+ — \d{4}-\d{2}-\d{2}", h)]
check("CHANGELOG 版本段标题都是「x.y.z — YYYY-MM-DD」" + (f"：{bad}" if bad else ""), not bad)
for path, pat in [("docs/promo/messaging.md", r"文案对齐版本：(\d+\.\d+\.\d+)"),
                  ("docs/promo/posts.md", r"文案对齐到 (\d+\.\d+\.\d+)"),
                  ("docs/promo/submissions.md", r"口径来自.*?对齐 (\d+\.\d+\.\d+)")]:
    found = re.findall(pat, read(path))
    check(f"{path} 对齐版本 = {version}", found != [] and set(found) == {version})

print()
print("全部通过" if not fails else f"{fails} 项失败")
sys.exit(1 if fails else 0)
EOF
