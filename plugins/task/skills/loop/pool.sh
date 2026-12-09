#!/usr/bin/env bash
# 任务池的精简清单：挑任务（loop B4 / next Step 1）时读它，不读 backlog 全文（备注是 backlog 的大头，挑任务用不上）。
#   用法：bash pool.sh [backlog 路径，缺省 .claude/backlog.md]
#   输出：P0–P3 表里每个未完成任务一行 `T-0NN | P2 | 状态 | 依赖 | 任务 | 标记`，最后一行 `COUNT …` 计数
#     解析不出的任务行输出 `UNPARSED T-0NN`（调度员挂待决策）
#     标记取自备注：自动失败×N、AI 衍生只录不做、暂停前状态：…、默认通过：否（没有填 —）
#   退出码：0=正常  2=文件不存在
set -uo pipefail
f="${1:-.claude/backlog.md}"
[[ -f "$f" ]] || { echo "找不到 $f" >&2; exit 2; }
awk '
  function trim(x) { gsub(/^[ \t]+|[ \t]+$/, "", x); return x }
  /^## / { sec = ""; if ($0 ~ /^## P[0-3]/) sec = substr($0, 4, 2); next }
  sec == "" || !/^[ \t]*\|/ { next }
  {
    line = $0; gsub(/\\\|/, "\001", line)
    n = split(line, c, "|"); id = trim(c[2])
    # 和 accept_checks.sh def_text 同一口径：严格认的才列；像任务行却解析不出（缩进、ID 加格式、列数不对）的报出来，不静默漏掉
    if (n < 8 || id !~ /^T-[0-9]+$/ || $0 !~ /^\|/) {
      if (match($0, /T-[0-9]+/) && !(id == "—" || id == "-" || id == "ID")) { print "UNPARSED " substr($0, RSTART, RLENGTH); bad++ }
      next
    }
    st = trim(c[5]); if (st == "已完成" || st == "已取消") next
    note = c[7]; flags = ""
    if (match(note, /自动失败×[0-9]+/)) flags = flags "、" substr(note, RSTART, RLENGTH)
    if (index(note, "只录不做")) flags = flags "、AI 衍生只录不做"
    if (match(note, /暂停前状态(：|:)[^；;·|]*/)) flags = flags "、" trim(substr(note, RSTART, RLENGTH))
    if (note ~ /默认通过(：|:)[ \t]*否/) flags = flags "、默认通过：否"
    flags = flags == "" ? "—" : substr(flags, length("、") + 1)
    row = id " | " sec " | " st " | " trim(c[6]) " | " trim(c[3]) " | " flags
    gsub(/\001/, "\\|", row); print row
    cnt[sec]++; by[st]++
  }
  END {
    s = "COUNT P0=" cnt["P0"]+0 " P1=" cnt["P1"]+0 " P2=" cnt["P2"]+0 " P3=" cnt["P3"]+0 (bad ? " UNPARSED=" bad : "")
    for (k in by) s = s " · " k " " by[k]
    print s
  }' "$f"
