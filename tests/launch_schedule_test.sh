#!/usr/bin/env bash
# docs/promo/LAUNCH.md 第 7 节（推广排期与数据追踪）与 docs/promo/traffic.sh 自测：
#   §7.1 排期表覆盖 §6.2 每个主动渠道（恰好一行，不多出无来源渠道），每行有日期、文案出处、ref 参数；
#   文案出处引用的 posts.md / submissions.md 小节都存在；ref 值唯一、格式统一；posts.md 里落地页链接的 ref 与排期表一致；
#   排期表引用的文案里带的 ref 是该渠道的（照抄发出去不会记错来源）；
#   traffic.sh 用假 gh 跑通：快照 / 按天合并跨 14 天累积（同日取大）/ 同日不重复追加 / 周记录表头与 §7.3 一致 /
#   接口失败或合并出错时已有存档原样不动。
#   用法：bash tests/launch_schedule_test.sh（在仓库任意位置运行，需要 python3）
set -uo pipefail

repo="$(cd "$(dirname "$0")/.." && pwd)"
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
fails=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fails=$((fails + 1)); }

# ---- 文档检查
python3 -I - "$repo" <<'EOF' || fails=$((fails + 1))
import re, sys

repo = sys.argv[1]
read = lambda p: open(f"{repo}/{p}", encoding="utf-8").read()
launch, posts, sub = read("docs/promo/LAUNCH.md"), read("docs/promo/posts.md"), read("docs/promo/submissions.md")
fails = 0
def check(desc, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + desc)
    if not cond:
        fails += 1

def block(text, start, end):
    m = re.search(rf"^{start}.*?(?=^{end})", text + "\n## ", re.S | re.M)
    return m.group(0) if m else ""

def table(text):
    """第一张表：(表头, [行])。"""
    header, rows = None, []
    for line in text.splitlines():
        if not line.startswith("|"):
            if header:
                break
            continue
        cells = [c.strip() for c in line.strip().strip("|").split("|")]
        if header is None:
            header = cells
        elif not set("".join(cells)) <= set("-: "):
            rows.append(dict(zip(header, cells)) if len(cells) == len(header) else None)
    return header or [], rows

s7 = block(launch, r"## 7\. 推广排期与数据追踪", r"## 8\.")
check("LAUNCH.md 有第 7 节「推广排期与数据追踪」", s7 != "")
check("原第 7 节「之后每次发版」顺延为第 8 节", re.search(r"^## 8\. 之后每次发版", launch, re.M) is not None)
s71, s72, s73 = (block(s7, rf"### 7\.{i}", r"###? ") for i in (1, 2, 3))
check("第 7 节有 7.1 排期 / 7.2 ref / 7.3 周记录", all((s71, s72, s73)))

_, active = table(block(launch, r"### 6\.2", r"###? "))
channels = [r["渠道"].replace("**", "") for r in active if r]
check("§6.2 读到主动渠道", len(channels) >= 10)

header, rows = table(s71)
check("排期表列：日期 / 实际日期 / 渠道 / 文案出处 / 链接（带 ref）/ 备注",
      header == ["日期", "实际日期", "渠道", "文案出处", "链接（带 ref）", "备注"])
check("排期表每行列数与表头一致", rows and None not in rows)
rows = [r for r in rows if r]
names = [r["渠道"] for r in rows]
for ch in channels:
    check(f"排期表恰有一行：{ch}", names.count(ch) == 1)
check("排期表没有 §6.2 以外的渠道", set(names) <= set(channels))

def sections(text):
    """标题 → 正文（到下一个同级或更高级标题为止）；代码块里的 # 行不算标题。"""
    lines, heads, fence = text.splitlines(), [], False
    for i, line in enumerate(lines):
        if line.startswith("```"):
            fence = not fence
        m = None if fence else re.match(r"^(#{2,3}) (.+)$", line)
        if m:
            heads.append((i, len(m.group(1)), m.group(2).strip()))
    out = {}
    for k, (i, lv, title) in enumerate(heads):
        end = next((j for j, l2, _ in heads[k + 1:] if l2 <= lv), len(lines))
        out[title] = "\n".join(lines[i + 1:end])
    return out
