<div align="center">

# claude-task

**Turn Claude Code from an assistant into a delivery team.**

Dump requirements into a backlog and walk away. A dispatcher hands each task to a fresh worker agent, re-runs your tests itself, and only calls it delivered when the machine agrees.

[中文](README.zh-CN.md) · [Website](https://qiqll.github.io/claude-task/) · [Changelog](CHANGELOG.md)

```text
/plugin install task --marketplace qiqll/claude-task
```

<img src="docs/promo/assets/x-1-hero.png" alt="claude-task: backlog in, reviewed and test-verified commits out" width="820">

<!-- Uncomment after adding docs/assets/demo.gif / 加入 GIF 后取消注释
<img src="docs/assets/demo.gif" alt="claude-task demo: add requests, run the loop, watch the pane update" width="820">
-->

</div>

## Why

**1. From assistant to team.** Your main session only does three things: listen, dispatch, accept. Implementation goes to a background worker with a fresh context, and review goes to `code-reviewer` / `security-analyst`. You talk to a project lead, not to an assistant too busy coding to listen.

**2. Every request is a ticket, delivered to engineering standards.** A casual request becomes a ticket with an ID, a priority and acceptance criteria. It then goes through implementation, a review gate and a test run by the dispatcher itself, lands in "to verify", and is archived after you confirm (or by the narrow rules [below](#to-verify-doesnt-pile-up)). Every step lives in plain Markdown in your repo, so it's traceable and diffable.

**3. Fully async: fire and forget.** No more staying in sync with the agent, and no more waiting for one thing to finish before asking for the next. Speak up any time in the session, or run `qtask "…"` from any terminal; the current task isn't interrupted. Anything that needs your call goes to a decision queue, and everything else keeps moving with the most conservative choice.

**4. Everything visible at a glance.** A side pane and a status line show what's running, what's done, what's left and what's waiting on you. A system notification, with the `qtask` reply command, fires when a task needs verification or a decision, gets blocked, or the loop stops. Completion rate, first-pass rate and median cycle time are included, plus escalations, answer wait and rollback rate.

<p align="center"><img src="docs/promo/assets/x-3-flow.png" alt="How it works: request, ticket, worker, review gate, dispatcher re-runs tests, to verify" width="820"></p>

### Guardrails that let you walk away

- **Doesn't trust the worker's word.** A task counts as done only after the dispatcher re-runs the tests itself.
- **Catches weakened tests.** Deleted cases, new skips and fewer assertions are detected automatically.
- **Freezes what "done" means.** At dispatch the task's priority, title, acceptance criteria, auto-acceptance tag and external check are fingerprinted. If they change before acceptance, the original comes back and the task waits for your decision.
- **Can demand red, then green.** Tag a task `验收方式：红转绿` and its new or changed tests are also run on the starting commit, where they must fail. A test that would have passed anyway doesn't prove the fix, so the delivery fails.
- **Watches for a dirty working tree.** Uncommitted files at dispatch get one reminder; the worker never touches or commits them. Set `**requireCleanTree：** on` in backlog.md and the loop pauses with a single decision instead; clean up, then reply `qtask -d T-0NN 已清理`.
- **Tells flaky tests from regressions.** A new failure is re-run on the delivery and on the starting commit (twice by default; `TASK_FLAKY_PROBE` in the `env` of `~/.claude/settings.json`, `0` turns it off). A test that flips is reported as flaky: not a failure, but the task waits for you instead of passing by default.
- **The dispatcher doesn't write code.** While a loop runs, a plugin hook refuses the main session's edits to project files (the pool and run directories excepted), so the work goes to a worker; writes the hook can't see (shell commands) are caught by the commit-attribution check.
- **Notices a stuck worker.** The heartbeat checks whether the worker is still writing output and still changing the repo. A worker that stalls is nudged once, then stopped and handled as a failure, instead of waiting for the 3-hour timeout. Both limits are set in backlog.md: `**watchdogGrace：** 40` (minutes after the nudge) and `**workerTimeout：** 180` (minutes from dispatch).
- **Doesn't invent work.** Issues a review turns up but the task doesn't fix are recorded as P3 "AI-derived, record only" and never dispatched until you raise their priority. The one exception is a security issue a reviewer rated High or Critical, which is queued no higher than its parent. A delivery that leaves any High / Critical finding unfixed is never closed without you.
- **Keeps the dispatcher lean.** Heartbeats are checked by a script first, rare rules load on demand, and a dispatcher past `autoClear` (default 100k tokens) is compacted to a status digest between turns. See [below](#keeping-the-dispatchers-context-small).
- **Asks first on high-risk choices.** Schema/migrations, auth/crypto, billing, data deletion, public APIs, deployment and dependencies: if there's more than one way to do it, it stops and lets you decide.
- **Rolls back failures.** Failed changes are reverted and kept under `refs/auto-failed/*` for review. A task that fails twice is marked blocked.
- **Stays off main and never pushes.** It stops on a `STOP` file, when the task or time budget runs out, or after three rounds without progress.

<p align="center"><img src="docs/promo/assets/x-4-guardrails.png" alt="Five guardrails" width="820"></p>

> A typical day: before logging off, dump your pending requests and run `/task:loop`. Next morning, review a batch of tasks in "to verify" and answer a few decisions.

## Install

In a Claude Code terminal session, type:

```text
/plugin install task --marketplace qiqll/claude-task
```

Answer `y` to `Add marketplace?`, pick an install scope (user is recommended), then **start a new session**.

If your Claude Code version doesn't accept that form, use the two-step equivalent:

```text
/plugin marketplace add qiqll/claude-task
/plugin install task@claude-task
```

### Get started

In a new session, inside a git repo:

```text
/task:init                          # create the task pool in your project root
/task:add add CSV export to orders  # plain language; several requests at once is fine
! git switch -c tasks && git add .claude .gitignore && git commit -m "chore: task pool"
/task:loop                          # start the loop
```

The third line moves you off `main` and commits the task pool: the loop never runs on `main`/`master` and won't start while the backlog files have uncommitted changes (it never commits your drafts for you). The `!` prefix runs it as a shell command inside Claude Code; running it in your own terminal works too.

### Update

Third-party marketplaces don't auto-update by default. To get a new version:

```text
/plugin marketplace update claude-task
```

Then update the task plugin from the `/plugin` menu (or run `claude plugin update task@claude-task` in a shell) and start a new session. You can also turn on auto-update for `claude-task` under `/plugin` → Marketplaces. **Don't upgrade while a loop is running** (see below).

## Commands

| Command | What it does |
|---|---|
| `/task:init` | Creates the task pool in the project root: `.claude/backlog.md` / `dev-plan.md` / `dev-progress.md` plus the `inbox/` and `auto/` runtime directories |
| `/task:add <request>` | Turns a plain-language request into a ticket (ID, priority, acceptance criteria). Records only; doesn't implement |
| `/task:next [T-NNN]` | Manual single step: implements one task → review gate → commit → "to verify", then stops |
| `/task:loop [max=10] [hours=8]` | Autonomous loop: the main session only dispatches; each task goes to a background worker (`/task:auto`) and is accepted after the tests are re-run |
| `/task:status [T-0NN]` | Overview: counts per priority, decisions, blockers, suggested next step. With an ID: that task's timeline (dispatch/delivery log lines, commits, derived tasks, `refs/auto-failed/*`, decision answers) |
| `/task:reflect [--since YYYY-MM-DD]` | Looks back over the run log, git history and pool: finds problems that keep coming back and proposes structural fixes (a script check, test or hook rather than more prose), plus written rules a script already enforces and can go. Read-only; what you approve is recorded as tasks |
| `/task-dash [report [all]\|inline\|off\|on]` | Opens the side pane in fullscreen layout; otherwise prints a full snapshot into the conversation. `report all` lists every task; `off`/`on` hides or restores the status line |
| `qtask "…"` | Sends a task or decision to a running loop from your own terminal (separate install, see below) |

States: `To do → In progress → To verify → Done`, with side states `Blocked` / `Decision` / `Rejected`. A task's finished state is "to verify"; it's archived after you confirm, apart from the cases below.

### "To verify" doesn't pile up

- **Closed without review**: a task that passes machine acceptance and only touched tests, or was tagged `验收方式：自动` (auto acceptance) when it was added, is archived straight away and skips "to verify". The tag is for P2 / P3 only, and only when commands can fully judge the result and nothing a user sees changes. A task also closes this way when the worker turned every command-checkable part of the acceptance into tests, the dispatcher's rerun passes, and nothing is left for a person to judge (no UI files changed, no behavior choices the worker made on its own, not P0).
- **You only see what needs a person**: the worker's report splits checks into machine-checkable (what `TEST_CMD` covers; the dispatcher reruns it) and needs a person (looks, wording, state outside the repo, choices made for you). For a task that goes to "to verify", "how to verify" lists only the steps for a person, not the commands the dispatcher already ran.
- **Default pass on timeout**: a task left in "to verify" for 7 days with no rejection passes by default and is archived. All tasks due the next day are announced in one notification the day before. Set the number of days on the `**待验证超时：**` line of the backlog; `0` turns this off. Older tasks get their start date from their commits on the first check, and are also announced before they close. Changes in high-risk areas, changes to tests, flaky tests, and tasks whose note says `默认通过：否` (no default pass) never pass by default.
- **Evidence outside the repo**: when done depends on a shared staging, another repo or a deployed service, `/task:add` writes `外部验证：<what to check>` (external check) and `默认通过：否`. Re-running tests on the starting commit can't prove it, so you close it yourself, with the check listed first in "how to verify".
- **Reject any time**: `qtask -d T-0NN "打回：…"` reopens a task even after it's archived. The archive records how each task was closed: by you, by auto acceptance, or by timeout; a loop delivery also records its starting commit, definition fingerprint, test verdict and the tail of the test output. The pane's "Auto-closed" tile counts tasks nobody looked at, and they're left out of the first-pass rate.
- **Cheap to confirm**: every task in "to verify" has a "how to verify" note (≤3 steps, a command or URL first), shown in the pane card and in `/task:status`. To confirm in bulk, use `qtask --pass` (all), `qtask --pass --except T-x`, or `qtask -d T-1,T-2 通过`.
- **Look first where it matters**: the expiry notice, `/task:status` and the pane's "to verify" filter list tasks with no sign of use and a user-visible change first, and tasks already built on by a later delivery (✓) last. Signs come from git only (a later task changed the same files, or a dependent or derived task was delivered). This changes the order, never whether a task closes.

`/task:loop` needs a git repo (it records the starting SHA and accepts by commit). `/task:next` commits too, so it also needs one; only `/task:add` and `/task:status` work without git. Don't upgrade the plugin while a loop is running: skill paths include the version number, so an upgrade makes the running loop lose its scripts.

### qtask (optional)

The plugin's `bin/` is only on the PATH of Claude's Bash tool, not your own terminal. To send tasks from your terminal, install a copy:

```sh
curl -fsSL https://raw.githubusercontent.com/qiqll/claude-task/main/plugins/task/bin/qtask -o ~/.local/bin/qtask && chmod +x ~/.local/bin/qtask
qtask -h
```

You can skip it: saying "add a task: …", "T-0NN pick A" or "pass all but T-0NN" in the dispatcher session does the same thing.

### Notifications

The loop sends a system notification when a task lands in "decision", "to verify" or "blocked", and when the loop stops: once per event, at most 100 characters, with the `qtask` command to reply. Moments that need nothing from you, such as a dispatch or going idle, stay quiet. By default it uses `osascript` on macOS and `notify-send` on Linux; set these under `env` in `~/.claude/settings.json` to change that:

| Variable | Effect |
|----------|--------|
| `TASK_NOTIFY=off` | No notifications |
| `TASK_NOTIFY_CMD="<command>"` | Another channel: the command gets the title and message appended as two arguments (your own ntfy / Slack script, say); it gets 10 seconds; don't end it with a `#` comment or `&` |

### Keeping the dispatcher's context small

Workers start fresh for every task and their context is dropped when they finish; the dispatcher session lives as long as the loop, so the plugin keeps it small:

- **Quiet heartbeats.** Every 4 minutes the heartbeat runs `tick.sh`, which makes the checks a script can make (report in, watchdog, new drops, pool changed, expiry check due). The call is decided before the prompt reaches the model: when there is nothing to do the turn is dropped — no model request, nothing added to the conversation; while a worker runs or just after the loop went idle one `·` keeps the cache warm; only real work loads the loop's rules. Two hours idle and the loop stops itself (`idleStop` changes that).
- **Rules on demand.** Rarely used branches (recovery, failures and rollback, derived tasks, the watchdog, a dirty tree at dispatch, unusual test verdicts) sit in their own files and are read only when reached. Rules several skills share (high-risk domains, reviewers, picking a task, tagging assumptions) live once in `plugins/task/shared/`. The acceptance checks other than the test run come back from `accept_checks.sh` as one line each.
- **No full backlog reads.** Picking a task reads `pool.sh`'s list of open tasks without their notes (about a fifth of the backlog); a single row is read by line number when it is edited. Delivery notes keep only the assumptions you'd see in the result; the rest go into the evidence that is archived with the task.
- **Auto clear.** Between turns, when the loop is running or waiting, this session is its dispatcher, it is only waiting (no task, or a worker running), and the context is past the `autoClear` setting (default `100k` tokens; `60k`, `150k`, or `off` in `/config`), the plugin compacts the conversation down to a status digest plus whatever you asked for that is not in a file yet. The dispatcher then reloads the rules with `/task:loop resume-after-clear` and carries on from the files. A compaction Claude Code starts itself also ends with the same digest. Mid-acceptance, halted, or in any other session, nothing is cleared.

## Pane and status line

**How to open it**

| You want | Do this |
|---|---|
| Live pane docked on the right (tall layout) | Start Claude Code in the fullscreen layout, `CLAUDE_CODE_NO_FLICKER=1 claude`, widen the terminal to at least 110 columns, then run `/task-dash` |
| Full snapshot in the conversation (wide layout) | Run `/task-dash` in the normal layout, or `/task-dash report` anywhere (`report all` lists every task) |
| Interactive pane without fullscreen | `/task-dash inline`; `Esc` closes it |
| Hide or restore the status line | `/task-dash off` / `/task-dash on` |

Docked on the right in the fullscreen layout, next to the conversation:

<p align="center"><img src="docs/promo/assets/dash-dock-en.png" alt="/task-dash pane docked beside the conversation, demo task pool" width="820"></p>

The pane on its own: current task, metric tiles, filterable tasks (click a row for its acceptance criteria), decisions, human blockers, agents, recent log:

<p align="center"><img src="docs/promo/assets/dash-pane-en.png" alt="/task-dash side pane, demo task pool" width="480"></p>

Without fullscreen, `/task-dash` prints the same content as a wide text snapshot:

<p align="center"><img src="docs/promo/assets/dash-wide-en.png" alt="/task-dash full snapshot, wide layout, demo task pool" width="820"></p>

<sub>Demo task pool. The pane images are illustrations drawn after the real pane's layout; the text snapshot is real plugin output.</sub>

| Where | Shows | Controls |
|---|---|---|
| Status line under the input | `Task Pipeline ● Running · T-071 title · 12m · To verify 2 · Decision 1 · /task-dash` | `/task-dash off` / `on` |
| Side pane | Loop state, current task, metrics, filterable task list, decisions, human blockers, agents, recent log | `/task-dash` opens it; `ctrl+x tab` focuses, `r` refreshes, `Esc` or `ctrl+x x` closes |
| Toasts | Fire when a task enters to verify / decision / blocked | — |

**Docking on the right needs Claude Code's fullscreen layout** and a terminal at least 110 columns wide:

```sh
CLAUDE_CODE_NO_FLICKER=1 claude      # or export it in ~/.zshrc
```

Otherwise `/task-dash` doesn't push a pane above the input and cover your output. It prints the full snapshot (current task, metrics, task list, decisions, human blockers, agents, recent log) as command output in the conversation, where it scrolls with the chat and uses no model tokens. For an interactive pane anyway, use `/task-dash inline`; `Esc` closes it.

### Interface language

The pane, status line and toasts follow your OS language (Chinese systems get Chinese, everything else English). Order of precedence: the plugin's `language` setting → `LC_ALL` → macOS preferred language → `LC_MESSAGES` → `LANG` → runtime locale. The system language wins over `LANG` because terminals often set `en_US` on a Chinese system; `LC_ALL` is an explicit override, so it comes first.

To pin a language, set the task plugin's `language` to `zh` or `en` in `/config`. Task pool content (titles, notes) is shown as written, not translated.

### Metrics

| Metric | Definition |
|---|---|
| Done | archived / (archived + open tasks) |
| Delivered | (archived + to verify) / same |
| First pass | share of tasks delivered in run.log that were never rejected (per task): no `REJECTED` line (a rejection still counts after the redispatch); for an older log without them, no `打回` redelivery and not in 打回 now |
| 7d delivered | `DONE→` events in run.log over the last 7 days |
| Median cycle | median time from `DISPATCH` to the result event in run.log |
| Test share | time the dispatcher's acceptance test run took (`testsec=` on the run's `EVIDENCE` line, or `TESTTIME` for a run that failed: delivery run, baseline and reruns) / those runs' `DISPATCH` → result time. The worker's own test runs are not in it, so it is a lower bound. A high share in your project says the test suite is worth speeding up |
| Escalations | runs in run.log that ended in 待决策 / 阻塞, plus rejections (`REJECTED` lines; for a task with none, from an older log, its `打回` redeliveries plus one while it is in 打回 after a delivery). Only worker runs and answers merged by the loop count |
| Answer wait | median time from a run ending in 待决策 to its answer (the task's next `DECIDED` line, or with none its next `DISPATCH`, queueing included); unanswered ones are not counted |
| Rollbacks | `ROLLBACK` lines (FAILED runs actually reset to their start, kept as `refs/auto-failed/*`; one left in place does not count) / all ended runs |
| Possibly interrupted | the loop is running or waiting but has had no activity for 3 hours (while a worker runs with `workerTimeout` above that: the timeout plus 30 minutes), or is more than 3 hours past its time budget |

## Files

```text
.claude/
├── backlog.md        # P0–P3 tasks, decisions, human blockers, ID rules (your entry point)
├── dev-plan.md       # schedule and in-progress tasks, maintained by the AI
├── dev-progress.md   # archived tasks (### T-NNN)
├── inbox/            # drops from qtask / the dispatcher, merged by the loop
└── auto/             # current / session / run.log / STOP (runtime, gitignored)
```

## Review gate and specialist agents

Before delivering, `/task:next` and the worker send the change to `code-reviewer`, plus `security-analyst` when it touches auth, user input, uploads or crypto. Reviewers are asked only for problems the change introduces, with a reproduction for each High / Critical; the worker reruns those before fixing, and reports the ones it can't reproduce instead of fixing them (security findings excepted). If those agents aren't installed, the skills use a `general-purpose` subagent for the same read-only review. If your project's `CLAUDE.md` defines a stricter gate or test scope, the project wins.

**Models.** In `/config`, the task plugin's `workerModel` sets the model the loop's workers run on and `reviewerModel` the one for the reviews a worker asks for (`inherit`, `opus`, `sonnet`, `haiku`, `fable`; default `inherit`: the agent's own definition decides, then the session). A setting other than `inherit` also overrides a `model:` in your reviewer agent's file; a model the call names itself still wins. A cheaper worker saves cost or quota on routine tasks; a reviewer on a different model than the worker catches mistakes the worker's model shares. The review the dispatcher runs for a worker that can't send subagents uses the session's model. If the chosen model can't start, the agent starts on the session's model and the pane shows a toast; if it starts but fails on its first request, that counts as a failed worker, so set it back to `inherit`. Reasoning effort is not set per agent.

## Migrating from the old version

If you used local `~/.claude/skills/task-*` or `task-dash@claude-task-dash`:

```sh
claude plugin uninstall task-dash          # old pane plugin, if installed
rm -rf ~/.claude/skills/task-{init,add,next,loop,auto,status}
```

Then change `/task-add`, `/task-next`, `/task-loop`, `/task-status` in your project or global `CLAUDE.md` to `/task:add` and so on. The task pool format is unchanged, so an existing `.claude/backlog.md` works as is.

## Development

```sh
claude plugin validate plugins/task
claude plugin test plugins/task
bash tests/verify_tests_xdist.sh     # verify_tests.sh parsing of pytest-xdist output
bash tests/verify_tests_entry.sh     # verify_tests.sh baseline with a new entry script
bash tests/demo_sandbox_test.sh     # demo GIF tooling (docs/promo/demo)
bash tests/launch_channels_test.sh  # LAUNCH.md §6 channel table vs. research file
bash tests/launch_schedule_test.sh  # LAUNCH.md §7 schedule / ref params, docs/promo/traffic.sh
bash tests/submissions_test.sh     # docs/promo/submissions.md fields vs. channel forms
bash tests/release_version_test.sh  # plugin.json version vs. CHANGELOG and promo docs
bash tests/pool_test.sh             # pool.sh open-task list used to pick tasks
bash tests/evidence_test.sh         # accept_checks.sh --evidence keeps all assumptions
bash tests/auto_accept_test.sh      # auto_accept.sh: auto-acceptance rules a / b / c
bash tests/reflect_data_test.sh     # reflect_data.sh: /task:reflect signal summary
bash tests/note_clauses_test.sh     # note clauses: separators inside backticks don't split
claude --plugin-dir plugins/task     # load from source
```

This repo manages itself with the same task pool; see `.claude/`.

## License

MIT
