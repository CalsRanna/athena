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

# 桌面端
cd apps/desktop && flutter run -d macos

# daemon CLI
dart run packages/daemon/bin/athena_daemon.dart --version

# 测试
cd packages/core && dart test
cd packages/ui && flutter test
cd apps/desktop && flutter test
```

## 设计与样式约束

所有 UI 样式必须来自 `packages/ui` 的设计 token（颜色、间距、圆角、字阶、动效、尺寸），
禁止在 UI 代码里写字面量样式——由 `tools/athena_lints` 自定义 lint 在 `dart analyze`
时强制检查。规则与用法见 [docs/DESIGN.md](docs/DESIGN.md)。

## 当前状态

M0 阶段：workspace、包结构、占位界面、设计 token、自定义 lint 与 CI 已就绪，
Kettu 协议定义的首批移植（port-rpc 信封、线程模型核心、会话快照与核心 Host 事件）
已完成，见 [docs/protocol.md](docs/protocol.md)。功能尚未实现，路线见
[docs/ROADMAP.md](docs/ROADMAP.md)。
