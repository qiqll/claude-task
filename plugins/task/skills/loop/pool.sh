#!/usr/bin/env bash
# 任务池的精简清单：挑任务（loop B4 / next Step 1）时读它，不读 backlog 全文（备注是 backlog 的大头，挑任务用不上）。
#   用法：bash pool.sh [backlog 路径，缺省 .claude/backlog.md]
#   输出：P0–P3 表里每个未完成任务一行 `T-0NN | P2 | 状态 | 依赖 | 任务 | 标记`，最后一行 `COUNT …` 计数
#     标记取自备注：自动失败×N、AI 衍生只录不做、暂停前状态：…、默认通过：否（没有填 —）
#   退出码：0=正常  2=文件不存在
set -uo pipefail
f="${1:-.claude/backlog.md}"
[[ -f "$f" ]] || { echo "找不到 $f" >&2; exit 2; }
awk '
  function trim(x) { gsub(/^[ \t]+|[ \t]+$/, "", x); return x }
  /^## / { sec = ""; if ($0 ~ /^## P[0-3]/) sec = substr($0, 4, 2); next }
  sec == "" || !/^\|/ { next }
  {
    line = $0; gsub(/\\\|/, "\001", line)
    n = split(line, c, "|"); id = trim(c[2])
    if (n < 8 || id !~ /^T-[0-9]+$/) next
    st = trim(c[5]); if (st == "已完成" || st == "已取消") next
    note = c[7]; flags = ""
    if (match(note, /自动失败×[0-9]+/)) flags = flags "、" substr(note, RSTART, RLENGTH)
    if (index(note, "只录不做")) flags = flags "、AI 衍生只录不做"
    if (match(note, /暂停前状态(：|:)[^；;·|]*/)) flags = flags "、" trim(substr(note, RSTART, RLENGTH))
    if (note ~ /默认通过(：|:)[ \t]*否/) flags = flags "、默认通过：否"
    flags = flags == "" ? "—" : substr(flags, 4)
    row = id " | " sec " | " st " | " trim(c[6]) " | " trim(c[3]) " | " flags
    gsub(/\001/, "\\|", row); print row
    cnt[sec]++; by[st]++
  }
  END {
    s = "COUNT P0=" cnt["P0"]+0 " P1=" cnt["P1"]+0 " P2=" cnt["P2"]+0 " P3=" cnt["P3"]+0
    for (k in by) s = s " · " k " " by[k]
    print s
  }' "$f"
