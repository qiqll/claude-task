#!/usr/bin/env python3
"""Token usage of a headless /task:loop run, from its stream-json output.

Usage: python3 docs/reports/loop_usage.py <out.jsonl> [<out.jsonl> ...]

Session totals (cost, tokens) come from the last `result` event: its
`total_cost_usd` and `modelUsage` are cumulative for the session, so they are
read once, never summed. They include every agent, reviewers too.

The per-agent rows read the assistant messages in the stream (each message
counted once; a worker is one Agent tool call, by parent_tool_use_id). Agents a
worker sends itself (its code-reviewer) do not appear in the stream, so the rows
do not add up to the totals. Output tokens are left out of the rows: the stream
carries only the first chunk's count. peak_ctx is the largest input of any one
call, what that agent held at its fullest.
"""
import json
import sys


def read(path):
    agents, results = {}, []
    for line in open(path, encoding="utf-8"):
        if not line.startswith("{"):
            continue
        d = json.loads(line)
        if d.get("type") == "result":
            results.append(d)
        elif d.get("type") == "assistant":
            who = d.get("parent_tool_use_id") or "dispatcher"
            agents.setdefault(who, {})[d["message"]["id"]] = d["message"].get("usage", {})
    return agents, results


for path in sys.argv[1:]:
    agents, results = read(path)
    last = results[-1] if results else {}
    model = {k: 0 for k in ("inputTokens", "outputTokens", "cacheCreationInputTokens", "cacheReadInputTokens")}
    for usage in (last.get("modelUsage") or {}).values():
        for k in model:
            model[k] += usage.get(k, 0)
    minutes = sum(r.get("duration_ms") or 0 for r in results) / 60000
    print(f"{path}: cost ${last.get('total_cost_usd') or 0:.2f} over {len(results)} turns, {minutes:.1f} min of turns")
    print(f"  session  cache_write {model['cacheCreationInputTokens']:9}  cache_read {model['cacheReadInputTokens']:9}"
          f"  input {model['inputTokens']:7}  output {model['outputTokens']:7}")
    for who, calls in agents.items():
        name = who if who == "dispatcher" else "worker " + who[-6:]
        write = sum(u.get("cache_creation_input_tokens", 0) for u in calls.values())
        read_ = sum(u.get("cache_read_input_tokens", 0) for u in calls.values())
        peak = max(u.get("input_tokens", 0) + u.get("cache_creation_input_tokens", 0)
                   + u.get("cache_read_input_tokens", 0) for u in calls.values())
        misses = sum(1 for u in calls.values() if u.get("cache_read_input_tokens", 0) == 0)
        print(f"  {name:16} calls {len(calls):3}  peak_ctx {peak:7}  cache_write {write:8}  cache_read {read_:9}  full_misses {misses}")
