import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// 可交互控件的视觉状态：悬停、按下与键盘焦点。
class AthenaPressState {
  const AthenaPressState({
    required this.hovered,
    required this.pressed,
    required this.focused,
  });

  final bool hovered;
  final bool pressed;
  final bool focused;

  bool get active => hovered || pressed || focused;
}

/// 统一处理悬停、按下与键盘触发的轻量交互容器。
///
/// Kettu 的界面没有 Material 水波纹，而是在悬停时平滑地改变底色。
class AthenaPressable extends StatefulWidget {
  const AthenaPressable({
    super.key,
    required this.builder,
    this.onTap,
    this.onSecondaryTap,
    this.onLongPress,
    this.borderRadius,
    this.enabled = true,
    this.cursor = SystemMouseCursors.click,
    this.autofocus = false,
    this.focusNode,
    this.semanticLabel,
  });

  final Widget Function(BuildContext context, AthenaPressState state) builder;
  final VoidCallback? onTap;
  final VoidCallback? onSecondaryTap;
  final VoidCallback? onLongPress;
  final BorderRadius? borderRadius;
  final bool enabled;
  final MouseCursor cursor;
  final bool autofocus;
  final FocusNode? focusNode;
  final String? semanticLabel;

  @override
  State<AthenaPressable> createState() => _AthenaPressableState();
}

class _AthenaPressableState extends State<AthenaPressable> {
  bool _hovered = false;
  bool _pressed = false;
  bool _focused = false;

  bool get _active =>
      widget.enabled &&
      (widget.onTap != null ||
          widget.onSecondaryTap != null ||
          widget.onLongPress != null);

  void _set(VoidCallback change) {
    if (!mounted) return;
    setState(change);
  }

  @override
  Widget build(BuildContext context) {
    final state = AthenaPressState(
      hovered: _hovered,
      pressed: _pressed,
      focused: _focused,
    );
    final child = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: _active ? (_) => _set(() => _pressed = true) : null,
      onTapUp: _active ? (_) => _set(() => _pressed = false) : null,
      onTapCancel: _active ? () => _set(() => _pressed = false) : null,
      onTap: _active ? widget.onTap : null,
      onSecondaryTap: _active ? widget.onSecondaryTap : null,
      onLongPress: _active ? widget.onLongPress : null,
      child: widget.builder(context, state),
    );
    return FocusableActionDetector(
      enabled: _active,
      autofocus: widget.autofocus,
      focusNode: widget.focusNode,
      mouseCursor: _active ? widget.cursor : MouseCursor.defer,
      onShowHoverHighlight: (value) => _set(() => _hovered = value),
      onShowFocusHighlight: (value) => _set(() => _focused = value),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            if (_active) widget.onTap?.call();
            return null;
          },
        ),
      },
      child: Semantics(
        button: _active,
        label: widget.semanticLabel,
        child: child,
      ),
    );
  }
}
