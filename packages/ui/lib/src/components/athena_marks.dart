import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../icons/athena_icons.dart';
import '../theme/athena_tokens.dart';
import '../tokens/athena_colors.dart';
import '../tokens/athena_typography.dart';

/// Agent 的品牌标记：克劳德为橙色放射星，其余 Agent 用简洁图标区分。
class AthenaAgentMark extends StatelessWidget {
  const AthenaAgentMark({
    super.key,
    required this.agentId,
    this.size = 16,
    this.tint,
  });

  final String agentId;
  final double size;

  /// 覆盖标记颜色（例如放在品牌橙底色上时用 `onFill`）。
  final Color? tint;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final id = agentId.toLowerCase();
    if (id == 'claude-code' || id == 'claude') {
      return SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _StarburstPainter(tint ?? colors.accent)),
      );
    }
    final (Color baseColor, IconData? icon, String? glyph) = switch (id) {
      'fake' => (colors.agentViolet, AthenaIcons.bot, null),
      'codex' => (colors.agentGreen, AthenaIcons.terminal, null),
      'pi' => (colors.controlOn, null, 'π'),
      'antigravity' => (colors.agentTeal, AthenaIcons.publicGlobe, null),
      'opencode' => (colors.agentAmber, AthenaIcons.code, null),
      'gemini' => (colors.agentTeal, AthenaIcons.sparkles, null),
      _ => (colors.agentSlate, AthenaIcons.sparkles, null),
    };
    final color = tint ?? baseColor;
    if (glyph != null) {
      return SizedBox.square(
        dimension: size,
        child: Center(
          child: Text(
            glyph,
            style: AthenaTextStyles.bodyStrong.copyWith(
              color: color,
              fontSize: size * 0.95,
              height: 1,
            ),
          ),
        ),
      );
    }
    return Icon(icon, size: size, color: color);
  }
}

/// Kettu 的 Claude 星芒：八条圆头射线，长短交替。
class _StarburstPainter extends CustomPainter {
  const _StarburstPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = math.max(1, size.width * 0.115)
      ..strokeCap = StrokeCap.round;
    final center = Offset(size.width / 2, size.height / 2);
    final outer = size.width * 0.47;
    final inner = size.width * 0.36;
    const rays = 8;
    for (var i = 0; i < rays; i++) {
      final angle = (math.pi * 2 / rays) * i - math.pi / 2;
      final radius = i.isEven ? outer : inner;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(center, center + direction * radius, paint);
    }
    // 斜向的四条短射线，让星芒更饱满。
    for (var i = 0; i < 4; i++) {
      final angle = (math.pi * 2 / 4) * i - math.pi / 4;
      final direction = Offset(math.cos(angle), math.sin(angle));
      canvas.drawLine(center, center + direction * (size.width * 0.31), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _StarburstPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Athena 品牌标记：橙色圆角方块上的白色猫头鹰面孔。
class AthenaBrandMark extends StatelessWidget {
  const AthenaBrandMark({super.key, this.size = 22});

  final double size;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _BrandMarkPainter(colors)),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter(this.colors);

  final AthenaColors colors;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final radius = Radius.circular(size.width * 0.28);
    final tile = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.lerp(colors.accent, colors.onFill, 0.14)!,
          colors.accent,
          Color.lerp(colors.accent, colors.scrim, 0.22)!,
        ],
      ).createShader(rect);
    canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), tile);

    final white = Paint()..color = colors.onFill.withValues(alpha: 0.96);
    final centerY = size.height * 0.4;
    final eyeRadius = size.width * 0.175;
    final left = Offset(size.width * 0.33, centerY);
    final right = Offset(size.width * 0.67, centerY);
    canvas.drawCircle(left, eyeRadius, white);
    canvas.drawCircle(right, eyeRadius, white);

    // 瞳孔用品牌橙，形成猫头鹰双眼。
    final pupil = Paint()
      ..color = Color.lerp(colors.accent, colors.scrim, 0.25)!;
    canvas.drawCircle(left, eyeRadius * 0.46, pupil);
    canvas.drawCircle(right, eyeRadius * 0.46, pupil);

    // 小喙：位于双眼下方中央的倒三角。
    final beak = Path()
      ..moveTo(size.width * 0.5, size.height * 0.53)
      ..lineTo(size.width * 0.575, size.height * 0.63)
      ..lineTo(size.width * 0.425, size.height * 0.63)
      ..close();
    canvas.drawPath(beak, white);
  }

  @override
  bool shouldRepaint(covariant _BrandMarkPainter oldDelegate) =>
      oldDelegate.colors != colors;
}

/// 加载中的小圆环（Kettu 的 ring spinner）。
class AthenaSpinner extends StatelessWidget {
  const AthenaSpinner({
    super.key,
    this.size = 14,
    this.color,
    this.stroke = 1.6,
  });

  final double size;
  final Color? color;
  final double stroke;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        strokeWidth: stroke,
        valueColor: AlwaysStoppedAnimation<Color>(color ?? colors.iconDefault),
        backgroundColor: colors.borderSubtle,
      ),
    );
  }
}

/// 状态圆点。
class AthenaStatusDot extends StatelessWidget {
  const AthenaStatusDot({
    super.key,
    required this.color,
    this.size = 6,
    this.glow = false,
  });

  final Color color;
  final double size;
  final bool glow;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        boxShadow: glow
            ? [BoxShadow(color: color.withValues(alpha: 0.35), spreadRadius: 3)]
            : null,
      ),
    );
  }
}
