# claude-stall-guard

让 Claude Code 能**感知**到命令真的卡死了——不是干等到超时，
并且在杀掉之前先取证：告诉 Claude 它到底阻塞在哪个系统调用上。

## 仓库里有什么

- `bin/stall-guard`：包装器。不用 PTY，给子命令加固过的 stdio，让大多数提示自行消解
  （ADR 0002）；剩下的真挂死由看门狗按 progress（输出、CPU、网络）判定（ADR 0001），
  取证后杀掉进程组、打印报告、退出码 99（ADR 0003）。细节、参数和环境变量见
  `bin/stall-guard --help`。
- `hooks/pretooluse.py`：Claude Code 的 PreToolUse hook（需 Claude Code ≥ 2.1.152），
  把 Bash 命令改写成 `stall-guard -c '<原命令>'`，并按原命令镜像权限规则（ADR 0004）。
- hook 会跳过：后台任务、含 `sudo` 的命令、已包装的命令、廉价只读命令、`STALL_GUARD_DISABLE=1` 时的一切。
- `bin/stall-guard-hook`：在 `~/.claude/settings.json` 里只增删自己的那一条 PreToolUse 条目，其他 hook 与配置一概不动；任何写入前自动备份 `settings.json.bak-<时间戳>`。
  见 `bin/stall-guard-hook --help`。
- `install.sh`、`packaging/`：脚本安装与 Homebrew 打包。
- `tests/`：测试与可复现卡死的示例脚本。
- 术语见 `CONTEXT.md`，决策见 `docs/adr/`。

## 单独使用

```bash
bin/stall-guard -c 'bash tests/blocked-prompt.sh'  # 报告 + 阻塞点证据，exit 99
bin/stall-guard -c 'bash tests/yn-prompt.sh'       # 读 stdin 吃到 EOF，直接跑完
bin/stall-guard --idle 60 -c './slow-build'        # 调大阈值
bin/stall-guard -- python3 setup.py install        # argv 形式
```

## 在本仓库内试验 hook（项目本地，不影响全局）

在仓库目录里运行 `claude`，首次信任本项目的 settings/hooks，然后让 Claude
跑 `bash tests/blocked-prompt.sh`：它会收到 `[stall-guard] ⛔ STALL DETECTED`
和 blocked-at 证据，并改用非交互方式或交还给你。

## 全局安装

Homebrew（推荐）：

```bash
brew install sunfmin/tap/claude-stall-guard
stall-guard-hook enable     # 停用：stall-guard-hook disable
```

不用 Homebrew：

```bash
curl -fsSL https://raw.githubusercontent.com/sunfmin/claude-stall-guard/main/install.sh | bash
bash install.sh --uninstall # 在 clone 里卸载
```

只对新开的 Claude Code 会话生效。对单条命令可加 `STALL_GUARD_IDLE=300` 这类前缀，hook 会把它提升到包装器上。

## 测试

```bash
bash tests/run-tests.sh
```

## 已知限制

- 管道下 C stdio 程序全缓冲 stdout，报告里的 last output 可能缺未刷新的文本；
  blocked-at 证据不依赖文本。
- 零输出、零 CPU、零流量的合法等待会被误杀，用 `STALL_GUARD_IDLE` 放宽；
  有心跳流量或 spinner 的真卡死会被漏判（ADR 0001）。
- 只杀掉并报告，不替你作答（ADR 0003）。
- macOS 的网络检测依赖 `nettop`、探测依赖 `sample`；Linux 读 `/proc`。
  不可用时对应功能自动停用。