secs = {"posts.md": sections(posts), "submissions.md": sections(sub)}
check("代码块里的「## 实现思路」不被当成 posts.md 小节", "实现思路" not in secs["posts.md"])

LANDING = "https://qiqll.github.io/claude-task/"
WEEK = "一二三四五六日"
refs, cites_of = {}, {}
for r in rows:
    ch = r["渠道"]
    d = re.match(r"D([-+]?)(\d+)", r["日期"])
    check(f"日期是 D-n / Dn / D+n 相对日期（{ch}）", d is not None)
    wd = re.search(r"周([一二三四五六日])", r["日期"])
    if d and wd and not d.group(1):
        check(f"D{d.group(2)} 与「周{wd.group(1)}」对得上（D1 = 周一）", WEEK.index(wd.group(1)) == int(d.group(2)) - 1)
    cites = re.findall(r"(posts\.md|submissions\.md)「(.+?)」", r["文案出处"])
    check(f"文案出处指向 posts.md / submissions.md 的小节（{ch}）", len(cites) >= 1)
    for f, title in cites:
        check(f"{f} 有小节「{title}」（{ch}）", title in secs[f])
    cites_of[ch] = [secs[f].get(t, "") for f, t in cites]
    found = re.findall(re.escape(LANDING) + r"\?ref=([^\s`）)]+)", r["链接（带 ref）"])
    check(f"链接列有一个带 ref 的落地页链接（{ch}）", len(set(found)) == 1)
    if found:
        check(f"ref 只用小写字母、数字、连字符（{ch}：{found[0]}）", re.fullmatch(r"[a-z0-9-]+", found[0]) is not None)
        refs[ch] = found[0]
check("ref 值各渠道不重复", len(set(refs.values())) == len(refs))

# 照着排期表拿文案去发，发出去的 ref 必须是这个渠道的：
#   有专门文案的，引用的小节里要出现 ?ref=<该渠道>；「无专门文案」的，文案出处一格里写明 ?ref=<该渠道>；
#   「仅备用」的（文案里没有放主页的位置）不要求。
for r in rows:
    ch, ref = r["渠道"], refs.get(r["渠道"])
    if not ref or "仅备用" in r["链接（带 ref）"]:
        continue
    if "无专门文案" in r["文案出处"]:
        check(f"无专门文案的渠道在文案出处写明 ?ref={ref}（{ch}）", f"?ref={ref}" in r["文案出处"])
    else:
        check(f"引用的小节里有 ?ref={ref}（{ch}）", all(f"?ref={ref}" in body for body in cites_of[ch]))
# 有专门文案的小节：落地页链接都要带 ref，且 ref 只能是引用它的渠道的
owners = {}
for r in rows:
    if "无专门文案" not in r["文案出处"]:
        for f, t in re.findall(r"(posts\.md|submissions\.md)「(.+?)」", r["文案出处"]):
            owners.setdefault((f, t), set()).add(refs.get(r["渠道"]))
for (f, t), allowed in owners.items():
    body = secs[f].get(t, "")
    bare = re.findall(re.escape(LANDING) + r"(?!\?ref=)", body)
    check(f"{f}「{t}」里没有不带 ref 的落地页链接", not bare)
    used = set(re.findall(r"\?ref=([a-z0-9-]+)", body))
    check(f"{f}「{t}」里的 ref 都属于引用它的渠道（{sorted(used)}）", used <= allowed)
for name, text in (("posts.md", posts), ("submissions.md", sub)):
    check(f"{name} 里出现的 ref 都在排期表里",
          set(re.findall(r"\?ref=([a-z0-9-]+)", text)) <= set(refs.values()))

check("7.2 写明落地页没有访问统计", "没有访问统计" in s72)
check("7.3 写明 14 天与至少每 14 天跑一次", "14 天" in s73 and "至少每 14 天跑一次" in s73)
check("7.3 引用 traffic.sh", "docs/promo/traffic.sh" in s73)
check("7.3 安装数标为代理 / 推断，不说成真实安装数", "代理" in s73 and "推断" in s73)
sys.exit(1 if fails else 0)
EOF

