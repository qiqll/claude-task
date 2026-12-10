#!/usr/bin/env python3
"""Token usage of a headless /task:loop run, per agent, from its stream-json output.

Usage: python3 docs/reports/loop_usage.py <out.jsonl> [<out.jsonl> ...]

Each assistant message is counted once (stream-json repeats a message per content
block). The dispatcher is the main loop; each worker is one Agent tool call
(parent_tool_use_id). peak_ctx is the largest input of any single call: what
that agent had in context at its fullest.
"""
import json
import sys


def usage(path):
    agents, cost, ms = {}, 0.0, 0
    for line in open(path, encoding="utf-8"):
        if not line.startswith("{"):
            continue
        d = json.loads(line)
        if d.get("type") == "result":
            cost += d.get("total_cost_usd") or 0
            ms += d.get("duration_ms") or 0
        if d.get("type") != "assistant":
            continue
        who = d.get("parent_tool_use_id") or "dispatcher"
        agents.setdefault(who, {})[d["message"]["id"]] = d["message"].get("usage", {})
    rows = []
    for who, calls in agents.items():
        t = {k: sum(u.get(k, 0) for u in calls.values()) for k in
             ("input_tokens", "cache_creation_input_tokens", "cache_read_input_tokens", "output_tokens")}
        peak = max(u.get("input_tokens", 0) + u.get("cache_creation_input_tokens", 0)
                   + u.get("cache_read_input_tokens", 0) for u in calls.values())
        rows.append((who if who == "dispatcher" else "worker " + who[-6:], len(calls), peak, t))
    return rows, cost, ms


for path in sys.argv[1:]:
    rows, cost, ms = usage(path)
    print(f"{path}: cost ${cost:.2f}, {ms / 60000:.1f} min")
    for who, n, peak, t in rows:
        print(f"  {who:16} calls {n:3}  peak_ctx {peak:7}  cache_write {t['cache_creation_input_tokens']:8}"
              f"  cache_read {t['cache_read_input_tokens']:9}  input {t['input_tokens']:6}  output {t['output_tokens']:5}")
