# Demo GIF 录制工具

一条命令录出 README 顶部的演示 GIF（20–40s）：`/task:add` 两条口语需求 → `/task:loop` → 右侧 `/task-dash` 面板上任务从「进行中」变「待验证」。

| 文件 | 作用 |
|------|------|
| `record.sh` | 一键录制：生成临时沙盒 → 在沙盒里跑 `demo.tape` → GIF 挪到 `docs/assets/demo.gif`（超过 5MB 且装了 gifsicle 时自动压缩） |
| `demo.tape` | [VHS](https://github.com/charmbracelet/vhs) 脚本：画面、打字、等待点。等 Claude 的时间都藏在 `Hide` 里，GIF 只留关键画面 |
| `make-sandbox.sh` | 生成演示沙盒：小 Python 库 `textkit` + 已初始化的待办池（等同 `/task:init`），在 `demo` 分支、工作区干净、测试全绿 |

## 录制

```sh
brew install vhs gifsicle                 # vhs 需 v0.8+（Wait+Screen）；gifsicle 可选
bash docs/promo/demo/record.sh --check    # 只检查依赖和 tape 语法
bash docs/promo/demo/record.sh            # 录制，输出 docs/assets/demo.gif
bash docs/promo/demo/record.sh -o /tmp/demo.gif --keep   # 换输出路径，保留沙盒看 worker 做了什么
```

注意：

- **真实 Claude 会话**：录制时会启动 `claude` 并真的跑任务循环（交付到第一个任务变待验证就收尾，通常 10–30 分钟，消耗对应额度）。`claude` 需已登录。
- **插件用仓库源码**：`claude --plugin-dir plugins/task` 加载本仓库的版本。若你已从 marketplace 装了 `task` 插件，录制前先在 `/plugin` 里临时停用它，免得同名插件冲突。
- **跳过权限确认**：tape 里用 `--dangerously-skip-permissions`，否则录像会卡在权限弹窗上。只在 `record.sh` 生成的一次性临时沙盒里这样跑。本机第一次用这个参数时 Claude Code 会弹一次确认框，tape 没法自动点：先在任意临时目录手动跑一次 `claude --dangerously-skip-permissions` 接受，再录。
- **面板语言**跟随系统语言（见主 README）。要录英文版，在英文系统语言下录。
- **等待点**：`demo.tape` 用 `Wait+Screen` 等面板的状态变更提示（`Task Pipeline: T-001 → To verify: …`）。Claude Code 或面板改了界面文字、或录到一半卡住超时，先看 tape 里的正则。

录好后把 README 两个语言版本顶部的 GIF 注释取消（见 H-002）。

## 只要沙盒

```sh
bash docs/promo/demo/make-sandbox.sh /tmp/textkit           # 空待办池，自己 /task:add
bash docs/promo/demo/make-sandbox.sh --seed /tmp/textkit    # 预录 T-001 / T-002，直接 /task:loop
cd /tmp/textkit && claude --plugin-dir <本仓库>/plugins/task
```

目录必须不存在或为空，脚本不覆盖已有内容。

## 自测

```sh
bash tests/demo_sandbox_test.sh
```

覆盖不依赖真实 Claude 会话的部分：沙盒生成（文件、分支、干净工作区、沙盒测试通过、待办池能被面板解析、`--seed`、拒绝覆盖、不受全局 git 签名 / hooks 干扰）、`record.sh`（缺依赖报错；用假 vhs 跑通 `-o`、拒绝覆盖、清理沙盒、`--keep`）、`demo.tape` 的关键步骤与等待正则（有 bun 时用面板真实提示文字校验）；装了 vhs 时再跑 `vhs validate`。实际录制效果靠人看 GIF。
