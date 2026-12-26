# Athena

用 Flutter / Dart 重写的编码 Agent 桌面工作台，对标 [Kettu](https://github.com/KettuAI/Kettu)
（基线版本 v0.1.13）的功能形态：多 Agent 并行、审批与结构化决策、统一侧边面板、
工作流、远程接入与扩展生态。

> 内部项目，暂不公开分发。

## 架构

按 Kettu 的进程划分组织 Dart pub workspace：

```
athena/
├── apps/
│   └── desktop/          Flutter 桌面应用（对应 Kettu main + renderer）
├── packages/
│   ├── core/             协议、线程模型、实体、加密（对应 src/shared）
│   ├── agent_host/       Agent 编排：会话、项目、git、worktree
│   ├── terminal_host/    PTY 终端
│   ├── plugin_host/      插件沙箱（QuickJS）
│   ├── remote_host/      E2EE 设备连接
│   ├── daemon/           无头守护进程 + CLI（聚合各 host）
│   ├── ui/               设计系统与通用组件
│   └── native/           平台通道（浏览器 / 设备 / computer use）
├── tools/
│   ├── athena_lints/     自定义 lint（UI 样式必须来自设计 token）
│   └── fake_agent/       脚本化测试 Agent
└── docs/
    ├── ROADMAP.md        里程碑
    └── parity.md         Kettu 功能对齐矩阵
```

依赖方向严格单向：

- `apps/*` → `ui` + `core`
- `daemon` → `agent_host`、`terminal_host`、`plugin_host`、`remote_host` + `core`
- 各 host → `core`；纯 Dart 包不依赖 Flutter

## 环境要求

- Flutter 3.47.9（含 Dart 3.13.7）
- Dart SDK 下限 3.13.0

## 快速开始

```bash
flutter pub get

# 方式一：直接运行桌面端（会自动拉起本地 daemon）
cd apps/desktop && flutter run -d macos

# 方式二：手动启动 daemon，再运行桌面端
dart run packages/daemon/bin/athena_daemon.dart serve
cd apps/desktop && flutter run -d macos

# 只用 CLI 看假 Agent 的流式剧本
dart run tools/fake_agent/bin/fake_agent.dart hello
```

daemon 默认监听 `127.0.0.1:4567`，启动后把地址与随机 token 写入
`~/.athena/daemon.json`（可用 `ATHENA_HOME` 改目录）。桌面端读取该文件，经 WebSocket
`ws://127.0.0.1:<port>/ws`（`Authorization: Bearer <token>`）连接，并通过 port-rpc 信封
调用 `sessions.*` 方法。详见 [docs/protocol.md](docs/protocol.md)。

测试：

```bash
(cd packages/core && dart test)          # 协议模型与编解码
(cd packages/agent_host && dart test)    # 会话编排
(cd packages/daemon && dart test)        # WebSocket 服务
(cd tools/fake_agent && dart test)       # 假 Agent 剧本
(cd tools/athena_lints && dart test)     # 自定义 lint 规则
(cd packages/ui && flutter test)         # 设计 token 与组件
(cd apps/desktop && flutter test)        # 桌面端（含真实 daemon 集成测试）
```

## 设计与样式约束

所有 UI 样式必须来自 `packages/ui` 的设计 token（颜色、间距、圆角、字阶、动效、尺寸），
禁止在 UI 代码里写字面量样式——由 `tools/athena_lints` 自定义 lint 在 `dart analyze`
时强制检查。规则与用法见 [docs/DESIGN.md](docs/DESIGN.md)。

## 当前状态

M0 完成；M1 进行中，已接入真实 Agent 驱动：

- 桌面端连接本地 daemon，左侧会话列表 + 右侧对话区，可新建会话、选择 Agent、选择项目文件夹、发送消息、停止回合；
- 对话消息与思考过程用 Markdown 渲染（标题、列表、表格、引用、链接），代码块按语言语法高亮；长会话列表虚拟化，只有停留在底部时才自动跟随新内容；
- daemon 经 WebSocket 提供 `agents.list` 与 `sessions.list / create / open / snapshot / watch /
  unwatch / prompt / cancel`，推送 `session.summary / session.patches / session.removed` 事件；
- 可选 Agent（侧栏「新会话 Agent」切换，`agents.list` 检测本机是否安装）：
  - **Claude Code**（`claude`，双向 stream-json）
  - **Codex**（`codex app-server`，JSON-RPC）
  - **Pi**（`pi --mode rpc`，JSONL RPC）
  - **Antigravity**（`agy acp`）与 **OpenCode**（`opencode acp`），通用 ACP 驱动
  - **Fake Agent**（内置，脚本化流式事件，用于开发与测试）
- 真实 Agent 的流式文本/思考/工具调用/计划都映射为线程条目与补丁实时渲染；取消回合会中断对应进程；
- **审批卡片**：Agent 请求执行命令 / 修改文件时在对话中显示授权卡（Diff 增删着色、高风险命令标记、允许/拒绝一键作答），支持 Claude Code、Codex 与 ACP Agent；
- **结构化提问卡片**：Claude `AskUserQuestion` 与 Codex `requestUserInput` 的提问以单选/多选/补充文字卡片呈现并提交回答；
- **Diff 审查面板**：顶栏按钮打开右侧面板，聚合当前会话里所有文件改动（含 Codex unified diff 与 ACP Diff），按行着色；
- **Git worktree 隔离**：选择 Git 项目作为工作目录时，新会话自动在 `~/.athena/worktrees/` 下创建独立 worktree 与 `athena/<session>-<suffix>` 分支运行 Agent，侧栏与标题栏显示分支，原仓库当前分支不受影响；
- **多分屏并行**：最多九个窗格（1 格 / 2×2 / 3×3 网格），每个窗格独立会话、输入框与滚动位置；「+ 分屏」新建空窗格后在侧栏选会话即可并排运行，窗格可关闭，同一会话不会重复打开；
- **命令面板**：⌘K / Ctrl+K（或侧栏「命令面板 ⌘K」）打开，可搜索并执行新建会话、添加分屏、选择文件夹、清除工作目录、切换 Agent、切换 Diff 面板、打开/返回总览、打开会话等操作，Esc 关闭；
- **看板总览**：侧栏「总览」按「等你处理 / 正在运行 / 已完成」三列展示所有会话（标题、Agent、时间、worktree 分支、待授权数），点击卡片直接打开该会话并返回工作台；
- **通知与插话**：后台会话等待授权或完成时右下角弹出通知，可一键查看或关闭；回合进行中输入框提供「插话」，消息立即显示并排队，当前回合结束后自动作为下一回合发送；
- **Fork / 交接 / 子 Agent**：命令面板与窗格标题栏可「分叉」当前会话（复制线程并打开新窗格）；命令面板可把会话「交接给」另一个可用 Agent；带 `parentId` 创建的子会话会在父会话线程显示可点击打开的条目；
- **统一右侧面板**：侧栏「工作台面板」或命令面板 / 窗格 Diff 按钮打开，顶部标签切换 Diff 审查、文件（树形浏览 + 读取/编辑/保存）、Git（分支、改动与 unified diff、最近提交、`gh` PR）、搜索（工作区文本按行搜索）、终端（在会话工作目录运行 shell 命令）、问答（旁路提问，不写入主线程）、任务（Routines）、流程（工作流）、用量；
- **Routines 定时任务**：daemon 按 JSON 持久化定时任务（支持一次性 / 间隔 / 每周计划），到期自动以任务名创建会话并发送提示词；桌面面板可创建间隔任务、启停、立即运行、删除；
- **可视化工作流**：面板「流程」标签用步骤卡片展示流程，步骤可标记「人工审核」；运行后依次自动创建会话发送各步骤提示词，实时推送运行状态；遇人工审核节点暂停，审核通过继续下一步、驳回则取消；可打开步骤对应会话；
- **用量与费用**：「用量」标签汇总会话数、回合数、工具调用、输入/输出 tokens、缓存读写与费用，并给出按模型明细；Claude Code 从 `result` 事件读取 `modelUsage`/`total_cost_usd`，测试用 Fake Agent 也会上报；
- **Artifacts 制品**：「制品」标签创建文档（Markdown）、网页（HTML）、幻灯片（`# 标题` / `- 要点` 大纲）与画布（SVG），预览内容、编辑并保存为新版本、还原历史版本；支持带锚点（如 `slide-2`）的评论及解决；导出文档为 DOCX、幻灯片为 PPTX、其余为 HTML；可一键发布为 daemon 托管的静态 HTML 页面（`/p/<id>`）并取消发布；
- **扩展生态**：「扩展」标签分插件 / Skills / MCP / 市场 / Bots；插件从本地目录或内置 Marketplace 安装到 `~/.athena/extensions/plugins/<id>/` 沙箱目录，启用后其 `instructions` 注入所有 Agent 回合提示词、`env` 注入所有 Agent 进程环境变量；Skills（内置 + 自定义）启用后同样注入所有 Agent；可管理 MCP 服务器配置与 Bot 角色；Marketplace 内置离线目录可一键安装插件或 Skill；
- **内置工具**：「工具」标签提供内置浏览器（输入网址抓取页面、展示标题/正文/可点击链接、前进后退）与页面点击流程；`packages/daemon/bin/athena_mcp.dart` 以 MCP stdio 暴露 `browser_navigate` / `browser_click` / `browser_back` / `browser_snapshot` 工具，daemon 默认启动 Claude Code 会话时自动通过 `--mcp-config` 接入，Agent 可调用这些工具完成页面导航与点击；同时支持查看 Android（adb）与 iOS 模拟器（simctl）设备列表、macOS 屏幕截图；
- **打磨与发布**：命令面板可切换主题（跟随系统/浅色/深色）与界面语言（中文 / English，均持久化到 `~/.athena/desktop_prefs.json`，英文覆盖侧栏、命令面板主要动作、对话框及全部右侧面板主要界面文案）、「报告问题…」把报告保存到 `~/.athena/reports/`、「检查更新」打开更新对话框，可下载更新到 `~/.athena/updates/` 并用系统默认方式打开更新文件；`.github/workflows/release.yml` 在 tag/手动触发时构建 macOS / Linux / Windows 产物，并带可选签名/公证脚本（`tools/release/`），签名与更新源格式见 `docs/PACKAGING.md`；
- **远程访问**：「远程」标签生成 LAN 配对二维码（含一次性配对密钥与 6 位确认码），手机扫码在浏览器打开内嵌 Web 审批客户端；握手后使用配对密钥与随机数派生的 HMAC-SHA256 加密通道（HMAC-CTR + 认证标签，每条消息递增序号），Web 客户端可查看待授权会话与操作并提交允许/拒绝，daemon 实时转发会话事件；页面带 web manifest、service worker 与图标，可添加到手机主屏幕（PWA）；
- **自建 relay 与 SSH 隧道**：`packages/remote_host/bin/athena_relay.dart` 提供自建中继服务器（`/relay` WebSocket 转发加密帧、`/client` Web 客户端、host token 校验）；daemon 以 `--relay http://relay-host:4570 --relay-token <token>` 启用（或在桌面「远程」面板的「中继设置」中运行时切换）后，配对二维码指向 relay 的 `/client?channel=...`，主机连出 relay，无需暴露本机端口；`remote_host` 还提供 `buildSshTunnelArgs` / `startSshTunnel` 生成 SSH 本地端口转发命令，并在「远程」面板「SSH 远程主机」区管理目标（添加/删除、测试 SSH 连通性、打开/关闭 `ssh -N -L` 隧道、填写远端仓库路径后「部署并连接」在远端 nohup 启动 daemon 并开启隧道）；
- 协议核心（port-rpc 信封、线程模型、会话快照、Host 事件、`AgentInfo`）已移植到 `athena_core`，
  驱动协议见 [docs/protocol.md](docs/protocol.md)。

M1 已完成（单会话 transcript、真实 Agent 驱动、审批卡片、提问卡片、项目选择、Diff 审查）。
M9 已完成（M0–M9 全部里程碑完成）：主题与中/英语言切换、问题报告、更新检查/下载/打开、三平台发布构建与可选签名脚本。见 [docs/ROADMAP.md](docs/ROADMAP.md)。
