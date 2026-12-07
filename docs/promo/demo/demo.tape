# demo.tape —— claude-task 演示 GIF 的 VHS 脚本（https://github.com/charmbracelet/vhs，需 v0.8+ 的 Wait+Screen）
# 不要直接跑：用 record.sh，它会先生成沙盒、在沙盒里启动 vhs、导出 TASK_PLUGIN_DIR，再把 GIF 挪到目标路径。
# 流程：/task-dash 打开面板 → /task:add 两条 → /task:loop → 面板上任务从进行中变待验证。
# 等 Claude 回复和 worker 干活的时间都在 Hide 里，GIF 只留关键画面（目标 20–40s）。
# Wait+Screen 等的是面板的状态变更提示（Task Pipeline: T-001 → To verify: …，中文界面是「任务流水线：T-001 → 待验证：…」），
# 带提示前缀，不会被面板筛选栏里常驻的「To verify」或聊天里的同样字样提前命中；tests/demo_sandbox_test.sh 用 i18n.ts 的真实提示文字校验这些正则；Claude Code 或面板改了界面文字时在这里调。

Output demo.gif
Require claude

Set Shell bash
Set FontSize 15
Set Width 1440
Set Height 840
Set Padding 16
Set TypingSpeed 35ms
Set Theme "Catppuccin Mocha"

# 启动：全屏布局才有右侧面板；沙盒是一次性临时目录，跳过权限确认免得录像卡在弹窗上
Hide
Type 'clear && CLAUDE_CODE_NO_FLICKER=1 claude --plugin-dir "$TASK_PLUGIN_DIR" --dangerously-skip-permissions'
Enter
Wait+Screen@90s /for shortcuts|bypass permissions/
Sleep 2s
Type "/task-dash"
Enter
Wait+Screen@30s /Task Pipeline|任务流水线/
Sleep 2s
Show

# 1. 口语需求丢进待办池
Sleep 1s
Type "/task:add slugify() should turn accented letters into plain ASCII (Cafe -> cafe)"
Sleep 500ms
Enter
Sleep 1.5s
Hide
Wait+Screen@240s /(Task Pipeline: |任务流水线：)T-001 (added as|新录入)/
Sleep 3s
Show
Sleep 2s

Type "/task:add add a word_count(text) helper with tests"
Sleep 500ms
Enter
Sleep 1.5s
Hide
Wait+Screen@240s /(Task Pipeline: |任务流水线：)T-002 (added as|新录入)/
Sleep 3s
Show
Sleep 2s

# 2. 开启自动循环
Type "/task:loop max=2 hours=1"
Sleep 500ms
Enter
Sleep 2s
Hide
Wait+Screen@10m /(Task Pipeline: |任务流水线：)T-00[12] → (In progress|进行中)/
Sleep 5s
Show
Sleep 4s

# 3. 第一个任务交付、调度员重跑测试后变待验证，录到这里就收尾（第二个任务不等）
Hide
Wait+Screen@40m /(Task Pipeline: |任务流水线：)T-00[12] → (To verify|待验证)/
Sleep 5s
Show
Sleep 6s

Hide
Ctrl+C
Sleep 500ms
Ctrl+C
