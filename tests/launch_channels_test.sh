#!/usr/bin/env bash
# docs/promo/LAUNCH.md §6 渠道表自测：
#   §6 每个表格行（渠道）的「提交方式」列有具体 URL，有门槛 / 规则、核实状态、核实日期；
#   LAUNCH 的表格行与调研文件的表格行一一对应（不漏渠道、不多出无来源渠道）；
#   核实状态不比调研写得更确定（不把未核实写成已核实），核实日期等于调研日期；
#   2026-11-17 旧表里被推翻的结论（上架进 Discover、claude-plugins.dev 自动抓取、awesome-claude-code 门槛未核实）不再出现。
#   用法：bash tests/launch_channels_test.sh（在仓库任意位置运行，需要 python3）
set -uo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
exec python3 -I - "$repo/docs/promo/LAUNCH.md" "$repo/docs/promo/channels-research-2026-12-03.md" "$repo/docs/promo/posts.md" <<'EOF'
import re, sys

launch, research, posts = (open(p, encoding="utf-8").read() for p in sys.argv[1:4])
fails = 0
def check(desc, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + desc)
    if not cond:
        fails += 1

def tables(text):
    """返回 [(表头, 行)]；空行 / 非表格行结束一张表。"""
    out, header = [], None
    for line in text.splitlines():
        if not line.startswith("|"):
            header = None
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if header is None:
            header = cells
        elif not set("".join(cells)) <= set("-: "):
            out.append((header, cells))
    return out

def rank(status):
    """核实确定程度：已核实 3 > 已打开 / 依据 2 > 仅搜索摘要 1 > 未核实 / 不可用 0；同格多个词取最低。"""
    levels = [(r"已核实", 3), (r"已打开|依据", 2), (r"仅搜索摘要", 1), (r"未核实|不可用", 0)]
    found = [lv for pat, lv in levels if re.search(pat, status)]
    return min(found) if found else None

m = re.search(r"^## 6\..*?(?=^## 7\.)", launch, re.S | re.M)
check("LAUNCH.md 有第 6 节", m is not None)
sec = m.group(0) if m else ""
date_m = re.search(r"（(20\d\d-\d\d-\d\d)）", research.splitlines()[0])
check("调研文件标题带日期", date_m is not None)
research_date = date_m.group(1) if date_m else ""

# 调研表格行：第一列 → 核实状态
rrows = {}
for header, cells in tables(research):
    if "核实状态" in header and len(cells) == len(header):
        rrows[cells[0]] = dict(zip(header, cells))["核实状态"]
lrows = [(h, c) for h, c in tables(sec)]

# LAUNCH 行名关键字 ↔ 调研行名关键字（各自在第一列里唯一命中）
PAIRS = [
    ("Anthropic 官方插件目录", "Anthropic 官方目录"),
    ("上架后可见性", "上架后可见性"),
    ("claude-plugins-official", "claude-plugins-official"),
    ("=claudemarketplaces.com", "=claudemarketplaces.com"),
    ("=awesome-claude-code", "=awesome-claude-code"),
    ("composio-community", "composio-community"),
    ("claudemarketplace.net", "claudemarketplace.net"),
    ("davila7/claude-code-templates", "davila7/claude-code-templates"),
    ("ccplugins", "ccplugins"),
    ("quemsah", "quemsah"),
    ("claude-plugins.dev", "claude-plugins.dev"),
    ("Show HN", "Show HN"),
    ("r/ClaudeCode", "r/ClaudeCode"),
    ("r/ClaudeAI", "r/ClaudeAI"),
    ("DevHunt", "DevHunt"),
    ("Console.dev", "Console.dev"),
    ("HelloGitHub", "HelloGitHub"),
    ("阮一峰周刊", "阮一峰周刊"),
    ("Product Hunt", "Product Hunt"),
    ("V2EX", "V2EX"), ("即刻", "即刻"), ("掘金", "掘金"), ("小红书", "小红书"),
    ("X", "X"), ("Anthropic Discord", "Anthropic Discord"), ("开源中国 / Gitee", "开源中国 / Gitee"),
]
GROUPED = ("V2EX", "即刻", "掘金", "小红书", "X", "Anthropic Discord", "开源中国 / Gitee")
UNEVALUATED = "claudecodemarketplace.com、ClaudeWorld Dispatch、skills.sh、Smithery"

