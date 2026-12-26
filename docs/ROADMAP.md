# 路线图

基线：Kettu v0.1.13。每个里程碑都是一个可独立验收的垂直切片。

| 里程碑 | 内容 | 验收 |
|---|---|---|
| **M0 地基** | 仓库重置、pub workspace、协议契约（移植 `src/shared`）、设计 token、桌面壳、fake-agent、关键 spike | 空壳应用连上 daemon 跑通 fake-agent 流式会话 |
| **M1 核心会话工作台** | 单会话 transcript（Markdown / 代码高亮 / 虚拟化）、审批（Diff + 风险命令 + 一键放行）、提问卡片、工作区与项目、Claude / Codex / OpenCode / Pi 适配 | 4 个 Agent 可对话并审批 |
| **M2 多 Agent 并行** | 多分屏（最多九格）、worktree 隔离、侧栏状态、Fork / 插话 / 交接 / 子 Agent、通知、看板总览、命令面板 | 两个 Agent 并排改同一仓库 |
| **M3 工作台面板** | 统一右侧面板：文件树与编辑器、Diff 审查、Git 状态 / PR / GitHub 引用、每会话终端、旁路问答、搜索 | 面板全部可用 |
| **M4 自动化** | 可视化工作流（流程图 + 人工审核节点）、Routines 定时任务、用量与费用 | 一条多步工作流自动跑完 |
| **M5 Artifacts** | 版本化网页 / 文档 / 幻灯片 / 画布、评论锚点、Word / PPT 导出、发布服务 | 生成并导出一份幻灯片 |
| **M6 扩展生态** | 插件 API + 插件 host 沙箱、MCP 管理、Skills、Marketplace、Bots | 安装一个插件并在所有 Agent 生效 |
| **M7 内置工具** | 内置浏览器、iOS / Android 设备控制、Computer use、Remote Desktop | Agent 能操作浏览器完成一次点击流程 |
| **M8 远程与多端** | daemon / SSH 部署、E2EE 配对、LAN / 自建 relay、Web 客户端、移动端 | 手机扫码连回桌面端审批 |
| **M9 打磨发布** | 主题 / i18n、自动更新、macOS / Windows / Linux 打包签名、问题报告、测试补齐 | 三平台可安装运行 |

当前：**M9 进行中**。M0 完成（桌面端连上 daemon 跑通 fake-agent 流式会话）；M1 完成：真实 Agent 驱动（Claude Code、Codex、Pi、Antigravity、OpenCode）、Markdown/代码高亮与自动滚动、项目文件夹选择、审批卡片（Diff 着色 + 高风险命令标记 + 一键允许/拒绝）、结构化提问卡片、独立 Diff 审查面板。驱动协议见 [protocol.md](protocol.md)，M2 进行中：已完成 worktree 隔离（Git 项目自动创建独立 worktree 与分支）、多分屏（最多九格）与并行会话、命令面板（⌘K / Ctrl+K）、看板总览、应用内通知（后台会话等待授权或完成时提示）、插话（回合进行中发送的消息排队并自动衔接下一回合）、Fork（复制线程并打开新窗格）、交接（交给另一个 Agent 接手并复制线程）、子 Agent 关联（父会话显示可打开的子会话条目）。M3 完成：统一右侧面板（Diff 审查、文件树与编辑器保存、Git 状态/diff/提交/PR、工作区搜索、每会话终端命令、旁路问答）。M4 完成：可视化工作流（多步流程、人工审核节点、运行事件与控制台面板）、Routines 定时任务（daemon JSON 持久化与调度器、桌面任务面板）、用量与费用汇总（Claude 上报 TurnUsage、用量面板）。M5 完成：版本化 Artifacts（文档/网页/幻灯片/画布，创建、编辑新版本、还原历史）、评论锚点与解决、DOCX/PPTX/HTML 导出、daemon 静态 HTML 发布服务与桌面 Artifacts 面板。M6 完成：插件注册与沙箱目录（manifest 校验、本地安装/市场安装、启停/卸载，instructions 与 env 注入所有 Agent 回合与进程）、Skills 管理（内置 + 自定义，启用后注入所有 Agent）、MCP 服务器配置管理、Bots 角色注册表、内置离线 Marketplace 与桌面「扩展」面板。M7 完成：内置浏览器（页面抓取、标题/正文/链接提取、点击与后退）、Agent 可调用的内置浏览器 MCP stdio 工具服务器（`athena_mcp.dart`，Claude 驱动自动 `--mcp-config` 接入）、设备列表（adb / simctl）、Computer use 截屏（macOS）与桌面「工具」面板。M8 完成：LAN E2EE 配对（HMAC-CTR 加密通道 + 一次性配对二维码）、手机扫码 Web 审批客户端（支持 PWA 安装到主屏幕）、桌面「远程」面板、自建 relay（`athena_relay`、`--relay/--relay-token`、运行时 `remote.configure` 与桌面中继设置）、SSH 远程主机目标管理与隧道（`SshTargetManager`、`ssh.targets.*`/`ssh.tunnel.*`、桌面面板）、经 SSH 一键部署并启动远端 daemon（`ssh.deploy` + 自动开隧道，需远端已有 Dart 与仓库代码）。已知限制：代码不会自动上传、移动端为可安装 PWA 而非原生 App。M9 进行中：已完成桌面主题模式（跟随系统/浅色/深色）持久化与命令面板切换、问题报告本地保存对话框、更新检查与下载（`update.check`/`update.download` 与更新对话框：显示新版本、下载到 `~/.athena/updates/`）、GitHub Actions 三平台发布构建与可选签名/公证脚本（`tools/release/`、`docs/PACKAGING.md`）；新增轻量 i18n：语言偏好持久化与中/英切换（已覆盖侧栏、命令面板主要动作、右侧面板标签/标题、更新/问题报告对话框、通知与输入框，以及文件 / Git / 搜索 / 终端 / 旁路问答面板主要文案）；新增 `update.apply` 与更新对话框「打开更新文件」（调用系统默认打开方式；仅允许 updates 目录内文件）。剩余：Routines / 工作流 / 用量 / Artifacts / 扩展 / 工具 / 远程面板内部文案英文翻译、签名证书 Secret 实际配置、静默安装与自动重启、更全面跨平台测试。
