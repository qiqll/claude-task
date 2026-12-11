import { expect, test } from 'claude-code/testing'

import { HEARTBEAT_WARM_PROMPT, heartbeatActPrompt } from './data'

const ROOT = '/proj'
const HEARTBEAT =
  `task 心跳：运行 cd '${ROOT}' && bash '/plugins/task/skills/loop/tick.sh'。` +
  '输出以 NOOP 或 WARM 开头 → 只回复「·」，不做别的；否则用 Skill 工具调用 task:loop，参数是「tick 」加上 tick.sh 的整行输出。'

const DISPATCHER = `${ROOT}/.claude/auto/dispatcher`

type Tick = { exitCode: number; stdout: string; deny?: string; runs: number }

/** The pool root, this session's id and tick.sh's answer — everything the gate reads, once per test. */
function mock(on: Parameters<Parameters<typeof test>[1]>[1], tick: Tick, dispatcher = 'sess-1') {
  const files: Record<string, string> = {
    [`${ROOT}/.claude/backlog.md`]: '# 任务待办池\n',
    [DISPATCHER]: dispatcher,
  }
  on('session.cwd', () => ({ value: ROOT }))
  on('session.id', () => ({ value: 'sess-1' }))
  on('clock.now', () => ({ value: Date.UTC(2026, 11, 11, 10, 0, 0) }))
  on('fs.exists', (_$, e) => ({ value: e.path in files }))
  on('fs.list', () => ({ value: [] }))
  on('fs.read', (_$, e) => (files[e.path] === undefined ? { deny: `ENOENT ${e.path}` } : { value: files[e.path] }))
  on('process.run', () => {
    tick.runs += 1
    if (tick.deny) return { deny: tick.deny }
    return { value: { exitCode: tick.exitCode, stdout: tick.stdout, stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
  })
  // Core: the prompt enters as it is. The plugin's hook above may rewrite it or drop it.
  on('prompt.submit', (_$, e) => ({ text: e.text }))
}

const heartbeat = { text: HEARTBEAT, origin: { kind: 'scheduled-trigger' as const }, wait: false }

test('an idle heartbeat is dropped before any turn starts', async ($, on) => {
  const tick: Tick = { exitCode: 0, stdout: 'NOOP 空闲\n', runs: 0 }
  mock(on, tick)
  expect(await $.prompt.submit(heartbeat)).toEqual({ drop: '· 空闲' })
  expect(tick.runs).toBe(1)
})

test('a worker running warm keeps the cache: one word, no skill', async ($, on) => {
  const tick: Tick = { exitCode: 3, stdout: 'WARM worker 正常（T-071 OK out=1m tree=1m）\n', runs: 0 }
  mock(on, tick)
  expect(await $.prompt.submit(heartbeat)).toEqual({ text: HEARTBEAT_WARM_PROMPT })
})

test('ACT passes the prompt on with tick.sh already run', async ($, on) => {
  mock(on, { exitCode: 1, stdout: 'ACT report T-071\n', runs: 0 })
  expect(await $.prompt.submit(heartbeat)).toEqual({ text: heartbeatActPrompt('ACT report T-071') })
})

test('a usage error, a missing script and a failure to start all let the heartbeat through', async ($, on) => {
  const tick: Tick = { exitCode: 2, stdout: '用法: tick.sh [--mark-idle]\n', runs: 0 }
  mock(on, tick)
  expect(await $.prompt.submit(heartbeat)).toEqual({ text: HEARTBEAT })
  tick.deny = 'ENOENT bash'
  expect(await $.prompt.submit(heartbeat)).toEqual({ text: HEARTBEAT })
})

test('a prompt the person typed, or another scheduled job, is never gated', async ($, on) => {
  const tick: Tick = { exitCode: 0, stdout: 'NOOP 空闲\n', runs: 0 }
  mock(on, tick)
  // The same words typed by hand.
  expect(await $.prompt.submit({ ...heartbeat, origin: { kind: 'composer' } })).toEqual({ text: HEARTBEAT })
  // Another scheduled job in the same session.
  expect(await $.prompt.submit({ ...heartbeat, text: '/task:loop tick' })).toEqual({ text: '/task:loop tick' })
  expect(tick.runs).toBe(0)
})

test("a session that is not the loop's dispatcher leaves the heartbeat alone", async ($, on) => {
  const tick: Tick = { exitCode: 0, stdout: 'NOOP 空闲\n', runs: 0 }
  mock(on, tick, 'another-session')
  expect(await $.prompt.submit(heartbeat)).toEqual({ text: HEARTBEAT })
  expect(tick.runs).toBe(0)
})

test('a script that died with exit 1 and printed nothing lets the heartbeat through', async ($, on) => {
  mock(on, { exitCode: 1, stdout: '', runs: 0 })
  expect(await $.prompt.submit(heartbeat)).toEqual({ text: HEARTBEAT })
})

test('a heartbeat queued behind a running turn is not judged until its own turn', async ($, on) => {
  const tick: Tick = { exitCode: 0, stdout: 'NOOP 空闲\n', runs: 0 }
  mock(on, tick)
  expect(await $.prompt.submit({ ...heartbeat, turnId: 't-running' })).toEqual({ text: HEARTBEAT })
  expect(tick.runs).toBe(0)
})
