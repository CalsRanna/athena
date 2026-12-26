# 设计 token 与样式约束

所有 UI 样式必须来自 `athena_ui` 里的设计 token。token 定义位于
`packages/ui/lib/src/tokens/`，是**唯一**允许出现颜色/尺寸字面量的地方；
其余 UI 代码由 `athena_lints` 自定义 lint 强制检查（见文末）。

token 的数值与命名对齐 Kettu `src/renderer/src/styles/tokens.css` 与
`theme.css`（基线 v0.1.13）。

## token 一览

| 类别 | 入口 | 说明 |
|---|---|---|
| 颜色（随主题） | `AthenaColors.light` / `AthenaColors.dark` | 语义色板：背景、边框、文本、语法高亮、强调与状态、Diff；通过 `context.colors` 读取 |
| 间距 | `AthenaSpacing` | 4px 栅格：`none`、`xs`(4) 到 `xxxl`(32) |
| 圆角 | `AthenaRadius` | `none`、`xs`(2) 到 `xxl`(12)、`dialog`(16)、`pill` |
| 尺寸 | `AthenaSize` | 控件高度 `controlSm/Md/Lg`、图标 `iconSm/Md/Lg/Xl`、描边宽度 |
| 动效 | `AthenaMotion` | 时长 `instant` 到 `slower`；曲线 `standard`、`outQuart`、`outExpo`、`fold`、`linear` |
| 字体与字阶 | `AthenaFontFamily`、`AthenaFontWeight`、`AthenaTextStyles` | 字族、字重与 `caption`/`label`/`body`/`bodyStrong`/`title`/`heading`/`code`/`codeSmall` |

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