def hit(key, name):
    # 只看渠道名在全角括号前的部分；「=」开头或很短的关键字（X）要求整名相等，避免误命中
    head = name.split("（")[0].strip()
    if key.startswith("="):
        return head == key[1:]
    return head == key if len(key) < 3 else key in head

used_l, used_r = set(), set()
for lkey, rkey in PAIRS:
    ls = [i for i, (_, c) in enumerate(lrows) if hit(lkey, c[0].replace("**", ""))]
    if rkey in GROUPED:  # 调研里这几个渠道合在一行
        rs = [n for n in rrows if n.startswith("V2EX、")]
    else:
        rs = [n for n in rrows if hit(rkey, n)]
    check(f"LAUNCH §6 恰有一行：{lkey}", len(ls) == 1)
    check(f"调研文件恰有一行：{rkey}", len(rs) == 1)
    if len(ls) != 1 or len(rs) != 1:
        continue
    used_l.add(ls[0]); used_r.add(rs[0])
    header, cells = lrows[ls[0]]
    if not ("核实状态" in header and "核实日期" in header and len(cells) == len(header)):
        check(f"表头含 核实状态 / 核实日期，列数一致（{lkey}）", False)
        continue
    row = dict(zip(header, cells))
    submit = row.get("提交方式（URL）", "")
    rule = row.get("门槛 / 规则", row.get("规则", ""))
    check(f"提交方式列有具体 URL（{lkey}）", re.search(r"https://[\w-]+(\.[\w-]+)+", submit) is not None)
    check(f"门槛 / 规则有内容（{lkey}）", rule not in ("", "—"))
    lr, rr = rank(row["核实状态"]), rank(rrows[rs[0]])
    check(f"核实状态不比调研更确定（{lkey}：{row['核实状态']} vs {rrows[rs[0]]}）",
          lr is not None and rr is not None and lr <= rr)
    check(f"核实日期 = 调研日期（{lkey}）", row["核实日期"] == research_date)

check("LAUNCH §6 没有无来源的表格行", len(used_l) == len(lrows))
check("调研的每个表格行都在 LAUNCH §6（未评估那行除外）",
      set(rrows) - used_r <= {n for n in rrows if n.startswith("claudecodemarketplace.com")})
check("未评估渠道写进 §6", UNEVALUATED in sec)

def row_text(key):
    return next((" | ".join(c) for _, c in lrows if key in c[0].replace("**", "")), "")

check("写明不会默认出现在 Discover", "不会默认出现在 Discover" in row_text("上架后可见性"))
for name, text in (("LAUNCH §6", sec), ("posts.md", posts)):
    bad = [l for l in text.splitlines() if "Discover" in l and "不" not in l]
    check(f"{name} 没有「进 Discover」的肯定说法", not bad)
check("claude-plugins.dev 标为不可用", "不可用" in row_text("claude-plugins.dev"))
check("没有旧表「claudemarketplaces.com、claude-plugins.dev 自动抓取」", "claudemarketplaces.com、claude-plugins.dev" not in sec)
check("awesome-claude-code 行写明门槛 14 天或 100 star",
      re.search(r"14 天.*100 star", row_text("awesome-claude-code（hesreallyhim")) is not None)
check("引用调研文件", "channels-research-2026-12-03.md" in sec)

print("ALL OK" if fails == 0 else f"{fails} FAILED")
sys.exit(1 if fails else 0)
EOF
