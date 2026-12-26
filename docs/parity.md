# Kettu 功能对齐矩阵

基线：Kettu v0.1.13。逐项列出 Kettu 能力、Athena 对应模块与状态。

状态：`未开始` / `进行中` / `已对齐` / `不适用`

## Agent 编排

| 能力 | Kettu 参考 | Athena 模块 | 状态 |
|---|---|---|---|
| Claude Code、Codex、OpenCode、Pi 等 Agent 适配 | `src/agent-host` | `agent_host` | 已对齐 |
| 会话生命周期、恢复、历史 | `src/agent-host` | `agent_host` | 进行中 |
| Fork、插话、交接、子 Agent | `src/agent-host` | `agent_host` | 已对齐 |
| 审批与结构化提问 | `src/agent-host` | `agent_host`、`ui` | 已对齐 |

## 工作台与界面

| 能力 | Kettu 参考 | Athena 模块 | 状态 |
|---|---|---|---|
| 多分屏（最多九格） | `src/renderer` | `apps/desktop`、`ui` | 已对齐 |
| 统一右侧面板 | `src/renderer` | `ui` | 已对齐 |
| 命令面板与全局搜索 | `src/renderer` | `ui` | 已对齐 |
| 主题与 i18n | `src/renderer/src/styles`、`src/shared/locales` | `ui`、`core`、`apps/desktop` | 进行中 |

## Git 与终端

| 能力 | Kettu 参考 | Athena 模块 | 状态 |
|---|---|---|---|
| worktree 隔离 | `src/agent-host` | `agent_host` | 已对齐 |
| Diff 审查与 PR / GitHub 引用 | `src/renderer` | `ui`、`agent_host` | 进行中 |
| 每会话终端 | `src/terminal-host` | `terminal_host` | 进行中 |

## 自动化与 Artifacts

| 能力 | Kettu 参考 | Athena 模块 | 状态 |
|---|---|---|---|
| 可视化工作流 | `src/renderer/src/features/workflows` | `daemon`、`apps/desktop` | 已对齐 |
| Routines | `src/daemon`、`src/agent-host` | `daemon`、`apps/desktop` | 进行中 |
| Artifacts 预览、批注与导出 | `src/main/artifacts`、`src/renderer/src/viewers` | `daemon`、`apps/desktop` | 已对齐 |
| 用量与费用 | `src/shared/account-*` | `core`、`apps/desktop` | 进行中 |

## 扩展与工具

| 能力 | Kettu 参考 | Athena 模块 | 状态 |
|---|---|---|---|
| 插件沙箱 | `src/plugin-host` | `plugin_host` | 进行中 |
| MCP、Skills、Marketplace | `src/main`、`src/renderer` | `plugin_host`、`apps/desktop` | 进行中 |
| Bots | `src/agent-host` | `plugin_host`、`apps/desktop` | 进行中 |
| 内置浏览器、设备控制、Computer use | `native/`、`src/main/browser` | `daemon`、`apps/desktop` | 进行中 |

## 远程与发布

| 能力 | Kettu 参考 | Athena 模块 | 状态 |
|---|---|---|---|
| E2EE 配对、LAN / SSH / relay | `src/remote-host` | `remote_host` | 已对齐 |
| Web 客户端与移动端 | `src/renderer/web` | `remote_host` | 已对齐 |
| 打包、签名与自动更新 | `electron-builder.yml` | `apps/desktop`、`daemon` | 进行中 |
