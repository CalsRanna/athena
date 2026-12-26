# 设计 token 与样式约束

所有 UI 样式必须来自 `athena_ui` 里的设计 token。token 定义位于
`packages/ui/lib/src/tokens/`，是**唯一**允许出现颜色/尺寸字面量的地方；
其余 UI 代码由 `athena_lints` 自定义 lint 强制检查（见文末）。

token 的数值与命名对齐 Kettu `src/renderer/src/styles/tokens.css` 与
`theme.css`（基线 v0.1.13）。

## token 一览

| 类别 | 入口 | 说明 |
|---|---|---|
| 颜色（随主题） | `AthenaColors.light` / `AthenaColors.dark` | 语义色板：背景、边框、文本、语法高亮、强调与状态、气泡、代码块、分段控件、输入框卡片、Agent 与项目标记色、Diff；通过 `context.colors` 读取 |
| 阴影 | `AthenaShadows` | 卡片、抬起行、弹层、对话框、输入框卡片、通知与焦点光环，按主题自动取亮/暗数值 |
| 间距 | `AthenaSpacing` | 4px 栅格：`none`、`xxs`(2)、`xs`(4)、`xs2`(6)、`sm`(8)、`sm2`(10)、`md`(12) 到 `huge`(48) |
| 圆角 | `AthenaRadius` | `none`、`xs`(2)、`xxs`(3)、`sm`(4) 到 `xxl`(12)、`dialog`(16)、`pill` |
| 尺寸 | `AthenaSize` | 控件高度 `controlSm/Md/Lg`、按钮 `buttonHeight`、顶栏 `topBarHeight`、侧栏 `sidebarWidth`、会话列 `threadColumnWidth`、输入卡片 `composerMaxWidth`、图标与描边宽度 |
| 动效 | `AthenaMotion` | 时长 `instant` 到 `slower`；曲线 `standard`、`outQuart`、`outExpo`、`fold`、`linear` |
| 字体与字阶 | `AthenaFontFamily`、`AthenaFontWeight`、`AthenaTextStyles` | 字族、字重与 `micro`/`caption`/`label`/`ui`/`body`/`prose`/`bodyStrong`/`titleSmall`/`title`/`heading`/`code`/`codeSmall`/`codeInline`；数字统计用等宽数字样式 `numeric`/`numericSmall`/`numericMicro`/`numericTitle` |
| 中英混排 | `athenaTypesetMixedScript`、`athenaTypesetMarkdown` | 汉字与拉丁字母/数字相邻时插入窄空格（U+2009）；Markdown 渲染跳过代码块与行内代码 |

## 通用组件

`packages/ui/lib/src/components/` 提供与 Kettu 观感一致的通用控件，供 `apps/desktop`
与各面板直接复用：

| 组件 | 说明 |
|---|---|
| `AthenaButton` | 主按钮 / 次按钮 / 幽灵 / 浅底 / 危险五种变体，两档尺寸，带悬停、按下与焦点反馈 |
| `AthenaIconButton` | 方形图标按钮，悬停浅底、可选中；支持提示文案 |
| `AthenaPressable` | 无 Material 水波纹的交互容器，向构建函数暴露悬停/按下/焦点状态 |
| `AthenaAgentMark`、`AthenaBrandMark`、`AthenaSpinner`、`AthenaStatusDot` | Agent 星芒/图标、品牌标记、加载环与状态圆点 |
| `AthenaCard`、`AthenaDialog` | 卡片容器与模态对话框外壳（遮罩、标题、滚动内容、动作区） |
| `AthenaTextField`、`athenaInputDecoration` | 统一输入框外观 |
| `AthenaSegmented`、`AthenaTabBar` | 分段控件与标签栏 |
| `AthenaKbd`、`AthenaKeycap`、`AthenaTooltip` | 快捷键提示、键帽与轻量提示封装 |

主题（`AthenaTheme`）同时配置了文本层级、工具提示、滚动条、选区与输入框装饰。

排版约定：字号档位集中在 11–16px，每 1px 一档；行高随字号缩放（小字约 1.4、正文 1.5、会话正文 1.64），大标题收紧字距；计数、时间、用量等会跳动的数字使用 `numeric*` 等宽数字样式；层级优先用间距表达，避免重复标题与多余分隔线。

## 图标

界面图标统一来自 Lucide 图标库（`lucide_icons_flutter`），在 `athena_ui` 的
`AthenaIcons`（`packages/ui/lib/src/icons/athena_icons.dart`）里按语义命名导出；
UI 代码只引用 `AthenaIcons.*`，不使用 Material Icons。`main()` 开头调用
`AthenaIcons.ensureTreeShaking()` 以便发布构建裁剪未使用的字形。

## 使用方式

主题由 `AthenaTheme` 提供，随系统亮/暗切换：

```dart
MaterialApp(
  theme: AthenaTheme.light(),
  darkTheme: AthenaTheme.dark(),
  home: const HomePage(),
)
```

颜色从 `BuildContext` 取：

```dart
final colors = context.colors;
Container(
  color: colors.bgSurface,
  padding: const EdgeInsets.all(AthenaSpacing.md),
  decoration: BoxDecoration(
    border: Border.all(color: colors.borderDefault, width: AthenaSize.borderWidth),
    borderRadius: BorderRadius.circular(AthenaRadius.lg),
  ),
  child: Text(
    '标题',
    style: AthenaTextStyles.title.copyWith(color: colors.textPrimary),
  ),
)
```

文本样式 token 不含颜色，统一用 `copyWith(color: context.colors.xxx)` 取色。

动效与尺寸：

```dart
AnimatedContainer(
  duration: AthenaMotion.base,
  curve: AthenaMotion.standard,
  height: AthenaSize.controlMd,
  width: AthenaSize.iconMd,
)
```

## 自定义 lint

由 `tools/athena_lints` 提供（`analysis_server_plugin`），在仓库根
`analysis_options.yaml` 的 `plugins` 中启用，随 `dart analyze` 和 IDE 一起运行（当前 `flutter analyze` 不加载该插件）。

| 规则 | 拦截 | 替代 |
|---|---|---|
| `athena_no_raw_color` | `Color(...)`、`Color.fromARGB/fromRGBO`、`Colors.*` | `context.colors.<token>` / `AthenaColors.<light\|dark>.<token>` |
| `athena_no_raw_spacing` | `EdgeInsets.*`、`SizedBox(width/height/dimension: 字面量)` 中的数字字面量 | `AthenaSpacing.<token>` |
| `athena_no_raw_radius` | `Radius.circular(字面量)`、`BorderRadius.circular(字面量)` | `AthenaRadius.<token>` |
| `athena_no_raw_motion` | `Duration(...)`、`Cubic(...)`、`Curves.*` | `AthenaMotion.<token>` |
| `athena_no_raw_text_style` | `TextStyle(...)` 构造 | `AthenaTextStyles.<token>.copyWith(...)` |

- 规则只作用于 UI 代码：`packages/ui`、`packages/native` 以及 `apps/<app>/lib/ui/`；`packages/ui/lib/src/tokens/` 下的 token 定义文件自动豁免。
- 确有需要临时绕过时在对应行写 `// ignore: athena_no_raw_color`。
- 规则测试位于 `tools/athena_lints/test/`，运行：`cd tools/athena_lints && dart test`。

## 新增 token

1. 在 `packages/ui/lib/src/tokens/` 对应文件添加字段或常量。
2. 颜色需同时补 `light`、`dark` 与 `AthenaColors.lerp`。
3. 更新本文档的 token 一览。
