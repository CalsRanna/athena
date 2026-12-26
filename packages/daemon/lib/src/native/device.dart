import 'dart:convert';
import 'dart:io';

import 'package:athena_core/athena_core.dart';

typedef ProcessRunner = Future<ProcessResult> Function(
  String executable,
  List<String> args,
);

Future<ProcessResult> _defaultRun(String executable, List<String> args) =>
    Process.run(executable, args);

/// 设备控制：列出 Android（adb）与 iOS 模拟器（xcrun simctl）设备。
class DeviceTools {
  DeviceTools({ProcessRunner? run}) : _run = run ?? _defaultRun;

  final ProcessRunner _run;

  Future<List<DeviceInfo>> listDevices() async {
    final devices = <DeviceInfo>[];
    try {
      final result = await _run('adb', ['devices']);
      if (result.exitCode == 0) {
        for (final line in '${result.stdout}'.split('\n').skip(1)) {
          final parts = line.trim().split(RegExp(r'\s+'));
          if (parts.length < 2) continue;
          devices.add(
            DeviceInfo(
              id: parts[0],
              name: parts[0],
              platform: 'android',
              state: parts[1],
            ),
          );
        }
      }
    } on Object {
      // 未安装 adb 时忽略。
    }
    if (Platform.isMacOS) {
      try {
        final result = await _run('xcrun', [
          'simctl',
          'list',
          'devices',
          'booted',
          '--json',
        ]);
        if (result.exitCode == 0) {
          final decoded = jsonDecode('${result.stdout}');
          if (decoded is Map && decoded['devices'] is Map) {
            for (final runtime in (decoded['devices'] as Map).values) {
              if (runtime is! List) continue;
              for (final item in runtime) {
                if (item is! Map) continue;
                final udid = item['udid'];
                final name = item['name'];
                final state = item['state'];
                if (udid is! String) continue;
                devices.add(
                  DeviceInfo(
                    id: udid,
                    name: name is String ? name : udid,
                    platform: 'ios',
                    state: state is String ? state : 'Booted',
                  ),
                );
              }
            }
          }
        }
      } on Object {
        // 未安装 Xcode 命令行工具时忽略。
      }
    }
    return devices;
  }

  /// 点击设备坐标（Android 使用 adb input tap）。
  Future<bool> tap(String deviceId, double x, double y) async {
    try {
      final result = await _run('adb', [
        '-s',
        deviceId,
        'shell',
        'input',
        'tap',
        '${x.round()}',
        '${y.round()}',
      ]);
      return result.exitCode == 0;
    } on Object {
      return false;
    }
  }
}
