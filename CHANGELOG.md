# Changelog

All notable changes to the `task` plugin. Versions follow [semver](https://semver.org/); the version in `plugins/task/.claude-plugin/plugin.json` is what Claude Code uses to detect updates.

## Unreleased

- Dirty working tree at dispatch (from dsh-task-suite 1.2.4): before registering a task the dispatcher lists uncommitted files with `accept_checks.sh --dirty`, leaving out the three pool files. With uncommitted files it still dispatches but adds one reminder to its message, once per set of files (remembered in `.claude/auto/dirty-warned`). When backlog.md has `**requireCleanTree：** on` it doesn't dispatch: the picked task goes to 待决策 with one row ("派发前工作区有未提交文件…", its previous status kept in the note, one notification per pause), and while that row is open no other task gets another one; the loop idles. Cleaning the tree alone doesn't wake the loop: reply `qtask -d T-0NN 已清理`. The row is also released when a later dispatch finds the tree clean or the switch off. The `/task:init` backlog template has the line, off by default.
- Red then green (from dsh-task-suite 1.2.4–1.2.5): a task whose note has `验收方式：红转绿` must ship tests that fail on the starting commit. `accept_checks.sh` prints `REDGREEN yes|no` from the definition frozen at dispatch or the current row (either one is enough, so deleting the tag doesn't switch it off; `--def` now freezes every `验收方式：` clause, so `自动` and `红转绿` can both be set), and the dispatcher then runs `verify_tests.sh --red-green`. After the usual `PASS` / `PASS_PREEXISTING` / `FLAKY`, the script copies the delivery's added or changed test files (and `conftest.py`, test configs such as `pytest.ini` / `package.json` / `vitest.config.*`, and the `TEST_CMD` entry script: only the first script after the interpreter, never an argument, which may be the fixed source) onto a second worktree of the starting commit (content as committed in HEAD; a directory that leads outside the worktree through a symlink is refused) and runs the command there without bytecode and with `__pycache__` / `.pytest_cache` cleared. It passes when at least one failure there belongs to a changed test file (`file::case` for pytest, `file > case` for vitest; a bare case name only when one test file changed and the name is on an added line of it), isn't among the plain baseline's failures, and isn't a pytest `ERROR` (setup / fixture error), and, unless `TASK_FLAKY_PROBE=0` or the budget is spent, fails again on a second overlay run; the cases are listed as `REDGREEN:` and kept in the evidence, after the delivery's tail and the overlay run's. Otherwise: `FAIL_NOT_RED` (no test changed, still green, only failures the start already had, or failures in other files) is a failure; `RED_GREEN_AMBIGUOUS` (bare names with several test files changed, file-level failures only, paths that only match by file name, no case names) goes to 待决策 once per task and counts as `FAIL_NOT_RED` the second time; a collection error on the start (pytest's `ERROR collecting` / `ImportError while importing test module` / `errors during collection`, `collected 0 items`, vitest's `Failed to load url`, node's top-level `ERR_MODULE_NOT_FOUND`) is `FAIL_UNPARSED`, while an `ImportError` raised inside a test case counts as red; a `cd` outside the project is `UNVERIFIABLE` even when the delivery passes. `accept_checks.sh` trusts `.claude/auto/def` only when its fingerprint matches the task's `def_hash`. A task already dispatched with two `验收方式：` clauses before this change reads as `DEF DRIFT` once. `/task:add` writes the tag only when you ask for it; `/task:auto` tells the worker how to make such tests fail on the start. `tests/verify_tests_redgreen.sh` covers the cases with throwaway repos.
- Test time: `verify_tests.sh` prints `TIME: total=…s run=…s base=…s rerun=…s` (whole script, delivery run, baseline, flaky reruns) just before the verdict and keeps it in the evidence file. `accept_checks.sh --evidence` adds `testsec=<total>` to the `EVIDENCE` line and the time to the evidence header; when the verdict is anything else, `accept_checks.sh --testtime` logs a `TESTTIME testsec=<total>` line before dropping the evidence, so failed and timed-out acceptance runs (often the slowest) count too. The dispatcher reads the last 16 lines of `verify_tests.sh` now. The pane and `/task:status` show **Test share**: acceptance test time over task time, for runs that have it. It tells you whether a project's test suite is what slows the loop down.
- Green baseline cache: when the delivery run passes and the tree was clean before it (the backlog, dev-plan and dev-progress aside), `verify_tests.sh` records the command against a fingerprint of HEAD's file tree without those three files, so the dispatcher's docs commits leave it unchanged. The clean check ignores the user's `status.showUntrackedFiles` / submodule settings, and nothing is recorded if a tracked file changed during the run. Entries are kept in `.claude/auto/green` and count only within the current `/task:loop` run and for 12 hours. At dispatch the loop runs `verify_tests.sh --green` and passes the commands still green on the starting code to the worker, which skips its own baseline run (`/task:auto` Step 1.4) when its command is the same, or for a path-based runner like pytest, the same `cd`, runner and options over paths inside the green one's. A worker that skipped and then sees a failure runs the baseline on START_SHA before treating it as new. That saves one test run per task. Acceptance is unchanged: the dispatcher still compares against its own baseline on the starting commit.
- Workers run only the related tests while developing: `/task:auto` Step 3 says to run just the test files the task changed or added (and the ones that test the changed modules) while iterating, and the full `TEST_CMD` scope once, at Step 4.3 after the review fixes. Coverage rules for `TEST_CMD` and the dispatcher's rerun are unchanged. Parallel runs such as `pytest -n auto` are used only when the project's `CLAUDE.md` test command already has them; workers don't add pytest-xdist themselves. The `CLAUDE.md` snippet from `/task:init` now has a test command line with that hint. A `TEST_CMD` with `-n` must name its paths and can't use `-x` / `--maxfail` (where parallel workers stop is random, so the baseline comparison would report false new failures) or turn off the short test summary. `verify_tests.sh` also reads failures from xdist's `-v` progress lines (`[gw0] [ 42%] FAILED …`), so `-rN` with `-v` still compares by test name; xdist output with no test names at all is `FAIL_UNPARSED` rather than a signature comparison, since the failure details come out in worker finish order. Step 1.4 says the baseline covers the full `TEST_CMD` scope, not just the files run while developing. `tests/verify_tests_xdist.sh` covers this with trimmed pytest 8 + xdist 3.8 output: summary and progress lines, order changes, a crashed worker, and both no-summary cases.

## 0.3.15 — 2026-12-07

Acceptance follow-ups from dsh-task-suite 1.2.3–1.2.5:

- Flaky tests: when the delivery shows a failure the starting commit doesn't have, `verify_tests.sh` re-runs the delivery and the baseline `TASK_FLAKY_PROBE` times (default 2, `0` off, at most 5; reruns don't write bytecode). Only firm evidence makes a case `FLAKY`: a delivery rerun that passes as a whole, a delivery rerun where the case is missing from the failures and the run is known to have reached it (named cases, no `-x` / `--maxfail` / `--bail`, no `stopping after` / `Interrupted`), or the same case (or, without case names, the same error signature) failing on the baseline. Reruns stop within `TASK_VERIFY_BUDGET` seconds (default 540, inside the Bash tool's 10-minute limit); cases left without evidence count as stable. The baseline worktree and temp files are removed even when the script is killed. If every new failure is flaky the verdict is `FLAKY <n>`: not a failure and no `noprog`, but the delivery run was red, so the task goes to 待验证 with `⚠ flaky 测试：…`, which is never auto-accepted or passed by timeout (pane, `/task:status` and VERIFY §3 treat it as a hold). Stable failures still give `FAIL_NEW`, now listing only those. A rerun that times out is `FAIL_TIMEOUT`; one that fails without parseable cases is `FAIL_UNPARSED`.
- `TEST_CMD` with `cd` outside the project: a failure can't be compared on the starting commit, so the verdict is `UNVERIFIABLE` and the task goes to 待决策 without counting as a failure. An absolute `cd` inside the project is turned into a relative one, so the baseline runs in the same directory. A passing run is `PASS` as before. The worker is told to `cd` into project directories only.
- Frozen task definition: at dispatch `accept_checks.sh --def T-0NN` saves the task's priority table, title, `验收：`, `验收方式：`, `外部验证：` and `默认通过：` clauses (either colon) to `.claude/auto/def` and returns a fingerprint (`def_hash` in `current`). Acceptance prints `DEF OK | NONE | DRIFT | MISSING`; on drift or a deleted row the dispatcher restores the definition and, if the tests pass, sends the task to 待决策 with `默认通过：否`. A row `--def` can't find is not dispatched. When checks disagree, the heaviest outcome wins: FAILED > 待决策 > 待验证 > 已完成. Auto acceptance rule (b) also needs the report's `ACCEPTANCE` to match the backlog's.
- External check: `/task:add` writes `外部验证：<what to check>` plus `默认通过：否` when done depends on something outside the repo (staging, another repo, a deployed service). Such a task is never auto-accepted or passed by timeout (an `外部验证：` clause holds it by itself, even without `默认通过：否`), never gets `验收方式：自动`, and the worker puts the check first in `VERIFY`. Semicolons inside acceptance criteria are written as commas so a criterion stays one clause.
- Acceptance evidence: `verify_tests.sh` takes an optional 4th argument and saves the delivery run's last 15 lines and verdict there; `accept_checks.sh --evidence` combines them with the starting commit and definition fingerprint into `.claude/auto/evidence/T-0NN.md` (the output indented, so it can't break the record) and logs one `EVIDENCE` line in `run.log`; rerunning it is safe. Archiving (any way of closing) copies it into the `dev-progress.md` record as `**验收证据：**`.

