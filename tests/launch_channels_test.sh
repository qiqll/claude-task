#!/usr/bin/env bash
# docs/promo/LAUNCH.md §6 渠道表自测：
#   §6 的每个表格行（渠道）都有具体 URL、核实状态、核实日期；调研文件里的每个渠道都在 §6 出现；
#   2026-11-17 旧表里被推翻的结论（上架进 Discover、claude-plugins.dev 自动抓取）不再以肯定语气出现。
#   用法：bash tests/launch_channels_test.sh（在仓库任意位置运行，需要 python3）
set -uo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
exec python3 -I - "$repo/docs/promo/LAUNCH.md" "$repo/docs/promo/channels-research-2026-12-03.md" <<'EOF'
import re, sys

launch, research = (open(p, encoding="utf-8").read() for p in sys.argv[1:3])
fails = 0
def check(desc, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + desc)
    if not cond:
        fails += 1

m = re.search(r"^## 6\..*?(?=^## 7\.)", launch, re.S | re.M)
check("LAUNCH.md 有第 6 节", m is not None)
sec = m.group(0) if m else ""

STATUS = re.compile(r"已核实|已打开|仅搜索摘要|未核实|不可用|依据")
DATE = re.compile(r"^\s*20\d\d-\d\d-\d\d\s*$")
URL = re.compile(r"https://[^\s)）]+")

rows = []
header = None
for line in sec.splitlines():
    if not line.startswith("|"):
        header = None
        continue
    cells = [c.strip() for c in line.strip().strip("|").split("|")]
    if header is None:
        header = cells
        continue
    if set("".join(cells)) <= set("-: "):
        continue
    rows.append((header, cells))

check("§6 至少 20 个渠道行", len(rows) >= 20)
for header, cells in rows:
    name = cells[0]
    check(f"表头含 核实状态 / 核实日期（{name}）", "核实状态" in header and "核实日期" in header)
    if "核实状态" not in header or "核实日期" not in header or len(cells) != len(header):
        check(f"列数与表头一致（{name}）", False)
        continue
    row = dict(zip(header, cells))
    check(f"有具体 URL（{name}）", URL.search(" ".join(cells[1:])) is not None)
    check(f"核实状态有值（{name}）", STATUS.search(row["核实状态"]) is not None)
    check(f"核实日期是日期（{name}）", DATE.match(row["核实日期"]) is not None)

# 调研文件里的每个渠道都出现在 §6（含「未评估」清单）
names = []
for line in research.splitlines():
    if line.startswith("|") and not line.startswith("|---") and not line.startswith("| 渠道"):
        first = line.strip("|").split("|")[0].strip().lstrip("↳ ").strip()
        names += [n.strip() for n in re.split(r"[、/]", first)]
for n in names:
    key = re.sub(r"[（(].*", "", n).strip()
    if key:
        check(f"调研渠道在 §6 出现：{key}", key in sec)

check("写明不会默认出现在 Discover", "不会默认出现在 Discover" in sec)
check("没有「上架后进 Discover」的肯定说法", re.search(r"上架后[^|。]*进[^|。]*Discover", sec) is None)
check("claude-plugins.dev 标为不可用", re.search(r"\| claude-plugins\.dev \|[^\n]*\| 不可用 \|", sec) is not None)
check("没有「自动抓取，不用操作」把 claude-plugins.dev 当可用", "claudemarketplaces.com、claude-plugins.dev" not in sec)
check("awesome-claude-code 门槛：14 天或 100 star", re.search(r"14 天[^|]*100 star", sec) is not None)
check("引用调研文件", "channels-research-2026-12-03.md" in sec)

print("ALL OK" if fails == 0 else f"{fails} FAILED")
sys.exit(1 if fails else 0)
EOF
