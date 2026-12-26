// ignore_for_file: non_constant_identifier_names

import 'package:analyzer_testing/analysis_rule/analysis_rule.dart';
import 'package:athena_lints/src/rules/no_raw_color.dart';
import 'package:athena_lints/src/rules/no_raw_motion.dart';
import 'package:athena_lints/src/rules/no_raw_radius.dart';
import 'package:athena_lints/src/rules/no_raw_spacing.dart';
import 'package:athena_lints/src/rules/no_raw_text_style.dart';
import 'package:test_reflective_loader/test_reflective_loader.dart';

void main() {
  defineReflectiveSuite(() {
    defineReflectiveTests(NoRawColorTest);
    defineReflectiveTests(NoRawSpacingTest);
    defineReflectiveTests(NoRawRadiusTest);
    defineReflectiveTests(NoRawMotionTest);
    defineReflectiveTests(NoRawTextStyleTest);
  });
}

/// 样式规则只作用于 UI 包，测试文件放在 `packages/ui` 下。
abstract class _UiRuleTest extends AnalysisRuleTest {
  @override
  String get testPackageRootPath => '$workspaceRootPath/packages/ui';
}

int _offsetOf(String source, String snippet) {
  final index = source.indexOf(snippet);
  if (index < 0) throw StateError('not found in source: $snippet');
  return index;
}

@reflectiveTest
class NoRawColorTest extends _UiRuleTest {
  @override
  void setUp() {
    newPackage('stub_ui').addFile('lib/stub_ui.dart', r'''
class Color { const Color(int value); }
class Colors { static const Object red = 1; }
''');
    rule = NoRawColor();
    super.setUp();
  }

  void test_colorConstructor() async {
    final source = r'''
class Color { const Color(int value); }
void f() {
  const Color(0xFF000000);
}
''';
    const snippet = 'const Color(0xFF000000)';
    await assertDiagnostics(source, [
      lint(_offsetOf(source, snippet), snippet.length),
    ]);
  }

  void test_colorsConstant() async {
    final source = r'''
class Color { const Color(int value); }
class Colors { static const Object red = 1; }
void f() {
  Colors.red;
}
''';
    const snippet = 'Colors.red';
    await assertDiagnostics(source, [
      lint(_offsetOf(source, snippet), snippet.length),
    ]);
  }

  void test_prefixedColorsConstant() async {
    final source = r'''
import 'package:stub_ui/stub_ui.dart' as ui;
void f() {
  ui.Colors.red;
}
''';
    const snippet = 'ui.Colors.red';
    await assertDiagnostics(source, [
      lint(_offsetOf(source, snippet), snippet.length),
    ]);
  }

  void test_tokenAccessIsAllowed() async {
    final source = r'''
class AthenaColors { final Object bgApp = 1; }
class Ctx { AthenaColors get colors => AthenaColors(); }
void f(Ctx context) {
  context.colors.bgApp;
}
''';
    await assertNoDiagnostics(source);
  }

  void test_nonUiPackageIsExempt() async {
    final path = '$workspaceRootPath/packages/daemon/lib/sample.dart';
    newFile(path, r'''
class Color { const Color(int value); }
void f() {
  Color(0xFF000000);
}
''');
    await assertNoDiagnosticsInFile(path);
  }

  void test_tokenDefinitionFileIsExempt() async {
    final path = '$testPackageLibPath/src/tokens/sample.dart';
    newFile(path, r'''
class Color { const Color(int value); }
void f() {
  Color(0xFF000000);
}
''');
    await assertNoDiagnosticsInFile(path);
  }
}

@reflectiveTest
class NoRawSpacingTest extends _UiRuleTest {
  @override
  void setUp() {
    rule = NoRawSpacing();
    super.setUp();
  }

  void test_edgeInsetsLiteral() async {
    final source = r'''
class EdgeInsets {
  const EdgeInsets.all(double value);
  const EdgeInsets.symmetric({double? horizontal, double? vertical});
}
void f() {
  const EdgeInsets.all(8);
  const EdgeInsets.symmetric(horizontal: 12);
}
''';
    const all = 'const EdgeInsets.all(8)';
    const symmetric = 'const EdgeInsets.symmetric(horizontal: 12)';
    await assertDiagnostics(source, [
      lint(_offsetOf(source, all), all.length),
      lint(_offsetOf(source, symmetric), symmetric.length),
    ]);
  }

