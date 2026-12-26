/// 判断工具调用 / 命令是否包含常见高风险操作（仅用于审批卡片的提示，不替代权限控制）。
bool isRiskyCommand(String? rawInput, {String? title}) {
  final text = '${rawInput ?? ''}\n${title ?? ''}'.toLowerCase();
  if (text.trim().isEmpty) return false;
  final patterns = <RegExp>[
    RegExp(r'\brm\s+-[a-z]*[rf]'),
    RegExp(r'\bsudo\b'),
    RegExp(r'\bchmod\b[^\n]*\b[0-7]*7[0-7]*\b'),
    RegExp(r'\bchown\b'),
    RegExp(r'\bdd\s+if='),
    RegExp(r'\bmkfs\b'),
    RegExp(r'\bgit\s+push\b[^\n]*(--force|-f\b)'),
    RegExp(r'\bgit\s+reset\s+--hard\b'),
    RegExp(r'\b(curl|wget)\b[^\n]*\|\s*(sh|bash|zsh)\b'),
    RegExp(r'\b(shutdown|reboot|halt|poweroff)\b'),
    RegExp(r'\bkill(all)?\s+-9\b'),
    RegExp(r'>\s*/dev/sd'),
  ];
  return patterns.any((pattern) => pattern.hasMatch(text));
}
