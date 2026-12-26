# Athena 协作指南

Athena 是用 Flutter / Dart 重写的 Kettu（编码 Agent 桌面工作台）复刻项目，
参考实现位于仓库外的 `~/Code/kettu`（基线 v0.1.13）。

## 架构

- 仓库是一个 Dart pub workspace，根 `pubspec.yaml` 列出全部成员；成员均写
  `resolution: workspace`，锁文件只在仓库根生成。
- 包划分与 Kettu 的进程划分一一对应（见 README 的目录表）。
- 依赖方向严格单向：`apps/*` → `ui` + `core`；`daemon` → 各 host + `core`；
  各 host → `core`。纯 Dart 包（`core`、各 host、`daemon`、`fake_agent`）不得依赖 Flutter。
- 成员间用 `path:` 引用。

## 常用命令

```bash
flutter pub get                                      # 根目录，解析整个 workspace
dart analyze                                         # 静态分析（含 athena_lints 自定义 lint；flutter analyze 不加载插件）
dart format packages apps tools                      # 格式化
(cd packages/core && dart test)                      # 纯 Dart 测试
(cd packages/ui && flutter test)                     # Flutter 测试
(cd tools/athena_lints && dart test)                 # 自定义 lint 规则测试
(cd apps/desktop && flutter run -d macos)            # 运行桌面端
```

## 约定

- 新成员加入时同步更新根 `pubspec.yaml` 的 `workspace` 列表。
- 分析选项统一写在仓库根 `analysis_options.yaml`：分析服务器插件只能在 workspace 根声明，
  成员包不要再放 `analysis_options.yaml`（会覆盖根配置并让自定义 lint 失效）。
- UI 代码中的所有样式必须来自 `athena_ui` 的设计 token，禁止颜色、间距、圆角、文样、动效字面量；
  规则见 `docs/DESIGN.md`，由 `tools/athena_lints` 检查。
- 文档、注释使用中文；代码标识符使用英文。
- 路线与功能对齐进度分别维护在 `docs/ROADMAP.md` 与 `docs/parity.md`。