# ---- traffic.sh（假 gh）
ts="$repo/docs/promo/traffic.sh"
if bash -n "$ts"; then ok "traffic.sh 语法"; else bad "traffic.sh 语法"; fi
if [ -x "$ts" ]; then ok "traffic.sh 可执行"; else bad "traffic.sh 可执行"; fi

fake="$tmp/gh"; fix="$tmp/fix"; mkdir -p "$fix/a" "$fix/b"
cat > "$fake" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$GH_LOG"
[ -n "${GH_FAIL:-}" ] && case "$*" in *"$GH_FAIL"*) echo "HTTP 403" >&2; exit 1 ;; esac
case "$2" in
  */traffic/views) cat "$GH_FIX/views.json" ;;
  */traffic/clones) cat "$GH_FIX/clones.json" ;;
  */traffic/popular/referrers) cat "$GH_FIX/referrers.json" ;;
  */traffic/popular/paths) echo '[]' ;;
  repos/*) cat "$GH_FIX/repo.json" ;;
esac
EOF
chmod +x "$fake"
# 第一次：12-01..12-02；第二次：12-01（数字变小，模拟窗口最早那天不完整）、12-02（数字变大）..12-03
echo '{"count":5,"uniques":3,"views":[{"timestamp":"2026-12-01T00:00:00Z","count":2,"uniques":1},{"timestamp":"2026-12-02T00:00:00Z","count":3,"uniques":2}]}' > "$fix/a/views.json"
echo '{"count":1,"uniques":1,"clones":[{"timestamp":"2026-12-02T00:00:00Z","count":1,"uniques":1}]}' > "$fix/a/clones.json"
echo '[{"referrer":"news.ycombinator.com","count":4,"uniques":3}]' > "$fix/a/referrers.json"
echo '{"stargazers_count":7,"forks_count":1,"subscribers_count":2}' > "$fix/a/repo.json"
echo '{"count":13,"uniques":6,"views":[{"timestamp":"2026-12-01T00:00:00Z","count":1,"uniques":1},{"timestamp":"2026-12-02T00:00:00Z","count":4,"uniques":2},{"timestamp":"2026-12-03T00:00:00Z","count":9,"uniques":5}]}' > "$fix/b/views.json"
echo '{"count":3,"uniques":2,"clones":[{"timestamp":"2026-12-03T00:00:00Z","count":3,"uniques":2}]}' > "$fix/b/clones.json"
echo '[]' > "$fix/b/referrers.json"
echo '{"stargazers_count":9,"forks_count":1,"subscribers_count":2}' > "$fix/b/repo.json"

out="$tmp/out"; today=$(date -u +%F)
export GH="$fake" GH_LOG="$tmp/gh.log"
if GH_FIX="$fix/a" "$ts" --repo me/proj --out "$out" >"$tmp/run1" 2>&1; then ok "第一次存档成功"; else bad "第一次存档成功"; cat "$tmp/run1"; fi
if grep -qx "api repos/me/proj/traffic/views" "$GH_LOG" && grep -qx "api repos/me/proj" "$GH_LOG"; then ok "--repo 传到 gh api"; else bad "--repo 传到 gh api"; fi
for f in views clones referrers paths repo; do
  if [ -s "$out/snapshots/$today/$f.json" ]; then ok "快照 $f.json"; else bad "快照 $f.json"; fi
done
if GH_FIX="$fix/b" "$ts" --repo me/proj --out "$out" >"$tmp/run2" 2>&1; then ok "第二次存档成功"; else bad "第二次存档成功"; cat "$tmp/run2"; fi

GH_FAIL=clones GH_FIX="$fix/a" "$ts" --repo me/proj --out "$tmp/out-fail" >/dev/null 2>&1
if [ $? -ne 0 ]; then ok "接口失败时退出码非 0"; else bad "接口失败时退出码非 0"; fi
if [ ! -e "$tmp/out-fail" ]; then ok "接口失败时什么都不写"; else bad "接口失败时什么都不写"; fi

# 已有存档时的失败运行不能破坏它
digest() { (cd "$out" && find . -type f ! -path './snapshots/*.new/*' | sort | xargs shasum); }
before=$(digest)
GH_FAIL=referrers GH_FIX="$fix/a" "$ts" --repo me/proj --out "$out" >/dev/null 2>&1
if [ $? -ne 0 ] && [ "$(digest)" = "$before" ]; then ok "已有存档时接口失败：存档原样不动"; else bad "已有存档时接口失败：存档原样不动"; fi
mkdir -p "$fix/broken"; cp "$fix/a/"*.json "$fix/broken/"; echo '{"stargazers_count":1}' > "$fix/broken/repo.json"
GH_FIX="$fix/broken" "$ts" --repo me/proj --out "$out" >/dev/null 2>&1
if [ $? -ne 0 ]; then ok "合并出错时退出码非 0"; else bad "合并出错时退出码非 0"; fi
if [ "$(digest)" = "$before" ]; then ok "合并出错时 csv / weekly.md / 旧快照原样不动"; else bad "合并出错时 csv / weekly.md / 旧快照原样不动"; fi
if [ -s "$out/snapshots/$today.new/repo.json" ]; then ok "合并出错时新快照留在 .new 里可重放"; else bad "合并出错时新快照留在 .new 里可重放"; fi
rm -rf "$out/snapshots/$today.new"
if "$ts" --bogus >/dev/null 2>&1; then bad "未知参数应报错"; else ok "未知参数报错"; fi

python3 -I - "$out" "$today" "$repo/docs/promo/LAUNCH.md" <<'EOF' || fails=$((fails + 1))
import csv, re, sys
out, today, launch = sys.argv[1:4]
fails = 0
def check(desc, cond):
    global fails
    print(("ok   " if cond else "FAIL ") + desc)
    if not cond:
        fails += 1
rows = lambda n: list(csv.DictReader(open(f"{out}/{n}.csv", encoding="utf-8")))
views = {r["date"]: (r["count"], r["uniques"]) for r in rows("views")}
check("views.csv 跨窗口累积 12-01..12-03", sorted(views) == ["2026-12-01", "2026-12-02", "2026-12-03"])
check("同一天新数据更大时更新（12-02 = 4/2）", views.get("2026-12-02") == ("4", "2"))
check("同一天新数据更小时不覆盖（12-01 仍为 2/1）", views.get("2026-12-01") == ("2", "1"))
clones = {r["date"] for r in rows("clones")}
check("clones.csv 累积 12-02、12-03", clones == {"2026-12-02", "2026-12-03"})
summ = rows("summary")
check("summary.csv 同一天只有一行且是最新数字", len(summ) == 1 and summ[0]["stars"] == "9" and summ[0]["views_14d"] == "13")
weekly = open(f"{out}/weekly.md", encoding="utf-8").read().splitlines()
table = [l for l in weekly if l.startswith("|") and not l.startswith("|---")]
check("weekly.md 同一天只追加一行", sum(l.startswith(f"| {today} |") for l in table) == 1)
m = re.search(r"^### 7\.3.*?(?=^##)", open(launch, encoding="utf-8").read() + "\n## ", re.S | re.M)
lh = next((l for l in (m.group(0) if m else "").splitlines() if l.startswith("| 日期")), "")
check("weekly.md 表头与 LAUNCH §7.3 一致", table and table[0] == lh)
cols = lambda l: l.strip().strip("|").count("|") + 1
check("周记录行列数与表头一致", len(table) == 2 and cols(table[1]) == cols(table[0]))
check("周记录行带 Star 与 14 天访问", table[1:] and "| 7 |" in table[1] and "5（3）" in table[1] and "news.ycombinator.com 4/3" in table[1])
sys.exit(1 if fails else 0)
EOF

echo
if [ "$fails" -eq 0 ]; then echo "ALL OK"; else echo "$fails FAILED"; exit 1; fi