## 0.3.14 — 2026-12-04

The dispatcher no longer grows with every heartbeat and task:

- Heartbeats run `skills/loop/tick.sh` first. It makes the checks a script can make (report produced, 3-hour timeout, watchdog, new inbox drops, pool changed since the dispatcher went idle, expiry check due) and prints `NOOP …` or `ACT <reason>`; only `ACT` loads the loop skill. The heartbeat prompt changed: an old `/task:loop tick` job swaps itself for the new one on its next run. A watchdog `OK` now clears `nudged` / `watch_ok` in the script. On going idle the dispatcher records the pool's fingerprint (`.claude/auto/idle-sig`).
- Acceptance: `skills/loop/accept_checks.sh` runs the commit attribution, scope, leftover, test-weakening and high-risk checks in one go, one conclusion line each, plus `ONLY_TESTS` for auto acceptance rule (a). A `package.json` / `pyproject.toml` change counts as high-risk only when a dependency table or a lock file changed; a file it cannot parse counts. An empty range is now a failure.
- The loop skill reads its rare branches on demand: `RECOVERY.md` (resuming, setup, the 待决策 template), `OUTCOMES.md` (non-DONE results, rollback, derived tasks) and `WATCHDOG.md`. Rules unchanged.
- Auto clear (setting `autoClear`, default `100k`; `60k`, `150k`, `off`): between turns, when the loop is running or waiting, this session is its dispatcher and it is only waiting on a worker or for work, a context past the limit (or past 70% of a smaller window) is compacted to a status digest plus anything the requester asked for that is not in a file yet, and a toast says so. The next message has the dispatcher reload the rules with `/task:loop resume-after-clear`. A compaction Claude Code starts between turns in a dispatcher session also ends with the digest (mid-turn its own summary stands alone); your own `/compact` gets the state without the reload hint. Never mid-acceptance, halted, or in another session. Settings under `20k` read as the default.
- A loop started through the Skill tool (you said 开始 / 继续) now names its session the dispatcher, as a typed `/task:loop` does.
- Worker: quiet test runs and `Explore` for wide searches, to last the whole task.
- Counters that decide a failure now live in `current`, so a clear cannot reset them: `reject_n` (a second `REJECT_CMD` fails the task), `resume_n` (at most two resumes after an infrastructure break), and `report_seen`, so a heartbeat in `review_pending` waits for the worker's new report instead of picking up the old one again. The code review in `GATE_PENDING_REVIEW` runs in the foreground.
- `accept_checks.sh --dirty` records the files dirty at dispatch, so paths with non-ASCII names compare correctly (a hand-made `git status --porcelain` list escapes them). Commit lists like `abc1234（feat: …）, def5678` are read correctly. Without a TOML parser (the Python 3.9 macOS ships), `pyproject.toml` dependency tables are compared as text, so a version bump is not a dependency change.
- The idle fingerprint includes the pool files' git status, so committing a draft unchanged still wakes the loop. A heartbeat that points at an older plugin version is replaced; an unknown `phase` goes to 待决策 and stops the loop.

