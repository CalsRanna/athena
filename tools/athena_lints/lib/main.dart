import 'package:analysis_server_plugin/plugin.dart';
import 'package:analysis_server_plugin/registry.dart';

import 'src/rules/no_raw_color.dart';
import 'src/rules/no_raw_motion.dart';
import 'src/rules/no_raw_radius.dart';
import 'src/rules/no_raw_spacing.dart';
import 'src/rules/no_raw_text_style.dart';

/// 分析服务器插件入口。
final plugin = AthenaPlugin();

class AthenaPlugin extends Plugin {
  @override
  String get name => 'athena_lints';

  @override
  void register(PluginRegistry registry) {
    registry.registerLintRule(NoRawColor());
    registry.registerLintRule(NoRawSpacing());
    registry.registerLintRule(NoRawRadius());
    registry.registerLintRule(NoRawMotion());
    registry.registerLintRule(NoRawTextStyle());
  }
}
