#!/usr/bin/env bash
# docs/promo/LAUNCH.md 第 7 节（推广排期与数据追踪）与 docs/promo/traffic.sh 自测：
#   §7.1 排期表覆盖 §6.2 每个主动渠道（恰好一行，不多出无来源渠道），每行有日期、文案出处、ref 参数；
#   文案出处引用的 posts.md / submissions.md 小节都存在；ref 值唯一、格式统一；posts.md 里落地页链接的 ref 与排期表一致；
#   traffic.sh 用假 gh 跑通：快照 / 按天合并跨 14 天累积 / 同日不重复追加 / 周记录表头与 §7.3 一致 / 接口失败不留半份数据。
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

def headings(text):
    return {m.group(1).strip() for m in re.finditer(r"^#{2,3} (.+)$", text, re.M)}
heads = {"posts.md": headings(posts), "submissions.md": headings(sub)}

LANDING = "https://qiqll.github.io/claude-task/"
refs = {}
for r in rows:
    ch = r["渠道"]
    check(f"日期是 D-n / Dn / D+n 相对日期（{ch}）", re.match(r"D([-+]?\d+)", r["日期"]) is not None)
    cites = re.findall(r"(posts\.md|submissions\.md)「(.+?)」", r["文案出处"])
    check(f"文案出处指向 posts.md / submissions.md 的小节（{ch}）", len(cites) >= 1)
    for f, title in cites:
        check(f"{f} 有小节「{title}」（{ch}）", title in heads[f])
    found = re.findall(re.escape(LANDING) + r"\?ref=([^\s`）)]+)", r["链接（带 ref）"])
    check(f"链接列有一个带 ref 的落地页链接（{ch}）", len(set(found)) == 1)
    if found:
        check(f"ref 只用小写字母、数字、连字符（{ch}：{found[0]}）", re.fullmatch(r"[a-z0-9-]+", found[0]) is not None)
        refs[ch] = found[0]
check("ref 值各渠道不重复", len(set(refs.values())) == len(refs))

# posts.md：只被一个渠道引用的小节，里面的落地页链接要带该渠道的 ref；所有 ref 都来自排期表
cited = {}
for r in rows:
    for f, title in re.findall(r"(posts\.md)「(.+?)」", r["文案出处"]):
        if "无专门文案" not in r["文案出处"]:
            cited.setdefault(title, set()).add(r["渠道"])
parts = re.split(r"^## (.+)$", posts, flags=re.M)
for title, body in zip(parts[1::2], parts[2::2]):
    urls = re.findall(re.escape(LANDING) + r"(\?ref=[a-z0-9-]+)?", body)
    if len(cited.get(title.strip(), ())) == 1 and urls:
        ch = next(iter(cited[title.strip()]))
        check(f"posts.md「{title.strip()}」的落地页链接带 ?ref={refs.get(ch)}",
              all(u == f"?ref={refs.get(ch)}" for u in urls))
check("posts.md 里出现的 ref 都在排期表里",
      set(re.findall(r"\?ref=([a-z0-9-]+)", posts)) <= set(refs.values()))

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
# 第一次：12-01..12-02；第二次：12-02（数字变大）..12-03，模拟窗口滑动
echo '{"count":5,"uniques":3,"views":[{"timestamp":"2026-12-01T00:00:00Z","count":2,"uniques":1},{"timestamp":"2026-12-02T00:00:00Z","count":3,"uniques":2}]}' > "$fix/a/views.json"
echo '{"count":1,"uniques":1,"clones":[{"timestamp":"2026-12-02T00:00:00Z","count":1,"uniques":1}]}' > "$fix/a/clones.json"
echo '[{"referrer":"news.ycombinator.com","count":4,"uniques":3}]' > "$fix/a/referrers.json"
echo '{"stargazers_count":7,"forks_count":1,"subscribers_count":2}' > "$fix/a/repo.json"
echo '{"count":13,"uniques":6,"views":[{"timestamp":"2026-12-02T00:00:00Z","count":4,"uniques":2},{"timestamp":"2026-12-03T00:00:00Z","count":9,"uniques":5}]}' > "$fix/b/views.json"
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
if [ ! -e "$tmp/out-fail/views.csv" ] && [ ! -e "$tmp/out-fail/snapshots/$today" ]; then ok "接口失败不留半份数据"; else bad "接口失败不留半份数据"; fi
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
check("同一天以新数据为准（12-02 = 4/2）", views.get("2026-12-02") == ("4", "2"))
check("窗口外的旧日期保留（12-01 = 2/1）", views.get("2026-12-01") == ("2", "1"))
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