## 0.3.13 — 2026-11-19

- Derived tasks are now always recorded as P3 「AI 衍生 P3，只录不做」 and are never dispatched; raise the priority yourself to have one done. The only exception is a security issue a reviewer rated High or Critical: the worker's `DERIVED` line now carries `级别 安全 High|安全 Critical|一般`, and a task is queued as before (no higher than its parent) only when it is marked as a security High/Critical issue and its source is a reviewer finding ID. A baseline repair after `BASELINE_RED` follows the same rule, so the blocked task waits until you raise that repair task's priority; the loop asks you in 待决策 and notifies you, and a red baseline no longer counts toward the no-progress stop. A security exception needs the reviewer's own wording in the report. A delivery that leaves any High / Critical finding unfixed (security or not) is never auto-accepted or passed by timeout. A derived task you move out of the P3 table is dispatched even if its 只录不做 note is still there.

## 0.3.12 — 2026-11-19

Fewer tasks waiting on you in 待验证 (to verify):

- Auto acceptance: when the loop's machine checks all pass (`PASS`, no test-weakening warning at all, no high-risk path, no new decision, no assumptions), a task that only touched tests (rule a), or a P2 / P3 task tagged `验收方式：自动` by `/task:add` with acceptance criteria the requester gave (rule b), is archived as 已完成 straight away. `run.log` logs `DONE→已完成（自动验收）`; the brief still goes out, without a notification. `/task:next` has no auto acceptance.
- Default pass on timeout: a task in 待验证 for `**待验证超时：** N 天` (7 when the backlog doesn't say; `0` turns it off) is announced a day ahead in one notification, then archived as passed if nobody rejected it in the next 24 hours. Before closing, the dispatcher checks that the delivered commits are still on the branch and not reverted; if they aren't, the task goes to 待决策 instead. Older tasks get their start date from their commits on the first check (`· 存量`). High-risk changes, changes to tests and notes saying `默认通过：否` never pass by default. The loop runs the check after merging the inbox and when idle on a heartbeat; `/task:next` runs it when no loop is running. `run.log` logs `TIMEOUT_PASS`.
- Every task entering 待验证 gets `待验证起` and `怎么验` (≤3 steps, a command or URL first) in its note; the worker report has a new `VERIFY` field. Redelivery replaces the old clauses.
- Rejecting an archived task (`qtask -d T-0NN "打回：…"`) reopens it. `dev-progress.md` records say how each task was closed: by the requester, by auto acceptance or by timeout.
- `qtask`: `-d T-1,T-2 "…"` answers several tasks at once; `qtask --pass [IDs]` confirms all (or the given) tasks in 待验证, and `--except T-x` leaves some out. A stale pass for a task no longer in 待验证 is skipped. A loop counts as running while its last START / STOP line is START.
- Pane: a 待验证 card shows 怎么验 and when it passes by default (or that it won't); a new 免验关闭 (Auto-closed) tile counts tasks closed without anyone looking, which are left out of the first-pass rate. `/task:status` lists tasks in 待验证 with days waiting, steps and due date, plus the `qtask --pass` command.
- Look-first order: `skills/loop/verify_signals.sh` uses git only to rank each task in 待验证 by signs of use: did a later task, now archived or in 待验证, change the same files (shared files touched by 4+ tasks, tests, version files and changelogs don't count), and has a task that depends on it or derives from it been delivered. The expiry notice, `/task:status` and the pane's 待验证 filter list tasks with no sign and a user-visible change first, and tasks with signs of use (✓) last; within a tier, the one waiting longest comes first. This changes the order only, never whether a task closes.
- Rules shared by the loop and `/task:next` are in `skills/loop/VERIFY.md`.

## 0.3.11 — 2026-11-18

- Pane, human blockers: the status is the first status-like cell from the fourth column on, so a row with an extra date or note column, or a trailing empty cell, still reads 已完成 / 已关闭 and leaves the blocker list. 已决策 and 取消 also count as closed. Closed is judged from the start of the status only: 待处理（采购已完成，待安装） stays a blocker.

## 0.3.10 — 2026-11-18

- `/task:status T-0NN` (T-013): one task's timeline, oldest first — its `run.log` lines (dispatch, result, watchdog), the branch's commits that mention it (dispatcher bookkeeping marked as such, plus hashes listed in `dev-progress.md`), `refs/auto-failed/*`, decisions, rejections and inbox replies, human blockers and archiving, with parent and derived tasks. An unknown ID says so and gives the ID range; no argument keeps the overview.
- Human metrics (T-014): the pane's metric tiles and `/task:status` add 人工介入 (runs ending in 待决策 / 阻塞, plus rejections), 决策等待 (median from 待决策 to the answer) and 回滚率 (rolled-back runs over finished runs). `—` without data; narrow panes fall back to text pairs. The loop now logs `DECIDED`, `REJECTED` and `ROLLBACK` lines; older logs still read, with the earlier rules.
- First pass rate (T-015): a rejection counts from its `REJECTED` line, so a redispatched task no longer drops out of the count.
- Median cycle (T-016): results with a bracketed reason, such as `FAILED（超时）→阻塞`, now end a run.

## 0.3.9 — 2026-11-18

- The dispatcher doesn't write code: while a loop runs or waits for work, a `tool.call` hook refuses the dispatcher session's Edit / Write / MultiEdit / NotebookEdit and MCP filesystem writes to project files. Still writable: `.claude/backlog.md`, `dev-plan.md`, `dev-progress.md`, `.claude/inbox/`, `.claude/auto/`, `.claude/worktrees/`, `.gitignore`, and anything outside the project. The dispatcher is the session that last ran `/task:loop` (kept in `.claude/auto/dispatcher`); other sessions, workers and subagents are not touched, and a halted, stopped or stale loop guards nothing.
- Notifications: new `skills/loop/notify.sh`. The loop sends one system notification when a task lands in 待决策 / 待验证 / 阻塞 and when it stops, at most 100 characters with the `qtask` reply command, deduplicated per event; dispatches and idle stay quiet. `osascript` on macOS, `notify-send` on Linux; `TASK_NOTIFY=off` turns it off, `TASK_NOTIFY_CMD` picks another channel (10-second limit).

## 0.3.8 — 2026-11-17

- Loop watchdog: each heartbeat runs `worker_progress.sh`, which reads file timestamps only. `IDLE` means the worker's output has not grown for 30 minutes. `SPIN` means output is still growing, but the repo has had no new commit and no file change for 60 minutes. On either, the dispatcher reads the worker's last 15 actions (`worker_progress.sh --recent`, tool names plus the start of inputs and results, parsed from the transcript): a legitimate long step (a test suite, a review) is left alone for an hour; repetition or drift gets one `SendMessage` nudge; still stalled 40 minutes after the nudge, the worker is stopped and handled as `FAILED（停滞）`. Each check is logged as a `WATCHDOG` line in `run.log`. The 3-hour timeout stays as the backstop. Not applied in `review_pending`, where the worker is waiting on purpose.

## 0.3.7 — 2026-11-17

- Subagent list: no more blank `○ · 已结束 0s` rows. A SubagentStop with no start seen and no agent type no longer adds a row; blank rows stored by an older version are skipped in the pane and report and dropped on the next write.

## 0.3.6 — 2026-11-17

- Expanded task details (T-012): long text wraps to fill each line. The host wraps at spaces only, so a Chinese run after a space used to move down whole and leave the line before half empty; titles, field values and note clauses are now pre-wrapped to their column (CJK breaks between any two characters, Latin words stay whole, closing punctuation never starts a line). Emoji and CJK beyond the BMP count as two cells.

## 0.3.5 — 2026-11-17

- Recent log on a narrow pane: the date-time and task ID keep their width on one line; only the detail is truncated (long `DONE→待验证` rows used to wrap the time and ID onto two lines).

## 0.3.4 — 2026-11-17

- Task rows on a narrow pane (T-011): the status tag keeps one line at its full width and the title is truncated instead, so each row stays one line tall; a suffixed status drops its suffix where it does not fit. The header's refresh button is gone (the pane refreshes every 5s); a retry button and `r` remain only on the first-read error screen.
- Expanded task details (T-012): a framed card like the current task, with the full title, then module / deps / derived from / acceptance / notes in an aligned label column; notes are split one per line and the acceptance clause is not repeated.
- Direct work shows (T-009): with no loop running, while the main session is handling a turn the status line, pane header and report read `Idle · session working` (中文「空闲 · 会话执行中」), alongside any running subagents; it clears when the turn ends, is interrupted or errors.
- Chinese UI: the `WIP` metric is now 「进行中」 and the Agent section is 「子代理」.

## 0.3.3 — 2026-11-17

- Pane restyled (T-010): the current task sits in a framed card; metrics are framed tiles, four to a row where each tile fits its longest label, plain text otherwise; task statuses are filled colour tags; section headings use the accent colour.
- Docs: README now shows the pane, the docked layout, the text snapshot and how to open each.

## 0.3.2 — 2026-11-17

- Pane and status line show subagents this session runs while no loop task does (`Idle · 1 subagent running`), so direct work no longer reads as idle; a subagent whose stop event never arrives is settled from the engine's agent list (T-009).
- After a plugin update or reload the status line is rewritten from the current pool instead of keeping the old instance's snapshot; a failed or timed-out first read shows the error and a retry hint instead of an endless "Loading task pool…", and the status line flags it with ⚠; the refresh timer restarts from any hook, not only session start (T-008).

## 0.3.1 — 2026-11-17

- Docs: English README (default) with Chinese version in `README.zh-CN.md`; new "Why", guardrails, quick start and "Update" sections.
- Docs: landing page at https://qiqll.github.io/claude-task/ and promo copy in `docs/promo/`.
- Marketplace: clearer English/Chinese descriptions, keywords and homepage.
- Fix: `/task:loop` now logs a `DISPATCH` event when it sends a worker, so the pane's median cycle time is computed (it always showed `—` before).
- Docs: quick start includes moving off `main` and committing the task pool before `/task:loop`; `/task:next` documented as needing git.
- Repo: issue templates and a CI check that the plugin version is bumped when plugin files change.

## 0.3.0 — 2026-11-16

- `/task-dash` prints a full text snapshot into the conversation when the layout isn't fullscreen or the terminal is narrower than 110 columns (T-007).
- `report` argument matches case- and whitespace-insensitively.

## 0.2.0 — 2026-11-16

- Skills and pane merged into one `task` plugin: `/task:init` `/task:add` `/task:next` `/task:loop` `/task:auto` `/task:status` plus `/task-dash` (T-005).
- Interface language follows the OS (plugin setting → `LC_ALL` → macOS preferred language → `LC_MESSAGES` → `LANG`) (T-006).

## 0.1.0 — 2026-11-16

- First release as the separate `task-dash` plugin: task pipeline pane and status line (T-001–T-003), marketplace manifest (T-004).