  void test_sizedBoxLiteral() async {
    final source = r'''
class SizedBox { const SizedBox({double? width, double? height}); }
void f() {
  const SizedBox(height: 16);
  const SizedBox(width: double.infinity);
}
''';
    const snippet = 'const SizedBox(height: 16)';
    await assertDiagnostics(source, [
      lint(_offsetOf(source, snippet), snippet.length),
    ]);
  }

  void test_spacingTokenIsAllowed() async {
    final source = r'''
class AthenaSpacing { static const double sm = 8; }
class EdgeInsets { const EdgeInsets.all(double value); }
class SizedBox { const SizedBox({double? height}); }
void f() {
  const EdgeInsets.all(AthenaSpacing.sm);
  const SizedBox(height: AthenaSpacing.sm);
}
''';
    await assertNoDiagnostics(source);
  }
}

@reflectiveTest
class NoRawRadiusTest extends _UiRuleTest {
  @override
  void setUp() {
    rule = NoRawRadius();
    super.setUp();
  }

  void test_radiusLiteral() async {
    final source = r'''
class Radius { const Radius.circular(double radius); }
class BorderRadius {
  const BorderRadius.circular(double radius);
  const BorderRadius.all(Radius radius);
}
void f() {
  const BorderRadius.circular(4);
  const Radius.circular(2);
}
''';
    const borderRadius = 'const BorderRadius.circular(4)';
    const radius = 'const Radius.circular(2)';
    await assertDiagnostics(source, [
      lint(_offsetOf(source, borderRadius), borderRadius.length),
      lint(_offsetOf(source, radius), radius.length),
    ]);
  }

  void test_radiusTokenIsAllowed() async {
    final source = r'''
class AthenaRadius { static const double lg = 6; }
class Radius { const Radius.circular(double radius); }
class BorderRadius { const BorderRadius.circular(double radius); }
void f() {
  const BorderRadius.circular(AthenaRadius.lg);
  const Radius.circular(AthenaRadius.lg);
}
''';
    await assertNoDiagnostics(source);
  }
}

@reflectiveTest
class NoRawMotionTest extends _UiRuleTest {
  @override
  void setUp() {
    rule = NoRawMotion();
    super.setUp();
  }

  void test_durationCurvesAndCubic() async {
    final source = r'''
class Duration { const Duration({int? milliseconds}); }
class Curves { static const Object easeIn = 1; }
class Cubic { const Cubic(double a, double b, double c, double d); }
void f() {
  const Duration(milliseconds: 100);
  Curves.easeIn;
  const Cubic(0, 0, 1, 1);
}
''';
    const duration = 'const Duration(milliseconds: 100)';
    const curve = 'Curves.easeIn';
    const cubic = 'const Cubic(0, 0, 1, 1)';
    await assertDiagnostics(source, [
      lint(_offsetOf(source, duration), duration.length),
      lint(_offsetOf(source, curve), curve.length),
      lint(_offsetOf(source, cubic), cubic.length),
    ]);
  }

  void test_motionTokenIsAllowed() async {
    final source = r'''
class AthenaMotion {
  static const Object base = 1;
  static const Object standard = 2;
}
void f() {
  AthenaMotion.base;
  AthenaMotion.standard;
}
''';
    await assertNoDiagnostics(source);
  }
}

@reflectiveTest
class NoRawTextStyleTest extends _UiRuleTest {
  @override
  void setUp() {
    rule = NoRawTextStyle();
    super.setUp();
  }

  void test_textStyleConstructor() async {
    final source = r'''
class TextStyle { const TextStyle({double? fontSize}); }
void f() {
  const TextStyle(fontSize: 12);
}
''';
    const snippet = 'const TextStyle(fontSize: 12)';
    await assertDiagnostics(source, [
      lint(_offsetOf(source, snippet), snippet.length),
    ]);
  }

  void test_copyWithIsAllowed() async {
    final source = r'''
class TextStyle {
  const TextStyle({double? fontSize});
  TextStyle copyWith({double? fontSize}) => this;
}
void f(TextStyle style) {
  style.copyWith(fontSize: 12);
}
''';
    await assertNoDiagnostics(source);
  }
}
