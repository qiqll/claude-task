/**
 * UI language: the dashboard's own words in Chinese or English. Pool data
 * (titles, notes) is shown as written; status values are translated as labels.
 */
import type { LoopStatus } from '../types'

export type Lang = 'zh' | 'en'

/** One locale tag (`zh-Hans-CN`, `zh_CN.UTF-8`, `en_US`) → a UI language, or null when it says nothing. */
export function langOf(tag: string | undefined | null): Lang | null {
  const t = (tag ?? '').trim().replace(/^"|"$/g, '').toLowerCase()
  if (!t || t === 'c' || t === 'posix' || t.startsWith('c.')) return null
  return t.startsWith('zh') ? 'zh' : 'en'
}

/** The first entry of `defaults read -g AppleLanguages` output, `(\n    "zh-Hans-CN",\n ...)`. */
export function firstAppleLanguage(output: string): string | null {
  return /^\s*"?([A-Za-z]{2,3}[-_A-Za-z0-9]*)"?,?\s*$/m.exec(output.replace(/^\s*\(\s*/, ''))?.[1] ?? null
}

/**
 * The setting wins unless `auto`; then LC_ALL (an explicit override), the OS's
 * own language list (macOS), LC_MESSAGES, LANG, and the runtime's locale.
 * The OS list comes before LANG: a terminal often says `en_US` on a Chinese system.
 * `env` is [LC_ALL, LC_MESSAGES, LANG].
 */
export function pickLang(setting: unknown, sources: { system?: string | null; env: (string | undefined)[]; runtime?: string }): Lang {
  if (setting === 'zh' || setting === 'en') return setting
  const [lcAll, lcMessages, lang] = sources.env
  return langOf(lcAll) ?? langOf(sources.system) ?? langOf(lcMessages) ?? langOf(lang) ?? langOf(sources.runtime) ?? 'en'
}

const STATUS_EN: Record<string, string> = {
  待开始: 'To do',
  进行中: 'In progress',
  待验证: 'To verify',
  待决策: 'Decision',
  阻塞: 'Blocked',
  打回: 'Rejected',
  已完成: 'Done',
  已取消: 'Cancelled',
}

export type Transition = { id: string; kind: 'new' | 'move'; status: string; title: string }

const zh = {
  title: '任务流水线',
  loop: {
    running: '运行中',
    waiting: '循环中·等待任务',
    halted: '已叫停',
    stopped: '已停止',
    idle: '空闲',
    uninitialized: '未初始化',
    stale: '疑似中断',
  } as Record<LoopStatus, string>,
  status: (s: string) => s,
  filters: { active: '活跃', todo: '待开始', verify: '待验证', decision: '待决策', blocked: '阻塞', all: '全部' } as Record<string, string>,
  noCurrent: '当前没有执行中的任务',
  inboxPending: (n: number) => `inbox 待合并 ${n} 条`,
  phase: (p: string) => `阶段 ${p}`,
  elapsed: (d: string) => `已运行 ${d}`,
  baseline: (sha: string) => `基线 ${sha}`,
  noTitle: '（backlog 中未找到标题）',
  halt: (n: string) => `断点：${n}`,
  deps: (d: string) => `依赖 ${d}`,
  /** Field labels of an expanded task row. */
  fields: { module: '模块', deps: '依赖', derivedFrom: '衍生自', acceptance: '验收', howToVerify: '怎么验', expiry: '到期', signs: '迹象', note: '备注' },
  noNote: '无备注',
  noHowToVerify: '未写验证步骤，按验收标准确认',
  pair: (k: string, v: string) => `${k}：${v}`,
  /** A 待验证 task against the timeout: days left, the due day, whether the dispatcher has warned. */
  hold: '需你亲自看，不会默认通过',
  expiry: (left: number, due: string, noticed: boolean) =>
    left > 1 ? `${left} 天后默认通过（${due.slice(5)}）` : left === 1 ? `明天默认通过（${due.slice(5)}）${noticed ? '，已预告' : ''}` : `已到期，下次检查时默认通过${noticed ? '' : '（先预告一天）'}`,
  agentRunning: '运行中',
  agentDone: '已结束',
  stopAfter: '（本任务后停机）',
  staleHint: '（调度会话可能已退出，说「继续」或 /task:loop 恢复）',
  retry: '重试',
  loading: '加载任务池…',
  noPool: '当前工作区（及上级目录）没有 .claude/backlog.md。',
  runInit: '运行 /task:init 初始化任务池。',
  delivered: (done: number, max: number | null) => (max !== null ? `已交付 ${done}/${max}` : `已交付 ${done}`),
  noprog: (n: number) => `无进展 ${n}`,
  currentTask: '当前任务',
  stats: {
    completion: '完成率',
    delivery: '交付率',
    firstPass: '一次通过',
    delivered7d: '7日交付',
    medianCycle: '中位周期',
    testShare: '测试占比',
    interventions: '人工介入',
    decisionWait: '决策等待',
    rollback: '回滚率',
    wip: '进行中',
    verify: '待验证',
    autoClosed: '免验关闭',
    archived: '已归档',
  },
  tasks: '任务',
  count: (n: number) => `${n} 条`,
  noneInFilter: '这个筛选下没有任务。',
  decisions: '待决策',
  decisionsExtra: (n: number) => `${n} 条 · 在会话里说「T-0NN 选 A」答复`,
  humanBlocks: '人工阻塞',
  agents: '子代理',
  runningCount: (n: number) => `${n} 运行中`,
  directAgents: (n: number) => `子代理 ${n} 个运行中`,
  sessionBusy: '会话执行中',
  dispatcherDeny: (rel: string) =>
    `自动循环运行中：调度员（本会话）不直接改项目文件，${rel} 不在可写范围（只允许 .claude/backlog.md、dev-plan.md、dev-progress.md、.claude/inbox/、.claude/auto/、.claude/worktrees/、.gitignore）。` +
    '要改代码就写 .claude/inbox/ 投递成任务、交给 worker；需要看代码派只读子代理。不要改用 Bash 或 MCP 文件工具绕过。' +
    '需求方坚持立刻手改时，先请需求方说「立刻停」让循环停机，或到另一个 worktree 里改。',
  dispatchDup: (task: string, nonce: string) =>
    `${task} 的口令 ${nonce} 已放行过一次，同一口令只派一次，这次调用已拦下。不要原样重试：` +
    '那次 Agent 调用拿到了 agentId / 输出文件 → worker 已派出，结束回合等通知（续做用 SendMessage）；' +
    '那次调用报错、被拒或被中断（没有 agentId）→ 没派出去，按 B6 换新 nonce 写进 current（started 改为现在）再派；拿不准就结束回合，心跳会以 ACT dispatch 叫你核对。',
  dispatchBusy: (worker: string) =>
    `已有 worker 在运行（${worker}），同一时间只派一个，这次调用已拦下。结束本回合，等它的完成通知；要给它补充信息用 SendMessage。`,
  dispatchUnregistered: (task: string, nonce: string, current: string) =>
    `派发 worker-${task} 前须先写 .claude/auto/current（task 与 nonce 要和 prompt 一致，phase=running），这次调用已拦下。` +
    `prompt 里的任务 / 口令：${task} / ${nonce}，current 里的：${current}。按 B7 先写 current 再派发。`,
  noAgents: '本会话还没有派发子代理。/task:loop 派出执行者后会出现在这里。',
  events: '最近流水',
  noEvents: '还没有运行记录。',
  footer: (sec: number) => `只读 · 每 ${sec}s 刷新 · 数据来自 .claude/backlog.md 与 .claude/auto/`,
  readTimeout: (sec: number) => `读取任务池超时（>${sec}s），已放弃本次读取`,
  readFailed: '读取失败，数据可能过期',
  autoCleared: (k: number) => `任务流水线：调度员上下文已自动清理（约 ${k}k token → 一条状态摘要）`,
  autoClearSkipped: '没找到任务池，不清理调度员上下文',
  retryHint: '面板里按 r 或再次运行 /task-dash 重试；仍失败请检查 .claude/backlog.md 是否可读',
  toast: (t: Transition) => `任务流水线：${t.id} ${t.kind === 'new' ? '新录入' : '→'} ${t.status}：${t.title.slice(0, 40)}`,
  countOf: (status: string, n: number) => `${status} ${n}`,
  cmdDescription: '任务流水线：全屏时右侧面板，否则输出完整快照；report [all] 只输出快照；inline 强制内嵌；off / on 隐藏或恢复状态行',
  statusOff: '已隐藏输入框下方的任务流水线状态行。',
  statusOn: '已恢复输入框下方的任务流水线状态行。',
  narrow: (cols: number, min: number) => `终端只有 ${cols} 列，停靠到右侧至少需要 ${min} 列`,
  notFullscreen: '当前不是全屏布局',
  openedDock: '任务流水线面板已在右侧打开（Esc 或 ctrl+x x 关闭）。',
  openedInline: '任务流水线面板已内嵌打开。',
  reportHint: (why: string) => `（${why}，所以输出了一次性快照，随对话滚动。右侧停靠：用全屏布局（CLAUDE_CODE_NO_FLICKER=1 claude）并把终端拉宽；/task-dash inline 临时内嵌面板）`,
  more: (n: number) => `… 另有 ${n} 条，/task-dash report all 查看全部`,
}

export type Strings = typeof zh

const en: Strings = {
  title: 'Task Pipeline',
  loop: {
    running: 'Running',
    waiting: 'Looping · waiting',
    halted: 'Halted',
    stopped: 'Stopped',
    idle: 'Idle',
    uninitialized: 'Not initialized',
    stale: 'Possibly interrupted',
  },
  status: s => STATUS_EN[s] ?? s,
  filters: { active: 'Active', todo: 'To do', verify: 'To verify', decision: 'Decision', blocked: 'Blocked', all: 'All' },
  noCurrent: 'No task is running',
  inboxPending: n => `inbox ${n} to merge`,
  phase: p => `phase ${p}`,
  elapsed: d => `running ${d}`,
  baseline: sha => `base ${sha}`,
  noTitle: '(title not found in backlog)',
  halt: n => `Breakpoint: ${n}`,
  deps: d => `depends on ${d}`,
  fields: { module: 'Module', deps: 'Depends', derivedFrom: 'Derived from', acceptance: 'Acceptance', howToVerify: 'How to verify', expiry: 'Due', signs: 'Signs of use', note: 'Notes' },
  noNote: 'No notes',
  noHowToVerify: 'No steps given; check against the acceptance',
  pair: (k, v) => `${k}: ${v}`,
  hold: 'needs your own look; no default pass',
  expiry: (left, due, noticed) =>
    left > 1 ? `passes by default in ${left} days (${due.slice(5)})` : left === 1 ? `passes by default tomorrow (${due.slice(5)})${noticed ? ', warned' : ''}` : `due; passes at the next check${noticed ? '' : ' (after a day\'s warning)'}`,
  agentRunning: 'running',
  agentDone: 'finished',
  stopAfter: ' (stops after this task)',
  staleHint: ' (dispatcher may have exited; say "continue" or run /task:loop)',
  retry: 'Retry',
  loading: 'Loading task pool…',
  noPool: 'No .claude/backlog.md in this workspace or its parents.',
  runInit: 'Run /task:init to create a task pool.',
  delivered: (done, max) => (max !== null ? `delivered ${done}/${max}` : `delivered ${done}`),
  noprog: n => `no progress ${n}`,
  currentTask: 'Current task',
  stats: {
    completion: 'Done',
    delivery: 'Delivered',
    firstPass: 'First pass',
    delivered7d: '7d delivered',
    medianCycle: 'Median cycle',
    testShare: 'Test share',
    interventions: 'Escalations',
    decisionWait: 'Answer wait',
    rollback: 'Rollbacks',
    wip: 'WIP',
    verify: 'To verify',
    autoClosed: 'Auto-closed',
    archived: 'Archived',
  },
  tasks: 'Tasks',
  count: n => `${n}`,
  noneInFilter: 'No tasks under this filter.',
  decisions: 'Decisions',
  decisionsExtra: n => `${n} · answer in chat, e.g. "T-0NN pick A"`,
  humanBlocks: 'Human blockers',
  agents: 'Agents',
  runningCount: n => `${n} running`,
  directAgents: n => `${n} subagent${n === 1 ? '' : 's'} running`,
  sessionBusy: 'session working',
  dispatcherDeny: rel =>
    `The task loop is running: the dispatcher (this session) does not edit project files, and ${rel} is outside what it may write (.claude/backlog.md, dev-plan.md, dev-progress.md, .claude/inbox/, .claude/auto/, .claude/worktrees/, .gitignore). ` +
    'To change code, drop a task in .claude/inbox/ for a worker; to read code, send a read-only subagent. Do not work around this with Bash or MCP file tools. ' +
    'If the user insists on a hand edit now, ask them to say "stop now" to halt the loop first, or edit in another worktree.',
  dispatchDup: (task, nonce) =>
    `Nonce ${nonce} for ${task} was already let through once; one nonce sends one worker, so this call was blocked. Do not retry it as is: ` +
    'if that Agent call returned an agentId / output file, the worker is out: end the turn and wait (resume only by SendMessage); ' +
    'if it errored, was declined or interrupted (no agentId), it never went out: make a new nonce as in B6, write it to current (started = now), then dispatch. Unsure: end the turn; the heartbeat calls you with ACT dispatch to check.',
  dispatchBusy: worker =>
    `A worker is already running (${worker}); one at a time, so this call was blocked. End the turn and wait for its completion notice; use SendMessage to tell it more.`,
  dispatchUnregistered: (task, nonce, current) =>
    `Write .claude/auto/current before sending worker-${task} (task and nonce matching the prompt, phase=running); this call was blocked. ` +
    `Prompt task / nonce: ${task} / ${nonce}; current has: ${current}. Per B7, write current first, then dispatch.`,
  noAgents: 'No subagents yet this session. Workers sent by /task:loop show up here.',
  events: 'Recent log',
  noEvents: 'No runs logged yet.',
  footer: sec => `Read-only · refreshes every ${sec}s · from .claude/backlog.md and .claude/auto/`,
  readTimeout: sec => `Reading the task pool timed out (>${sec}s); this read was dropped`,
  readFailed: 'read failed, data may be stale',
  autoCleared: k => `Task Pipeline: cleared the dispatcher's context (~${k}k tokens → one status digest)`,
  autoClearSkipped: 'No task pool found; the dispatcher context was not cleared',
  retryHint: 'Press r in the pane or run /task-dash again to retry; if it keeps failing, check that .claude/backlog.md is readable',
  toast: t => `Task Pipeline: ${t.id} ${t.kind === 'new' ? 'added as' : '→'} ${STATUS_EN[t.status] ?? t.status}: ${t.title.slice(0, 40)}`,
  countOf: (status, n) => `${STATUS_EN[status] ?? status} ${n}`,
  cmdDescription: 'Task pipeline: docked pane in fullscreen, otherwise a full snapshot; report [all] prints the snapshot; inline forces an inline pane; off / on hides or restores the status line',
  statusOff: 'Task pipeline status line hidden.',
  statusOn: 'Task pipeline status line restored.',
  narrow: (cols, min) => `The terminal is ${cols} columns wide; docking needs at least ${min}`,
  notFullscreen: 'Not in the fullscreen layout',
  openedDock: 'Task pipeline pane opened on the right (Esc or ctrl+x x closes it).',
  openedInline: 'Task pipeline pane opened inline.',
  reportHint: why => `(${why}, so this is a one-off snapshot that scrolls with the chat. To dock on the right, use the fullscreen layout (CLAUDE_CODE_NO_FLICKER=1 claude) and widen the terminal; /task-dash inline opens a temporary inline pane)`,
  more: n => `… ${n} more, /task-dash report all shows everything`,
}

export const STRINGS: Record<Lang, Strings> = { zh, en }

/** A status as written (`待验证✗验证失败`) in the UI language: base status translated, suffix kept. */
export function statusLabel(s: Strings, base: string, raw: string): string {
  const label = raw || base
  return label.startsWith(base) ? s.status(base) + label.slice(base.length) : s.status(label)
}
