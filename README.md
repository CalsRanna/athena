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

M0 完成，首个可运行版本：

- 桌面端连接本地 daemon，左侧会话列表 + 右侧对话区，可新建会话、发送消息、停止回合；
- daemon 经 WebSocket 提供 `sessions.list / create / open / snapshot / watch / unwatch /
  prompt / cancel`，推送 `session.summary / session.patches / session.removed` 事件；
- 假 Agent 按剧本流式产出思考、工具调用（echo）、回复文本与回合结束，桌面端按补丁实时渲染；
- 协议核心（port-rpc 信封、线程模型、会话快照、Host 事件）已移植到 `athena_core`，
  见 [docs/protocol.md](docs/protocol.md)。

功能仍以 M0 假 Agent 为准，真实 Agent 驱动与更多工作台能力见 [docs/ROADMAP.md](docs/ROADMAP.md)。
