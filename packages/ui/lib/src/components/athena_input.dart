import 'package:flutter/material.dart';

import '../theme/athena_tokens.dart';
import '../tokens/athena_radius.dart';
import '../tokens/athena_sizes.dart';
import '../tokens/athena_spacing.dart';
import '../tokens/athena_typography.dart';

/// 统一的无状态输入框外观，供应用内表单复用的构建函数。
InputDecoration athenaInputDecoration(
  BuildContext context, {
  String? hintText,
  Widget? prefixIcon,
  Widget? suffixIcon,
  double radius = AthenaRadius.xl,
  bool filled = true,
}) {
  final colors = context.colors;
  final border = BorderRadius.circular(radius);
  return InputDecoration(
    hintText: hintText,
    hintStyle: AthenaTextStyles.body.copyWith(color: colors.textPlaceholder),
    prefixIcon: prefixIcon,
    suffixIcon: suffixIcon,
    prefixIconConstraints: const BoxConstraints(
      minWidth: AthenaSpacing.xxxl,
      minHeight: AthenaSpacing.xxxl,
    ),
    suffixIconConstraints: const BoxConstraints(
      minWidth: AthenaSpacing.xxxl,
      minHeight: AthenaSpacing.xxxl,
    ),
    filled: filled,
    fillColor: colors.bgSurface,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: AthenaSpacing.md,
      vertical: AthenaSpacing.sm2,
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: border,
      borderSide: BorderSide(
        color: colors.borderDefault,
        width: AthenaSize.borderWidth,
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: border,
      borderSide: BorderSide(
        color: colors.focus,
        width: AthenaSize.borderWidthFocus,
      ),
    ),
    disabledBorder: OutlineInputBorder(
      borderRadius: border,
      borderSide: BorderSide(
        color: colors.borderSubtle,
        width: AthenaSize.borderWidth,
      ),
    ),
  );
}

/// 单行或多行输入框。
class AthenaTextField extends StatelessWidget {
  const AthenaTextField({
    super.key,
    required this.controller,
    this.hintText,
    this.minLines = 1,
    this.maxLines = 1,
    this.onSubmitted,
    this.onChanged,
    this.autofocus = false,
    this.prefixIcon,
    this.suffixIcon,
    this.radius = AthenaRadius.xl,
    this.textStyle,
    this.focusNode,
  });

  final TextEditingController controller;
  final String? hintText;
  final int minLines;
  final int maxLines;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final double radius;
  final TextStyle? textStyle;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return TextField(
      controller: controller,
      focusNode: focusNode,
      autofocus: autofocus,
      minLines: minLines,
      maxLines: maxLines,
      onSubmitted: onSubmitted,
      onChanged: onChanged,
      style: (textStyle ?? AthenaTextStyles.body).copyWith(
        color: colors.textPrimary,
      ),
      cursorColor: colors.focus,
      cursorWidth: 1.5,
      decoration: athenaInputDecoration(
        context,
        hintText: hintText,
        prefixIcon: prefixIcon,
        suffixIcon: suffixIcon,
        radius: radius,
      ),
    );
  }
}
