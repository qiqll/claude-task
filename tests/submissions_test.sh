#!/usr/bin/env bash
# docs/promo/submissions.md 自测：
#   LAUNCH.md §6.1 每个被动收录渠道在 submissions.md 都有一节；
#   已核实表单的字段名与表单原文一致（awesome-claude-code、HelloGitHub、Anthropic 官方目录、claudemarketplace.net）；
#   填写内容满足表单限制（awesome-claude-code Description 10–500 字符、Category 是下拉框里有的值；HelloGitHub 标题 5–50 字、描述 10–300 字）；
#   口径版本与 plugin.json 一致，不越过 messaging.md 诚实边界；posts.md 的提交文字已迁走。
#   用法：bash tests/submissions_test.sh（在仓库任意位置运行，需要 python3）
set -uo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
exec python3 -I - "$repo" <<'EOF'
import json, re, sys

repo = sys.argv[1]
read = lambda p: open(f"{repo}/{p}", encoding="utf-8").read()
sub, launch, posts = read("docs/promo/submissions.md"), read("docs/promo/LAUNCH.md"), read("docs/promo/posts.md")
version = json.loads(read("plugins/task/.claude-plugin/plugin.json"))["version"]
fails = 0
def check(desc, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + desc)
    if not cond:
        fails += 1

def section(title):
    """### 标题开头的一节（到下一个 ### / ## 为止）。"""
    m = re.search(rf"^### {re.escape(title)}[ \t]*$.*?(?=^##)", sub + "\n##", re.S | re.M)
    return m.group(0) if m else ""

def fenced(text, after):
    """`after` 之后第一个代码块的内容。"""
    i = text.find(after)
    m = re.search(r"```\n(.*?)\n```", text[i:], re.S) if i >= 0 else None
    return m.group(1) if m else ""

def fields(text, col=0):
    """表格第 col 列（字段名），去掉全角括号注释。"""
    out = []
    for line in text.splitlines():
        if line.startswith("|") and not line.startswith("|---"):
            out.append(line.strip("|").split("|")[col].strip().split("（")[0].strip())
    return out

# 1. §6.1 每个渠道都有一节
m = re.search(r"^### 6\.1.*?(?=^### 6\.2)", launch, re.S | re.M)
check("LAUNCH.md 有 6.1 节", m is not None)
names = []
for line in (m.group(0) if m else "").splitlines():
    if line.startswith("|") and not line.startswith("|---") and not line.startswith("| 渠道"):
        names.append(line.strip("|").split("|")[0].strip().replace("**", "").split("（")[0].strip())
check("§6.1 读到渠道行", len(names) >= 10)
heads = re.findall(r"^### (.+)$", sub, re.M)
for n in names:
    check(f"submissions.md 有一节：{n}", any(h.strip() == n for h in heads))

# 2. 字段名与表单一致
acc = section("awesome-claude-code")
check("awesome-claude-code 字段名与 Issue 表单一致",
      fields(acc)[1:] == ["Display Name", "Category", "Link", "Author Name", "Author Link", "Description", "Checklist"])
CATS = {"Agent Orchestration", "Agent Orchestration > SDLC"}
cat = re.search(r"\| Category \| `([^`]+)`", acc)
check("awesome-claude-code Category 是下拉框里的值", cat is not None and cat.group(1) in CATS)
desc = fenced(acc, "Description：")
check(f"awesome-claude-code Description 10–500 字符（{len(desc)}）", 10 <= len(desc) <= 500)
check("awesome-claude-code Description 无 emoji、不对读者说话",
      not re.search(r"[\U0001F300-\U0001FAFF☀-➿]", desc) and not re.search(r"\byou(r)?\b", desc, re.I))
check("提醒最后一个 checkbox 不要勾", "不要勾" in acc)

hg = section("HelloGitHub")
check("HelloGitHub 字段名与提交弹窗一致", fields(hg)[1:] == ["项目地址", "标题", "描述"])
title, hdesc = fenced(hg, "标题："), fenced(hg, "描述：")
check(f"HelloGitHub 标题 5–50 字（{len(title)}）", 5 <= len(title) <= 50)
check(f"HelloGitHub 描述 10–300 字（{len(hdesc)}）", 10 <= len(hdesc) <= 300)

anth = section("Anthropic 官方插件目录")
for f in ["Repository", "Plugin path", "Branch or tag", "contact email", "How new versions reach the directory"]:
    check(f"Anthropic 官方目录有字段 {f}", f in fields(anth, 1))
check("Anthropic 官方目录 Plugin path 是 plugins/task", "| Plugin path | `plugins/task` |" in anth)
check("Anthropic 官方目录提示插件目录缺 README", "README missing" in anth)

net = section("claudemarketplace.net")
for f in ["Name", "One-line summary", "Install command", "Suggested category"]:
    check(f"claudemarketplace.net 有字段 {f}", f in fields(net))
check("claudemarketplaces.com 预填链接带 repo 与 type",
      "submit?repo=https://github.com/qiqll/claude-task&type=marketplace" in section("claudemarketplaces.com"))

# 3. 口径与诚实边界
check(f"口径版本 = plugin.json（{version}）", f"对齐 {version}" in sub)
body = re.sub(r"^.*?(?=^## )", "", sub, count=1, flags=re.S | re.M)  # 去掉开头说明（说明里列了禁用词）
for bad in ("并行", "parallel", "concurrent", "simultaneous", "全自动", "fully automatic", "unattended", "no human",
            "无需人工", "自动上线", "杜绝", "prevents cheating", "before accepting"):
    check(f"没有越界说法：{bad}", bad.lower() not in body.lower())
check("没有「进 Discover」的肯定说法",
      all(re.search(r"(不会|不要|不|not|n't)[^。.\n]{0,20}Discover", l) for l in sub.splitlines() if "Discover" in l))
# 每段提交文字（代码块）里，超过一句话的描述都要带上「交给人确认」；composio 一节是已提交 PR 的原文记录，不改
for blk in re.findall(r"```\n(.*?)\n```", body.replace(section("composio-community/awesome-claude-plugins"), ""), re.S):
    if len(blk) > 150 and not blk.startswith("https://"):
        check(f"长描述带人工确认口径：{blk[:30]}…", re.search(r"verif|待验证|确认|review", blk, re.I) is not None)
check("DevHunt 字段标未核实", "未核实" in section("DevHunt"))
for h in ("Anthropic 官方插件目录", "claudemarketplaces.com", "awesome-claude-code", "composio-community/awesome-claude-plugins",
          "claudemarketplace.net", "ccplugins/awesome-claude-code-plugins", "HelloGitHub", "阮一峰周刊", "Console.dev", "DevHunt"):
    check(f"写了字段来源：{h}", "字段来源：" in section(h))
check("Anthropic 一节写明 TASK_NOTIFY_CMD", "TASK_NOTIFY_CMD" in anth)
old = set(re.findall(r"\b0\.3\.\d+\b", sub)) - {version}
check(f"没有旧版本号（{sorted(old)}）", not old)

# 4. 迁移
check("posts.md 不再有提交表单文字", "Category: Plugins" not in posts and "项目描述：" not in posts)
check("posts.md 指向 submissions.md", "submissions.md" in posts)
check("LAUNCH.md 指向 submissions.md", "](submissions.md)" in launch)

print("ALL OK" if fails == 0 else f"{fails} FAILED")
sys.exit(1 if fails else 0)
EOF
