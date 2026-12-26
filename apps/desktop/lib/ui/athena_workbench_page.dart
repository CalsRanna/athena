import 'dart:async';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/src/command_risk.dart';
import 'package:athena_desktop/src/l10n.dart';
import 'package:athena_desktop/src/theme_preference.dart';
import 'package:athena_desktop/src/window_chrome.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr/qr.dart';

/// 回答权限请求的回调：传入请求 id 与选项 id。
typedef PermissionResponder = void Function(String requestId, String optionId);

/// 提交结构化提问回答的回调。
typedef QuestionResponder = void Function(
  String requestId,
  List<QuestionAnswer> answers,
);

/// 统一右侧面板的标签页。
enum _PanelTab {
  diff('Diff', 'Diff 审查'),
  files('文件', '文件'),
  git('Git', 'Git'),
  search('搜索', '搜索'),
  terminal('终端', '终端'),
  ask('问答', '旁路问答'),
  routines('任务', '定时任务'),
  workflows('流程', '工作流'),
  usage('用量', '用量与费用'),
  artifacts('制品', 'Artifacts'),
  extensions('扩展', '扩展'),
  tools('工具', '内置工具'),
  remote('远程', '远程访问');

  const _PanelTab(this.label, this.title);

  final String label;
  final String title;

  String labelFor(BuildContext context) => switch (this) {
    _PanelTab.diff => 'Diff',
    _PanelTab.files => l10n(context, '文件', 'Files'),
    _PanelTab.git => 'Git',
    _PanelTab.search => l10n(context, '搜索', 'Search'),
    _PanelTab.terminal => l10n(context, '终端', 'Terminal'),
    _PanelTab.ask => l10n(context, '问答', 'Ask'),
    _PanelTab.routines => l10n(context, '任务', 'Tasks'),
    _PanelTab.workflows => l10n(context, '流程', 'Flows'),
    _PanelTab.usage => l10n(context, '用量', 'Usage'),
    _PanelTab.artifacts => l10n(context, '制品', 'Artifacts'),
    _PanelTab.extensions => l10n(context, '扩展', 'Extensions'),
    _PanelTab.tools => l10n(context, '工具', 'Tools'),
    _PanelTab.remote => l10n(context, '远程', 'Remote'),
  };

  String titleFor(BuildContext context) => switch (this) {
    _PanelTab.diff => l10n(context, 'Diff 审查', 'Diff review'),
    _PanelTab.files => l10n(context, '文件', 'Files'),
    _PanelTab.git => 'Git',
    _PanelTab.search => l10n(context, '搜索', 'Search'),
    _PanelTab.terminal => l10n(context, '终端', 'Terminal'),
    _PanelTab.ask => l10n(context, '旁路问答', 'Side question'),
    _PanelTab.routines => l10n(context, '定时任务', 'Routines'),
    _PanelTab.workflows => l10n(context, '工作流', 'Workflows'),
    _PanelTab.usage => l10n(context, '用量与费用', 'Usage & cost'),
    _PanelTab.artifacts => 'Artifacts',
    _PanelTab.extensions => l10n(context, '扩展', 'Extensions'),
    _PanelTab.tools => l10n(context, '内置工具', 'Built-in tools'),
    _PanelTab.remote => l10n(context, '远程访问', 'Remote access'),
  };

  IconData get icon => switch (this) {
    _PanelTab.diff => AthenaIcons.diff,
    _PanelTab.files => AthenaIcons.folder,
    _PanelTab.git => AthenaIcons.gitBranch,
    _PanelTab.search => AthenaIcons.search,
    _PanelTab.terminal => AthenaIcons.terminal,
    _PanelTab.ask => AthenaIcons.help,
    _PanelTab.routines => AthenaIcons.schedule,
    _PanelTab.workflows => AthenaIcons.schema,
    _PanelTab.usage => AthenaIcons.donut,
    _PanelTab.artifacts => AthenaIcons.artifacts,
    _PanelTab.extensions => AthenaIcons.extension,
    _PanelTab.tools => AthenaIcons.wrench,
    _PanelTab.remote => AthenaIcons.devices,
  };
}

/// Athena 最小工作台：左侧会话列表，右侧对话区与输入框。
class AthenaWorkbenchPage extends StatefulWidget {
  const AthenaWorkbenchPage({super.key, this.controller});

  /// 可注入的控制器（测试用）；省略时连接本地 daemon。
  final WorkbenchController? controller;

  @override
  State<AthenaWorkbenchPage> createState() => _AthenaWorkbenchPageState();
}

class _AthenaWorkbenchPageState extends State<AthenaWorkbenchPage> {
  late final WorkbenchController _controller;
  late final bool _ownsController;
  _PanelTab? _panelTab;
  bool _showPalette = false;
  bool _showOverview = false;
  bool _showReport = false;
  bool _showUpdate = false;
  final TextEditingController _paletteQuery = TextEditingController();

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? WorkbenchController();
    unawaited(_controller.start());
  }

  @override
  void dispose() {
    _paletteQuery.dispose();
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  void _togglePanelTab(_PanelTab tab) {
    setState(() => _panelTab = _panelTab == tab ? null : tab);
  }

  void _selectPanelTab(_PanelTab? tab) {
    setState(() => _panelTab = tab);
  }

  void _toggleOverview() {
    setState(() => _showOverview = !_showOverview);
  }

  void _openPalette() {
    if (_controller.connectionState != WorkbenchConnectionState.connected) {
      return;
    }
    _paletteQuery.clear();
    setState(() => _showPalette = true);
  }

  void _closePalette() {
    if (!_showPalette) return;
    setState(() => _showPalette = false);
  }

  void _openReport() {
    setState(() => _showReport = true);
  }

  void _cycleTheme() {
    final preferences = ThemePreferenceScope.maybeOf(context);
    if (preferences == null) return;
    preferences.cycle();
    setState(() {});
  }

  void _cycleLanguage() {
    final preferences = LocalePreferenceScope.maybeOf(context);
    if (preferences == null) return;
    preferences.cycle();
    setState(() {});
  }

  void _openUpdate() {
    setState(() => _showUpdate = true);
  }

  void _closeUpdate() {
    if (!_showUpdate) return;
    setState(() => _showUpdate = false);
  }

  void _closeReport() {
    if (!_showReport) return;
    setState(() => _showReport = false);
  }

  List<_PaletteAction> _paletteActions() {
    final controller = _controller;
    final actions = <_PaletteAction>[
      _PaletteAction(
        label: l10n(context, '新建会话', 'New session'),
        hint: l10n(context, '当前窗格', 'Current pane'),
        onRun: () => unawaited(controller.createSession()),
      ),
      _PaletteAction(
        label: l10n(context, '添加分屏', 'Add pane'),
        hint: l10n(
          context,
          '最多 ${WorkbenchController.maxPanes} 格',
          'Up to ${WorkbenchController.maxPanes} panes',
        ),
        onRun: () => unawaited(controller.addPane()),
      ),
      if (controller.selectedSessionId != null)
        _PaletteAction(
          label: '分叉当前会话',
          onRun: () => unawaited(controller.forkSession()),
        ),
      if (controller.selectedSessionId != null)
        for (final agent in controller.agents)
          if (agent.available &&
              agent.id != controller.snapshot?.session.agentId)
            _PaletteAction(
              label: '交接给 ${agent.name}',
              onRun: () => unawaited(controller.handoffSession(agent.id)),
            ),
      _PaletteAction(
        label: _showOverview
            ? l10n(context, '返回工作台', 'Back to workbench')
            : l10n(context, '打开总览', 'Open overview'),
        onRun: _toggleOverview,
      ),
      _PaletteAction(
        label: l10n(context, '选择文件夹…', 'Choose folder…'),
        onRun: () => unawaited(controller.chooseProject()),
      ),
      _PaletteAction(
        label: l10n(
          context,
          '语言：${LocalePreferenceScope.languageOf(context).label}',
          'Language: ${LocalePreferenceScope.languageOf(context).label}',
        ),
        onRun: _cycleLanguage,
      ),
      _PaletteAction(
        label: l10n(
          context,
          '切换主题：${ThemePreferenceScope.maybeOf(context)?.label ?? '跟随系统'}',
          'Theme: ${ThemePreferenceScope.maybeOf(context)?.englishLabel ?? 'System'}',
        ),
        onRun: _cycleTheme,
      ),
      _PaletteAction(
        label: l10n(context, '检查更新', 'Check for updates'),
        onRun: _openUpdate,
      ),
      _PaletteAction(
        label: l10n(context, '报告问题…', 'Report a problem…'),
        onRun: _openReport,
      ),
      if (controller.selectedProjectPath != null)
        _PaletteAction(label: '清除工作目录', onRun: controller.clearProject),
      if (controller.isTurnRunning)
        _PaletteAction(
          label: '停止当前回合',
          onRun: () => unawaited(controller.cancelTurn()),
        ),
      for (final tab in _PanelTab.values)
        _PaletteAction(
          label: tab == _PanelTab.diff
              ? (_panelTab == tab ? '隐藏 Diff 面板' : '打开 Diff 面板')
              : (_panelTab == tab ? '关闭面板：${tab.title}' : '打开面板：${tab.title}'),
          onRun: () => _togglePanelTab(tab),
        ),
      for (final agent in controller.agents)
        if (agent.available)
          _PaletteAction(
            label: '切换 Agent：${agent.name}',
            hint: agent.id == controller.selectedAgentId ? '当前' : null,
            onRun: () => controller.selectAgent(agent.id),
          ),
      for (final summary in controller.sessions)
        _PaletteAction(
          label: '打开会话：${summary.title ?? '新会话'}',
          hint: summary.id == controller.selectedSessionId ? '当前' : null,
          onRun: () => unawaited(controller.selectSession(summary.id)),
        ),
    ];
    final query = _paletteQuery.text.trim().toLowerCase();
    if (query.isEmpty) return actions;
    return [
      for (final action in actions)
        if (action.label.toLowerCase().contains(query)) action,
    ];
  }

  void _runPaletteAction(_PaletteAction action) {
    _closePalette();
    action.onRun();
  }

  void _handleEscape() {
    if (_showPalette) {
      _closePalette();
      return;
    }
    if (_showReport) {
      _closeReport();
      return;
    }
    if (_showUpdate) {
      _closeUpdate();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final state = _controller.connectionState;
        final connected = state == WorkbenchConnectionState.connected;
        final scaffold = Scaffold(
          body: switch (state) {
            WorkbenchConnectionState.connecting => const _StatusView(
              message: '正在连接本地 daemon…',
            ),
            WorkbenchConnectionState.error => _StatusView(
              title: '无法连接 daemon',
              message: _controller.connectionError ?? '连接失败',
              actionLabel: '重试',
              onAction: () => unawaited(_controller.retry()),
              showProgress: false,
            ),
            WorkbenchConnectionState.connected => _ConnectedWorkbench(
              controller: _controller,
              panelTab: _panelTab,
              onTogglePanelTab: _togglePanelTab,
              onSelectPanelTab: _selectPanelTab,
              onOpenPalette: _openPalette,
              showOverview: _showOverview,
              onToggleOverview: _toggleOverview,
              onCycleTheme: _cycleTheme,
              onCycleLanguage: _cycleLanguage,
              onOpenUpdate: _openUpdate,
              onOpenReport: _openReport,
            ),
          },
        );
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.keyK, meta: true):
                _openPalette,
            const SingleActivator(LogicalKeyboardKey.keyK, control: true):
                _openPalette,
            if (connected) ...{
              const SingleActivator(LogicalKeyboardKey.keyN, meta: true): () =>
                  unawaited(_controller.createSession()),
              const SingleActivator(
                LogicalKeyboardKey.keyN,
                control: true,
              ): () =>
                  unawaited(_controller.createSession()),
            },
            const SingleActivator(LogicalKeyboardKey.escape): _handleEscape,
          },
          child: Focus(
            autofocus: true,
            child: Stack(
              children: [
                Positioned.fill(child: scaffold),
                if (connected && _controller.notice != null)
                  Positioned(
                    right: AthenaSpacing.xl,
                    bottom: AthenaSpacing.xl,
                    child: TweenAnimationBuilder<double>(
                      key: ValueKey(_controller.notice!.message),
                      tween: Tween<double>(begin: 0, end: 1),
                      duration: AthenaMotion.slow,
                      curve: AthenaMotion.standard,
                      builder: (context, value, child) {
                        return Opacity(
                          opacity: value,
                          child: Transform.translate(
                            offset: Offset(0, (1 - value) * 12),
                            child: child,
                          ),
                        );
                      },
                      child: _NoticeToast(
                        notice: _controller.notice!,
                        onOpen: () => unawaited(_controller.openNotice()),
                        onDismiss: _controller.dismissNotice,
                      ),
                    ),
                  ),
                if (_showPalette && connected)
                  Positioned.fill(
                    child: _CommandPalette(
                      queryController: _paletteQuery,
                      actions: _paletteActions(),
                      onQueryChanged: () => setState(() {}),
                      onSelect: _runPaletteAction,
                      onClose: _closePalette,
                    ),
                  ),
                if (_showReport && connected)
                  Positioned.fill(
                    child: _ProblemReportDialog(
                      controller: _controller,
                      onClose: _closeReport,
                    ),
                  ),
                if (_showUpdate && connected)
                  Positioned.fill(
                    child: _UpdateDialog(
                      controller: _controller,
                      onClose: _closeUpdate,
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _NoticeToast extends StatelessWidget {
  const _NoticeToast({
    required this.notice,
    required this.onOpen,
    required this.onDismiss,
  });

  final WorkbenchNoticeItem notice;
  final VoidCallback onOpen;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.xxl);
    return Container(
      constraints: const BoxConstraints(maxWidth: 360),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: radius,
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: AthenaShadows.toast(context),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(AthenaSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Icon(
                  AthenaIcons.notifications,
                  size: AthenaSize.iconSm,
                  color: colors.attention,
                ),
                const SizedBox(width: AthenaSpacing.xs2),
                Text(
                  l10n(context, '通知', 'Notice'),
                  style: AthenaTextStyles.captionStrong.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AthenaSpacing.xs),
            Text(
              notice.message,
              style: AthenaTextStyles.body.copyWith(color: colors.textPrimary),
            ),
            const SizedBox(height: AthenaSpacing.sm2),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AthenaButton(
                  label: l10n(context, '关闭', 'Dismiss'),
                  variant: AthenaButtonVariant.ghost,
                  size: AthenaButtonSize.sm,
                  onPressed: onDismiss,
                ),
                const SizedBox(width: AthenaSpacing.xs),
                AthenaButton(
                  label: l10n(context, '查看', 'View'),
                  variant: AthenaButtonVariant.primary,
                  size: AthenaButtonSize.sm,
                  onPressed: onOpen,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PaletteAction {
  const _PaletteAction({required this.label, this.hint, required this.onRun});

  final String label;
  final String? hint;
  final VoidCallback onRun;
}

class _UpdateDialog extends StatefulWidget {
  const _UpdateDialog({required this.controller, required this.onClose});

  final WorkbenchController controller;
  final VoidCallback onClose;

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  UpdateStatus? _status;
  bool _loading = true;
  bool _downloading = false;
  bool _applying = false;
  String? _error;
  String? _applyMessage;
  String? _downloadPath;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final status = await widget.controller.checkForUpdates();
      if (!mounted) return;
      setState(() {
        _status = status;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _download() async {
    final url = _status?.url;
    if (url == null || _downloading) return;
    setState(() {
      _downloading = true;
      _error = null;
      _downloadPath = null;
    });
    try {
      final result = await widget.controller.downloadUpdate(url);
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _downloadPath = result.path;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _downloading = false;
        _error = formatPortErrorMessage(error);
      });
    }
  }

  Future<void> _apply() async {
    final path = _downloadPath;
    if (path == null || _applying) return;
    setState(() {
      _applying = true;
      _error = null;
      _applyMessage = null;
    });
    try {
      final result = await widget.controller.applyUpdate(path);
      if (!mounted) return;
      setState(() {
        _applying = false;
        _applyMessage = result.launched
            ? l10n(
                context,
                '已打开更新文件，请按安装器提示完成更新',
                'Update file opened; follow the installer to finish',
              )
            : l10n(
                context,
                '无法打开更新文件${result.output.isEmpty ? '' : '：${result.output}'}',
                'Could not open update file${result.output.isEmpty ? '' : ': ${result.output}'}',
              );
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _applying = false;
        _error = formatPortErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textSecondary,
    );
    final status = _status;
    return AthenaDialog(
      title: l10n(context, '检查更新', 'Check for updates'),
      subtitle: l10n(
        context,
        '当前版本：$athenaVersion',
        'Current version: $athenaVersion',
      ),
      icon: AthenaIcons.systemUpdate,
      closeTooltip: l10n(context, '关闭', 'Close'),
      onClose: widget.onClose,
      actions: [
        AthenaButton(
          key: const ValueKey('update-close'),
          label: l10n(context, '关闭', 'Close'),
          onPressed: widget.onClose,
        ),
      ],
      children: [
        if (_error != null) ...[
          _PanelError(text: _error!),
          const SizedBox(height: AthenaSpacing.md),
        ],
        if (_loading)
          Row(
            children: [
              const AthenaSpinner(size: 16),
              const SizedBox(width: AthenaSpacing.sm2),
              Text(
                l10n(context, '正在检查更新源…', 'Checking update feed…'),
                style: caption,
              ),
            ],
          )
        else if (status != null) ...[
          if (status.error != null)
            Text(
              l10n(
                context,
                '检查失败：${status.error}',
                'Check failed: ${status.error}',
              ),
              style: AthenaTextStyles.caption.copyWith(color: colors.danger),
            )
          else if (status.available) ...[
            Row(
              children: [
                Icon(
                  AthenaIcons.newReleases,
                  size: AthenaSize.iconMd,
                  color: colors.accent,
                ),
                const SizedBox(width: AthenaSpacing.sm),
                Expanded(
                  child: Text(
                    l10n(
                      context,
                      '发现新版本 ${status.latestVersion}',
                      'New version ${status.latestVersion} available',
                    ),
                    style: AthenaTextStyles.bodyStrong.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            if (status.notes != null) ...[
              const SizedBox(height: AthenaSpacing.sm),
              Container(
                padding: const EdgeInsets.all(AthenaSpacing.md),
                decoration: BoxDecoration(
                  color: colors.bgSubtle,
                  borderRadius: BorderRadius.circular(AthenaRadius.row),
                ),
                child: Text(status.notes!, style: caption),
              ),
            ],
            const SizedBox(height: AthenaSpacing.md),
            if (status.url != null)
              Align(
                alignment: Alignment.centerLeft,
                child: AthenaButton(
                  key: const ValueKey('update-download'),
                  label: _downloading
                      ? l10n(context, '下载中…', 'Downloading…')
                      : l10n(context, '下载更新', 'Download update'),
                  icon: AthenaIcons.download,
                  variant: AthenaButtonVariant.primary,
                  onPressed: _downloading ? null : () => unawaited(_download()),
                ),
              )
            else
              Text(
                l10n(context, '更新源未提供下载地址', 'Update feed has no download URL'),
                style: caption,
              ),
          ] else
            Row(
              children: [
                Icon(
                  AthenaIcons.verified,
                  size: AthenaSize.iconMd,
                  color: colors.success,
                ),
                const SizedBox(width: AthenaSpacing.sm),
                Expanded(
                  child: Text(
                    l10n(
                      context,
                      '已是最新版本 ${status.currentVersion}',
                      'Up to date: ${status.currentVersion}',
                    ),
                    style: AthenaTextStyles.bodyStrong.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          if (_downloadPath != null) ...[
            const SizedBox(height: AthenaSpacing.md),
            Text(
              l10n(context, '已下载：$_downloadPath', 'Downloaded: $_downloadPath'),
              style: AthenaTextStyles.caption.copyWith(color: colors.success),
            ),
            const SizedBox(height: AthenaSpacing.sm),
            Align(
              alignment: Alignment.centerLeft,
              child: AthenaButton(
                key: const ValueKey('update-open'),
                label: _applying
                    ? l10n(context, '打开中…', 'Opening…')
                    : l10n(context, '打开更新文件', 'Open update file'),
                icon: AthenaIcons.openInNew,
                variant: AthenaButtonVariant.primary,
                onPressed: _applying ? null : () => unawaited(_apply()),
              ),
            ),
          ],
          if (_applyMessage != null) ...[
            const SizedBox(height: AthenaSpacing.sm),
            Text(
              _applyMessage!,
              style: AthenaTextStyles.caption.copyWith(color: colors.success),
            ),
          ],
        ],
      ],
    );
  }
}

class _ProblemReportDialog extends StatefulWidget {
  const _ProblemReportDialog({required this.controller, required this.onClose});

  final WorkbenchController controller;
  final VoidCallback onClose;

  @override
  State<_ProblemReportDialog> createState() => _ProblemReportDialogState();
}

class _ProblemReportDialogState extends State<_ProblemReportDialog> {
  final TextEditingController _title = TextEditingController();
  final TextEditingController _details = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _savedPath;

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _title.text.trim();
    final details = _details.text.trim();
    if (title.isEmpty || details.isEmpty) {
      setState(() => _error = '请填写标题与详细描述');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _savedPath = null;
    });
    try {
      final result = await widget.controller.createProblemReport(
        ProblemReportCreateParams(
          title: title,
          details: details,
          context: {
            'platform': defaultTargetPlatform.name,
            'version': athenaVersion,
          },
        ),
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _savedPath = result.path;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = formatPortErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textSecondary,
    );
    return AthenaDialog(
      title: l10n(context, '报告问题', 'Report a problem'),
      subtitle: l10n(
        context,
        '报告会保存到本地 daemon 数据目录（~/.athena/reports），不会自动上传。',
        'The report is saved locally under ~/.athena/reports and is not uploaded automatically.',
      ),
      maxWidth: 560,
      icon: AthenaIcons.bug,
      closeTooltip: l10n(context, '关闭', 'Close'),
      onClose: widget.onClose,
      actions: [
        AthenaButton(
          key: const ValueKey('report-cancel'),
          label: l10n(context, '取消', 'Cancel'),
          onPressed: widget.onClose,
        ),
        AthenaButton(
          key: const ValueKey('report-submit'),
          label: _busy
              ? l10n(context, '保存中…', 'Saving…')
              : l10n(context, '保存报告', 'Save report'),
          icon: AthenaIcons.save,
          variant: AthenaButtonVariant.primary,
          onPressed: _busy ? null : () => unawaited(_submit()),
        ),
      ],
      children: [
        if (_error != null) ...[
          _PanelError(text: _error!),
          const SizedBox(height: AthenaSpacing.md),
        ],
        Text(
          l10n(context, '标题', 'Title'),
          style: AthenaTextStyles.captionStrong.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: AthenaSpacing.xs),
        _panelTextField(
          context,
          key: const ValueKey('report-title'),
          controller: _title,
          autofocus: true,
          hint: l10n(context, '问题标题', 'Title'),
        ),
        const SizedBox(height: AthenaSpacing.md),
        Text(
          l10n(context, '详细描述', 'Details'),
          style: AthenaTextStyles.captionStrong.copyWith(
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: AthenaSpacing.xs),
        _panelTextField(
          context,
          key: const ValueKey('report-details'),
          controller: _details,
          hint: l10n(
            context,
            '复现步骤、期望结果与实际结果',
            'Steps to reproduce, expected and actual result',
          ),
          minLines: 4,
          maxLines: 8,
        ),
        if (_savedPath != null) ...[
          const SizedBox(height: AthenaSpacing.md),
          Container(
            padding: const EdgeInsets.all(AthenaSpacing.sm2),
            decoration: BoxDecoration(
              color: colors.successSoft,
              borderRadius: BorderRadius.circular(AthenaRadius.row),
            ),
            child: Text(
              l10n(context, '报告已保存：$_savedPath', 'Report saved: $_savedPath'),
              style: caption.copyWith(color: colors.success),
            ),
          ),
        ],
      ],
    );
  }
}

class _PaletteMoveIntent extends Intent {
  const _PaletteMoveIntent(this.delta);

  final int delta;
}

class _CommandPalette extends StatefulWidget {
  const _CommandPalette({
    required this.queryController,
    required this.actions,
    required this.onQueryChanged,
    required this.onSelect,
    required this.onClose,
  });

  final TextEditingController queryController;
  final List<_PaletteAction> actions;
  final VoidCallback onQueryChanged;
  final ValueChanged<_PaletteAction> onSelect;
  final VoidCallback onClose;

  @override
  State<_CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<_CommandPalette> {
  int _selected = 0;
  final ScrollController _scroll = ScrollController();
  static const double _rowExtent = AthenaSize.buttonHeight + 2;

  @override
  void didUpdateWidget(covariant _CommandPalette oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.actions.length != widget.actions.length) {
      _selected = 0;
    } else if (widget.actions.isNotEmpty &&
        _selected >= widget.actions.length) {
      _selected = widget.actions.length - 1;
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _move(int delta) {
    if (widget.actions.isEmpty) return;
    setState(() {
      _selected = (_selected + delta).clamp(0, widget.actions.length - 1);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final target = (_selected * _rowExtent).clamp(
        0.0,
        _scroll.position.maxScrollExtent,
      );
      _scroll.animateTo(
        target,
        duration: AthenaMotion.fast,
        curve: AthenaMotion.standard,
      );
    });
  }

  void _runSelected() {
    if (_selected >= 0 && _selected < widget.actions.length) {
      widget.onSelect(widget.actions[_selected]);
    }
  }

  IconData _iconFor(_PaletteAction action) {
    final label = action.label;
    if (label.startsWith('新建会话') || label.startsWith('New session')) {
      return AthenaIcons.edit;
    }
    if (label.startsWith('添加分屏') || label.startsWith('Add pane')) {
      return AthenaIcons.viewColumn;
    }
    if (label.startsWith('分叉') || label.startsWith('Fork')) {
      return AthenaIcons.callSplit;
    }
    if (label.startsWith('交接') || label.startsWith('Hand off')) {
      return AthenaIcons.swapHorizontal;
    }
    if (label.startsWith('打开总览') ||
        label.startsWith('返回工作台') ||
        label.startsWith('Open overview') ||
        label.startsWith('Back to workbench')) {
      return AthenaIcons.gridView;
    }
    if (label.startsWith('选择文件夹') || label.startsWith('Choose folder')) {
      return AthenaIcons.folderOpen;
    }
    if (label.startsWith('清除工作目录') || label.startsWith('Clear workspace')) {
      return AthenaIcons.folderOff;
    }
    if (label.startsWith('语言') || label.startsWith('Language')) {
      return AthenaIcons.language;
    }
    if (label.startsWith('切换主题') || label.startsWith('Theme')) {
      return AthenaIcons.palette;
    }
    if (label.startsWith('检查更新') || label.startsWith('Check for updates')) {
      return AthenaIcons.systemUpdate;
    }
    if (label.startsWith('报告问题') || label.startsWith('Report a problem')) {
      return AthenaIcons.bug;
    }
    if (label.startsWith('停止') || label.startsWith('Stop')) {
      return AthenaIcons.stopCircle;
    }
    if (label.contains('面板') ||
        label.contains('Diff') ||
        label.contains('panel')) {
      return AthenaIcons.sidebar;
    }
    if (label.startsWith('切换 Agent') || label.startsWith('Switch agent')) {
      return AthenaIcons.bot;
    }
    if (label.startsWith('打开会话') || label.startsWith('Open session')) {
      return AthenaIcons.chatBubble;
    }
    return AthenaIcons.chevronRight;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.dialog);
    final actions = widget.actions;
    return Material(
      type: MaterialType.transparency,
      child: GestureDetector(
        onTap: widget.onClose,
        child: ColoredBox(
          color: colors.scrim,
          child: Align(
            alignment: Alignment.topCenter,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AthenaSpacing.xxl,
                AthenaSpacing.huge + AthenaSpacing.xxxl,
                AthenaSpacing.xxl,
                AthenaSpacing.xxl,
              ),
              child: GestureDetector(
                onTap: () {},
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: AthenaMotion.base,
                    curve: AthenaMotion.standard,
                    builder: (context, value, child) {
                      return Opacity(
                        opacity: value,
                        child: Transform.translate(
                          offset: Offset(0, (1 - value) * -8),
                          child: child,
                        ),
                      );
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: colors.bgSurface,
                        borderRadius: radius,
                        border: Border.all(
                          color: colors.borderDefault,
                          width: AthenaSize.borderWidth,
                        ),
                        boxShadow: AthenaShadows.dialog(context),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AthenaSpacing.md,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  AthenaIcons.search,
                                  size: AthenaSize.iconMd,
                                  color: colors.textTertiary,
                                ),
                                const SizedBox(width: AthenaSpacing.sm),
                                Expanded(
                                  child: Shortcuts(
                                    shortcuts: const {
                                      SingleActivator(
                                        LogicalKeyboardKey.arrowDown,
                                      ): _PaletteMoveIntent(
                                        1,
                                      ),
                                      SingleActivator(
                                        LogicalKeyboardKey.arrowUp,
                                      ): _PaletteMoveIntent(
                                        -1,
                                      ),
                                    },
                                    child: Actions(
                                      actions: {
                                        _PaletteMoveIntent:
                                            CallbackAction<_PaletteMoveIntent>(
                                              onInvoke: (intent) {
                                                _move(intent.delta);
                                                return null;
                                              },
                                            ),
                                      },
                                      child: TextField(
                                        controller: widget.queryController,
                                        autofocus: true,
                                        onChanged: (_) {
                                          widget.onQueryChanged();
                                        },
                                        onSubmitted: (_) => _runSelected(),
                                        style: AthenaTextStyles.body.copyWith(
                                          color: colors.textPrimary,
                                          fontSize: 15,
                                        ),
                                        cursorColor: colors.focus,
                                        decoration: InputDecoration.collapsed(
                                          hintText: '搜索命令或会话…',
                                          hintStyle: AthenaTextStyles.body
                                              .copyWith(
                                                color: colors.textPlaceholder,
                                                fontSize: 15,
                                              ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: AthenaSpacing.sm),
                                const AthenaKeycap(label: 'esc'),
                              ],
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: AthenaSpacing.sm2,
                            ),
                            child: SizedBox(
                              height: AthenaSize.borderWidth,
                              child: ColoredBox(color: colors.borderSubtle),
                            ),
                          ),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxHeight: 340),
                            child: actions.isEmpty
                                ? Padding(
                                    padding: const EdgeInsets.all(
                                      AthenaSpacing.xxl,
                                    ),
                                    child: Center(
                                      child: Text(
                                        l10n(
                                          context,
                                          '没有匹配的命令',
                                          'No matching commands',
                                        ),
                                        style: AthenaTextStyles.caption
                                            .copyWith(
                                              color: colors.textTertiary,
                                            ),
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    controller: _scroll,
                                    shrinkWrap: true,
                                    padding: const EdgeInsets.fromLTRB(
                                      AthenaSpacing.xs2,
                                      AthenaSpacing.none,
                                      AthenaSpacing.xs2,
                                      AthenaSpacing.sm,
                                    ),
                                    itemCount: actions.length,
                                    itemBuilder: (context, index) {
                                      final action = actions[index];
                                      return Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: AthenaSpacing.xxs,
                                        ),
                                        child: _PaletteRow(
                                          label: action.label,
                                          hint: action.hint,
                                          icon: _iconFor(action),
                                          highlighted: index == _selected,
                                          onTap: () => widget.onSelect(action),
                                          onHover: () {
                                            if (_selected != index) {
                                              setState(() => _selected = index);
                                            }
                                          },
                                        ),
                                      );
                                    },
                                  ),
                          ),
                          Container(
                            height: AthenaSpacing.xxl2 + AthenaSpacing.xs,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AthenaSpacing.md,
                            ),
                            decoration: BoxDecoration(
                              color: colors.composerTrayBg,
                              border: Border(
                                top: BorderSide(
                                  color: colors.borderSubtle,
                                  width: AthenaSize.borderWidth,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                const AthenaKeycap(label: '↑'),
                                const SizedBox(width: AthenaSpacing.xxs),
                                const AthenaKeycap(label: '↓'),
                                const SizedBox(width: AthenaSpacing.xs2),
                                Text(
                                  l10n(context, '选择', 'Navigate'),
                                  style: AthenaTextStyles.caption.copyWith(
                                    color: colors.textTertiary,
                                  ),
                                ),
                                const SizedBox(width: AthenaSpacing.md),
                                const AthenaKeycap(label: '↵'),
                                const SizedBox(width: AthenaSpacing.xs2),
                                Text(
                                  l10n(context, '执行', 'Run'),
                                  style: AthenaTextStyles.caption.copyWith(
                                    color: colors.textTertiary,
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  l10n(
                                    context,
                                    '${actions.length} 个结果',
                                    '${actions.length} results',
                                  ),
                                  style: AthenaTextStyles.caption.copyWith(
                                    color: colors.textTertiary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PaletteRow extends StatelessWidget {
  const _PaletteRow({
    required this.label,
    required this.icon,
    required this.highlighted,
    required this.onTap,
    this.onHover,
    this.hint,
  });

  final String label;
  final String? hint;
  final IconData icon;
  final bool highlighted;
  final VoidCallback onTap;
  final VoidCallback? onHover;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.row);
    return MouseRegion(
      onEnter: (_) => onHover?.call(),
      child: AthenaPressable(
        onTap: onTap,
        borderRadius: radius,
        semanticLabel: label,
        builder: (context, state) {
          final active = state.active || highlighted;
          return Container(
            height: AthenaSize.buttonHeight,
            padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.sm2),
            decoration: BoxDecoration(
              color: active
                  ? (state.active ? colors.bgSelected : colors.bgHover)
                  : AthenaColors.transparent,
              borderRadius: radius,
            ),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: AthenaSize.iconMd,
                  color: active ? colors.textPrimary : colors.iconDefault,
                ),
                const SizedBox(width: AthenaSpacing.sm2),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AthenaTextStyles.ui.copyWith(
                      color: colors.textPrimary,
                      fontWeight: active
                          ? AthenaFontWeight.medium
                          : AthenaFontWeight.normal,
                    ),
                  ),
                ),
                if (hint != null) ...[
                  const SizedBox(width: AthenaSpacing.sm),
                  Text(
                    hint!,
                    style: AthenaTextStyles.caption.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ConnectedWorkbench extends StatefulWidget {
  const _ConnectedWorkbench({
    required this.controller,
    required this.panelTab,
    required this.onTogglePanelTab,
    required this.onSelectPanelTab,
    required this.onOpenPalette,
    required this.showOverview,
    required this.onToggleOverview,
    required this.onCycleTheme,
    required this.onCycleLanguage,
    required this.onOpenUpdate,
    required this.onOpenReport,
  });

  final WorkbenchController controller;
  final _PanelTab? panelTab;
  final ValueChanged<_PanelTab> onTogglePanelTab;
  final ValueChanged<_PanelTab?> onSelectPanelTab;
  final VoidCallback onOpenPalette;
  final bool showOverview;
  final VoidCallback onToggleOverview;
  final VoidCallback onCycleTheme;
  final VoidCallback onCycleLanguage;
  final VoidCallback onOpenUpdate;
  final VoidCallback onOpenReport;

  @override
  State<_ConnectedWorkbench> createState() => _ConnectedWorkbenchState();
}

class _ConnectedWorkbenchState extends State<_ConnectedWorkbench> {
  double _sidebarWidth = AthenaSize.sidebarWidth;
  double _panelWidth = AthenaSize.diffPanelWidth;

  void _resizeSidebar(double delta) {
    final next = (_sidebarWidth + delta).clamp(
      AthenaSize.sidebarMinWidth,
      AthenaSize.sidebarMaxWidth,
    );
    if (next != _sidebarWidth) setState(() => _sidebarWidth = next);
  }

  void _resizePanel(double delta) {
    final next = (_panelWidth + delta).clamp(
      AthenaSize.panelMinWidth,
      AthenaSize.panelMaxWidth,
    );
    if (next != _panelWidth) setState(() => _panelWidth = next);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final controller = widget.controller;
    final panelTab = widget.panelTab;
    final showOverview = widget.showOverview;
    final diffs = _collectSessionDiffs(controller.snapshot);
    final showPanel = panelTab;
    return ColoredBox(
      color: colors.bgSidebar,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Sidebar(
            controller: controller,
            width: _sidebarWidth,
            panelTab: panelTab,
            showOverview: showOverview,
            onOpenPalette: widget.onOpenPalette,
            onOpenOverview: widget.onToggleOverview,
            onTogglePanel: () => widget.onSelectPanelTab(
              panelTab == null ? _PanelTab.diff : null,
            ),
            onSelectPanelTab: widget.onSelectPanelTab,
            onOpenUpdate: widget.onOpenUpdate,
            onOpenReport: widget.onOpenReport,
          ),
          _ResizeHandle(onDrag: _resizeSidebar),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _WindowTopBar(
                  controller: controller,
                  showOverview: showOverview,
                  panelTab: panelTab,
                  onOpenPalette: widget.onOpenPalette,
                  onToggleOverview: widget.onToggleOverview,
                  onTogglePanelTab: widget.onTogglePanelTab,
                  onCycleTheme: widget.onCycleTheme,
                  onCycleLanguage: widget.onCycleLanguage,
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(
                      right: AthenaSize.sheetGap,
                      bottom: AthenaSize.sheetGap,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _WorkbenchSheet(
                            child: showOverview
                                ? _OverviewBoard(
                                    controller: controller,
                                    onOpenSession: (sessionId) {
                                      unawaited(
                                        controller.selectSession(sessionId),
                                      );
                                      widget.onToggleOverview();
                                    },
                                  )
                                : _PaneGrid(
                                    controller: controller,
                                    showDiffPanel: panelTab == _PanelTab.diff,
                                    onToggleDiffPanel: () =>
                                        widget.onTogglePanelTab(_PanelTab.diff),
                                  ),
                          ),
                        ),
                        if (!showOverview && showPanel != null) ...[
                          _ResizeHandle(
                            onDrag: (delta) => _resizePanel(-delta),
                          ),
                          TweenAnimationBuilder<double>(
                            key: ValueKey('panel-${showPanel.name}'),
                            tween: Tween<double>(begin: 0, end: 1),
                            duration: AthenaMotion.lg,
                            curve: AthenaMotion.standard,
                            builder: (context, value, child) {
                              return Opacity(
                                opacity: value,
                                child: Transform.translate(
                                  offset: Offset((1 - value) * 16, 0),
                                  child: child,
                                ),
                              );
                            },
                            child: SizedBox(
                              width: _panelWidth,
                              child: _WorkbenchSheet(
                                child: _RightPanel(
                                  controller: controller,
                                  tab: showPanel,
                                  diffs: diffs,
                                  onSelectTab: widget.onSelectPanelTab,
                                  onClose: () => widget.onSelectPanelTab(null),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 侧栏右缘的可拖动分隔线：悬停时亮起，拖动调整侧栏宽度。
class _ResizeHandle extends StatefulWidget {
  const _ResizeHandle({required this.onDrag});

  final ValueChanged<double> onDrag;

  @override
  State<_ResizeHandle> createState() => _ResizeHandleState();
}

class _ResizeHandleState extends State<_ResizeHandle> {
  bool _hovered = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final active = _hovered || _dragging;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => setState(() => _dragging = true),
        onHorizontalDragUpdate: (details) => widget.onDrag(details.delta.dx),
        onHorizontalDragEnd: (_) => setState(() => _dragging = false),
        onHorizontalDragCancel: () => setState(() => _dragging = false),
        child: SizedBox(
          width: AthenaSpacing.xs2,
          child: Center(
            child: AnimatedContainer(
              duration: AthenaMotion.fast,
              curve: AthenaMotion.standard,
              width: active ? 2 : 1,
              height: double.infinity,
              color: active ? colors.borderStrong : colors.borderSubtle,
            ),
          ),
        ),
      ),
    );
  }
}

/// 主工作区的白色“纸张”：圆角、细描边，浮在浅灰桌面上。
class _WorkbenchSheet extends StatelessWidget {
  const _WorkbenchSheet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.bgApp,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

/// 窗口顶栏：当前会话标题与全局动作。
class _WindowTopBar extends StatelessWidget {
  const _WindowTopBar({
    required this.controller,
    required this.showOverview,
    required this.panelTab,
    required this.onOpenPalette,
    required this.onToggleOverview,
    required this.onTogglePanelTab,
    required this.onCycleTheme,
    required this.onCycleLanguage,
  });

  final WorkbenchController controller;
  final bool showOverview;
  final _PanelTab? panelTab;
  final VoidCallback onOpenPalette;
  final VoidCallback onToggleOverview;
  final ValueChanged<_PanelTab> onTogglePanelTab;
  final VoidCallback onCycleTheme;
  final VoidCallback onCycleLanguage;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final snapshot = controller.snapshot;
    final title = showOverview
        ? l10n(context, '工作台总览', 'Workbench overview')
        : controller.panes.length > 1
        ? l10n(
            context,
            '多窗格 · ${controller.panes.length}',
            'Split view · ${controller.panes.length}',
          )
        : (snapshot?.session.title ?? l10n(context, '新会话', 'New session'));
    final agentId = snapshot?.session.agentId ?? controller.selectedAgentId;
    final preferences = ThemePreferenceScope.maybeOf(context);
    final themeLabel = preferences?.label ?? l10n(context, '跟随系统', 'System');
    return SizedBox(
      height: AthenaSize.topBarHeight,
      child: Padding(
        padding: const EdgeInsets.only(
          left: AthenaSpacing.lg,
          right: AthenaSpacing.sm,
        ),
        child: Row(
          children: [
            Expanded(
              child: WindowDragArea(
                child: Row(
                  children: [
                    if (!showOverview &&
                        snapshot != null &&
                        controller.panes.length == 1) ...[
                      AthenaAgentMark(
                        agentId: agentId,
                        size: AthenaSize.iconMd,
                      ),
                      const SizedBox(width: AthenaSpacing.sm),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AthenaTextStyles.titleSmall.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            AthenaIconButton(
              icon: AthenaIcons.search,
              tooltip: l10n(context, '命令面板 ⌘K', 'Command palette ⌘K'),
              onPressed: onOpenPalette,
            ),
            AthenaIconButton(
              icon: AthenaIcons.gridView,
              tooltip: showOverview
                  ? l10n(context, '返回工作台', 'Back to workbench')
                  : l10n(context, '总览', 'Overview'),
              selected: showOverview,
              onPressed: onToggleOverview,
            ),
            AthenaIconButton(
              icon: AthenaIcons.sidebar,
              tooltip: panelTab == null
                  ? l10n(context, '打开右侧面板', 'Open side panel')
                  : l10n(context, '关闭右侧面板', 'Close side panel'),
              selected: panelTab != null,
              onPressed: () => onTogglePanelTab(
                panelTab == null ? _PanelTab.diff : panelTab!,
              ),
            ),
            const SizedBox(width: AthenaSpacing.xs),
            Container(
              width: AthenaSize.borderWidth,
              height: AthenaSpacing.lg,
              color: colors.borderSubtle,
            ),
            const SizedBox(width: AthenaSpacing.xs),
            if (preferences != null)
              AthenaIconButton(
                icon: switch (preferences.mode) {
                  ThemeMode.dark => AthenaIcons.moon,
                  ThemeMode.light => AthenaIcons.sun,
                  ThemeMode.system => AthenaIcons.sunMoon,
                },
                tooltip: l10n(
                  context,
                  '切换主题：$themeLabel',
                  'Theme: ${preferences.englishLabel}',
                ),
                onPressed: onCycleTheme,
              ),
            if (LocalePreferenceScope.maybeOf(context) != null)
              AthenaIconButton(
                icon: AthenaIcons.language,
                tooltip: l10n(context, '切换语言', 'Switch language'),
                onPressed: onCycleLanguage,
              ),
          ],
        ),
      ),
    );
  }
}

class _PaneGrid extends StatelessWidget {
  const _PaneGrid({
    required this.controller,
    required this.showDiffPanel,
    required this.onToggleDiffPanel,
  });

  final WorkbenchController controller;
  final bool showDiffPanel;
  final VoidCallback onToggleDiffPanel;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final panes = controller.panes;
    final columns = panes.length <= 1 ? 1 : (panes.length <= 4 ? 2 : 3);
    final rows = (panes.length / columns).ceil();
    final rowWidgets = <Widget>[];
    for (var row = 0; row < rows; row++) {
      final cells = <Widget>[];
      for (var column = 0; column < columns; column++) {
        final index = row * columns + column;
        if (column > 0) {
          cells.add(
            Container(
              width: AthenaSize.borderWidth,
              color: colors.borderSubtle,
            ),
          );
        }
        if (index < panes.length) {
          final pane = panes[index];
          cells.add(
            Expanded(
              child: _SessionPane(
                key: ValueKey(pane.key),
                controller: controller,
                pane: pane,
                isActive: pane.key == controller.activePaneKey,
                onActivate: () => controller.activatePane(pane.key),
                onClose: () => controller.closePane(pane.key),
                onSplit: () => unawaited(controller.addPane()),
                showDiffPanel: showDiffPanel,
                onToggleDiffPanel: onToggleDiffPanel,
                diffCount: _collectSessionDiffs(pane.snapshot).length,
                canClose: panes.length > 1,
                canSplit: panes.length < WorkbenchController.maxPanes,
              ),
            ),
          );
        } else {
          cells.add(const Expanded(child: SizedBox.shrink()));
        }
      }
      if (row > 0) {
        rowWidgets.add(
          Container(height: AthenaSize.borderWidth, color: colors.borderSubtle),
        );
      }
      rowWidgets.add(
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: cells,
          ),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: rowWidgets,
    );
  }
}

bool _isWaitingSummary(SessionSummary summary) {
  return summary.attention == SessionAttention.permission ||
      summary.status == SessionStatus.awaitingPermission ||
      summary.attention == SessionAttention.error ||
      summary.status == SessionStatus.failed ||
      summary.status == SessionStatus.authRequired;
}

String _formatClock(int millis) {
  if (millis <= 0) return '';
  final date = DateTime.fromMillisecondsSinceEpoch(millis);
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$hour:$minute';
}

class _OverviewBoard extends StatelessWidget {
  const _OverviewBoard({required this.controller, required this.onOpenSession});

  final WorkbenchController controller;
  final ValueChanged<String> onOpenSession;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final running = <SessionSummary>[];
    final waiting = <SessionSummary>[];
    final done = <SessionSummary>[];
    final sorted = [...controller.sessions]
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    for (final summary in sorted) {
      if (_isWaitingSummary(summary)) {
        waiting.add(summary);
      } else if (summary.status == SessionStatus.running ||
          summary.status == SessionStatus.starting ||
          summary.status == SessionStatus.awaitingPermission) {
        running.add(summary);
      } else {
        done.add(summary);
      }
    }
    return Padding(
      padding: const EdgeInsets.all(AthenaSpacing.xxl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '总览',
                  style: AthenaTextStyles.heading.copyWith(
                    color: colors.textPrimary,
                    fontSize: 20,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AthenaSpacing.sm2,
                  vertical: AthenaSpacing.xs,
                ),
                decoration: BoxDecoration(
                  color: colors.bgSubtle,
                  borderRadius: BorderRadius.circular(AthenaRadius.pill),
                ),
                child: Text(
                  '共 ${controller.sessions.length} 个会话',
                  style: AthenaTextStyles.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: AthenaSpacing.lg),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _OverviewColumn(
                    title: '等你处理',
                    accent: colors.attentionDot,
                    summaries: waiting,
                    onOpenSession: onOpenSession,
                  ),
                ),
                const SizedBox(width: AthenaSpacing.md),
                Expanded(
                  child: _OverviewColumn(
                    title: '正在运行',
                    accent: colors.controlOn,
                    summaries: running,
                    onOpenSession: onOpenSession,
                  ),
                ),
                const SizedBox(width: AthenaSpacing.md),
                Expanded(
                  child: _OverviewColumn(
                    title: '已完成',
                    accent: colors.statusLive,
                    summaries: done,
                    onOpenSession: onOpenSession,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OverviewColumn extends StatelessWidget {
  const _OverviewColumn({
    required this.title,
    required this.accent,
    required this.summaries,
    required this.onOpenSession,
  });

  final String title;
  final Color accent;
  final List<SessionSummary> summaries;
  final ValueChanged<String> onOpenSession;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      decoration: BoxDecoration(
        color: colors.bgSidebar,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AthenaSpacing.md,
              AthenaSpacing.sm2,
              AthenaSpacing.sm2,
              AthenaSpacing.sm2,
            ),
            child: Row(
              children: [
                AthenaStatusDot(color: accent, size: AthenaSize.statusDot),
                const SizedBox(width: AthenaSpacing.sm),
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AthenaTextStyles.captionStrong.copyWith(
                      color: colors.textPrimary,
                      fontWeight: AthenaFontWeight.semibold,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AthenaSpacing.xs2,
                    vertical: AthenaSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: colors.bgSelected,
                    borderRadius: BorderRadius.circular(AthenaRadius.pill),
                  ),
                  child: Text(
                    '${summaries.length}',
                    style: AthenaTextStyles.numericSmall.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: summaries.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(AthenaSpacing.md),
                    child: Text(
                      '暂无会话',
                      style: AthenaTextStyles.caption.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(
                      AthenaSpacing.sm,
                      AthenaSpacing.none,
                      AthenaSpacing.sm,
                      AthenaSpacing.sm,
                    ),
                    itemCount: summaries.length,
                    itemBuilder: (context, index) {
                      final summary = summaries[index];
                      return Padding(
                        key: ValueKey('overview-${summary.id}'),
                        padding: const EdgeInsets.only(
                          bottom: AthenaSpacing.sm,
                        ),
                        child: _OverviewCard(
                          summary: summary,
                          onTap: () => onOpenSession(summary.id),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.summary, required this.onTap});

  final SessionSummary summary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.xl);
    return AthenaPressable(
      onTap: onTap,
      borderRadius: radius,
      semanticLabel: summary.title ?? '新会话',
      builder: (context, state) {
        return AnimatedContainer(
          duration: AthenaMotion.fast,
          curve: AthenaMotion.standard,
          padding: const EdgeInsets.all(AthenaSpacing.sm2),
          decoration: BoxDecoration(
            color: colors.bgSurface,
            borderRadius: radius,
            border: Border.all(
              color: state.active ? colors.borderStrong : colors.borderSubtle,
              width: AthenaSize.borderWidth,
            ),
            boxShadow: state.active ? AthenaShadows.card(context) : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  AthenaAgentMark(
                    agentId: summary.agentId,
                    size: AthenaSize.iconSm,
                  ),
                  const SizedBox(width: AthenaSpacing.xs2),
                  Expanded(
                    child: Text(
                      summary.title ?? '新会话',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AthenaTextStyles.ui.copyWith(
                        color: colors.textPrimary,
                        fontWeight: AthenaFontWeight.medium,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AthenaSpacing.xs2),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      summary.agentId,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AthenaTextStyles.codeSmall.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                  ),
                  Text(
                    _formatClock(summary.updatedAt),
                    style: AthenaTextStyles.numericMicro.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AthenaSpacing.xxs),
              Text(
                summary.worktree?.branch ?? summary.projectPath,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AthenaTextStyles.caption.copyWith(
                  color: colors.textTertiary,
                ),
              ),
              if (summary.permissionCount > 0) ...[
                const SizedBox(height: AthenaSpacing.xs2),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AthenaSpacing.xs2,
                    vertical: AthenaSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: colors.attentionSoft,
                    borderRadius: BorderRadius.circular(AthenaRadius.pill),
                  ),
                  child: Text(
                    '等待授权 · ${summary.permissionCount}',
                    style: AthenaTextStyles.captionStrong.copyWith(
                      color: colors.attention,
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Sidebar extends StatefulWidget {
  const _Sidebar({
    required this.controller,
    this.width = AthenaSize.sidebarWidth,
    required this.panelTab,
    required this.showOverview,
    required this.onOpenPalette,
    required this.onOpenOverview,
    required this.onTogglePanel,
    required this.onSelectPanelTab,
    required this.onOpenUpdate,
    required this.onOpenReport,
  });

  final WorkbenchController controller;
  final double width;
  final _PanelTab? panelTab;
  final bool showOverview;
  final VoidCallback onOpenPalette;
  final VoidCallback onOpenOverview;
  final VoidCallback onTogglePanel;
  final ValueChanged<_PanelTab?> onSelectPanelTab;
  final VoidCallback onOpenUpdate;
  final VoidCallback onOpenReport;

  @override
  State<_Sidebar> createState() => _SidebarState();
}

class _SidebarState extends State<_Sidebar> {
  final Set<String> _collapsed = <String>{};

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final controller = widget.controller;
    final availableAgents = [
      for (final agent in controller.agents)
        if (agent.available) agent,
    ];
    final groups = _groupSessionsByProject(controller.sessions);
    final panelTabs = <_PanelTab>[
      _PanelTab.artifacts,
      _PanelTab.routines,
      _PanelTab.workflows,
      _PanelTab.extensions,
      _PanelTab.usage,
      _PanelTab.tools,
      _PanelTab.remote,
    ];
    return Container(
      width: widget.width,
      color: colors.bgSidebar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: AthenaSize.topBarHeight,
            child: WindowDragArea(
              child: Padding(
                padding: EdgeInsets.only(
                  left: defaultTargetPlatform == TargetPlatform.macOS
                      ? AthenaSize.trafficLightsWidth
                      : AthenaSpacing.lg,
                  right: AthenaSpacing.md,
                ),
                child: Row(
                  children: [
                    const AthenaBrandMark(size: 20),
                    const SizedBox(width: AthenaSpacing.sm),
                    Text(
                      'Athena',
                      style: AthenaTextStyles.titleSmall.copyWith(
                        color: colors.textPrimary,
                        fontSize: 15,
                        fontWeight: AthenaFontWeight.semibold,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AthenaSpacing.sm,
                    ),
                    child: Column(
                      children: [
                        _SidebarNavItem(
                          icon: AthenaIcons.edit,
                          label: l10n(context, '新建会话', 'New session'),
                          shortcut:
                              defaultTargetPlatform == TargetPlatform.macOS
                              ? '⌘N'
                              : 'Ctrl+N',
                          onTap: () => unawaited(controller.createSession()),
                        ),
                        _SidebarNavItem(
                          icon: AthenaIcons.dashboard,
                          label: l10n(context, '总览', 'Overview'),
                          selected: widget.showOverview,
                          onTap: widget.onOpenOverview,
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AthenaSpacing.xs2,
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < panelTabs.length; i += 2)
                          Row(
                            children: [
                              Expanded(
                                child: _SidebarNavItem(
                                  icon: panelTabs[i].icon,
                                  label: _sidebarPanelLabel(
                                    context,
                                    panelTabs[i],
                                  ),
                                  dense: true,
                                  selected:
                                      widget.panelTab == panelTabs[i] &&
                                      !widget.showOverview,
                                  onTap: () => widget.onSelectPanelTab(
                                    widget.panelTab == panelTabs[i]
                                        ? null
                                        : panelTabs[i],
                                  ),
                                ),
                              ),
                              if (i + 1 < panelTabs.length)
                                Expanded(
                                  child: _SidebarNavItem(
                                    icon: panelTabs[i + 1].icon,
                                    label: _sidebarPanelLabel(
                                      context,
                                      panelTabs[i + 1],
                                    ),
                                    dense: true,
                                    selected:
                                        widget.panelTab == panelTabs[i + 1] &&
                                        !widget.showOverview,
                                    onTap: () => widget.onSelectPanelTab(
                                      widget.panelTab == panelTabs[i + 1]
                                          ? null
                                          : panelTabs[i + 1],
                                    ),
                                  ),
                                )
                              else
                                const Expanded(child: SizedBox.shrink()),
                            ],
                          ),
                      ],
                    ),
                  ),
                  Container(
                    height: AthenaSize.borderWidth,
                    margin: const EdgeInsets.symmetric(
                      horizontal: AthenaSpacing.md,
                      vertical: AthenaSpacing.xs,
                    ),
                    color: colors.borderSubtle,
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AthenaSpacing.sm,
                    ),
                    child: Column(
                      children: [
                        _SidebarNavItem(
                          icon: AthenaIcons.sidebar,
                          label: l10n(context, '工作台面板', 'Workbench panel'),
                          selected:
                              widget.panelTab != null && !widget.showOverview,
                          onTap: widget.onTogglePanel,
                        ),
                        _SidebarNavItem(
                          icon: AthenaIcons.command,
                          label: l10n(context, '命令面板 ⌘K', 'Command palette ⌘K'),
                          onTap: widget.onOpenPalette,
                        ),
                      ],
                    ),
                  ),
                  if (availableAgents.isNotEmpty) ...[
                    const SizedBox(height: AthenaSpacing.md),
                    _SidebarSectionLabel(
                      label: l10n(context, '新会话 Agent', 'New session agent'),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AthenaSpacing.md,
                      ),
                      child: Wrap(
                        spacing: AthenaSpacing.xs2,
                        runSpacing: AthenaSpacing.xs2,
                        children: [
                          for (final agent in availableAgents)
                            _AgentChip(
                              agentId: agent.id,
                              label: agent.name,
                              selected: agent.id == controller.selectedAgentId,
                              onTap: () => controller.selectAgent(agent.id),
                            ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: AthenaSpacing.md),
                  _SidebarSectionLabel(
                    label: l10n(context, '工作目录', 'Workspace'),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AthenaSpacing.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AthenaSpacing.sm2,
                            vertical: AthenaSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: colors.bgSurface,
                            borderRadius: BorderRadius.circular(
                              AthenaRadius.row,
                            ),
                            border: Border.all(
                              color: colors.borderSubtle,
                              width: AthenaSize.borderWidth,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                controller.selectedProjectPath == null
                                    ? AthenaIcons.hourglass
                                    : AthenaIcons.folder,
                                size: AthenaSize.iconSm,
                                color: controller.selectedProjectPath == null
                                    ? colors.textTertiary
                                    : colors.projectBlue,
                              ),
                              const SizedBox(width: AthenaSpacing.xs2),
                              Expanded(
                                child: Text(
                                  controller.selectedProjectPath ??
                                      l10n(
                                        context,
                                        '临时目录（未选择项目）',
                                        'Scratch directory (no project)',
                                      ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AthenaTextStyles.caption.copyWith(
                                    color:
                                        controller.selectedProjectPath == null
                                        ? colors.textTertiary
                                        : colors.textPrimary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: AthenaSpacing.xs),
                        Row(
                          children: [
                            Expanded(
                              child: AthenaButton(
                                label: l10n(context, '选择文件夹', 'Choose folder'),
                                icon: AthenaIcons.createFolder,
                                variant: AthenaButtonVariant.secondary,
                                size: AthenaButtonSize.sm,
                                expanded: true,
                                onPressed: () =>
                                    unawaited(controller.chooseProject()),
                              ),
                            ),
                            if (controller.selectedProjectPath != null) ...[
                              const SizedBox(width: AthenaSpacing.xs),
                              AthenaIconButton(
                                icon: AthenaIcons.close,
                                tooltip: l10n(
                                  context,
                                  '清除工作目录',
                                  'Clear workspace',
                                ),
                                size: AthenaSize.controlSm,
                                iconSize: AthenaSize.iconSm,
                                onPressed: controller.clearProject,
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AthenaSpacing.md),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AthenaSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            l10n(context, '会话', 'Sessions'),
                            style: AthenaTextStyles.captionStrong.copyWith(
                              color: colors.textTertiary,
                            ),
                          ),
                        ),
                        Text(
                          '${controller.sessions.length}',
                          style: AthenaTextStyles.numericSmall.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AthenaSpacing.xs),
                  if (controller.sessions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AthenaSpacing.lg,
                        vertical: AthenaSpacing.sm,
                      ),
                      child: Text(
                        l10n(context, '还没有会话', 'No sessions yet'),
                        style: AthenaTextStyles.caption.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AthenaSpacing.sm,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final group in groups) ...[
                            _ProjectGroupHeader(
                              label: group.label,
                              scratch: group.scratch,
                              count: group.sessions.length,
                              collapsed: _collapsed.contains(group.key),
                              onTap: () => setState(() {
                                if (!_collapsed.add(group.key)) {
                                  _collapsed.remove(group.key);
                                }
                              }),
                            ),
                            if (!_collapsed.contains(group.key))
                              for (final summary in group.sessions)
                                _SessionRow(
                                  summary: summary,
                                  selected:
                                      summary.id ==
                                      controller.selectedSessionId,
                                  onTap: () => unawaited(
                                    controller.selectSession(summary.id),
                                  ),
                                ),
                            const SizedBox(height: AthenaSpacing.xs),
                          ],
                        ],
                      ),
                    ),
                  const SizedBox(height: AthenaSpacing.lg),
                ],
              ),
            ),
          ),
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: colors.borderSubtle,
                  width: AthenaSize.borderWidth,
                ),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(
              AthenaSpacing.md,
              AthenaSpacing.xs,
              AthenaSpacing.xs,
              AthenaSpacing.xs,
            ),
            child: Row(
              children: [
                AthenaStatusDot(
                  color: colors.success,
                  size: AthenaSize.statusDot,
                ),
                const SizedBox(width: AthenaSpacing.xs2),
                Expanded(
                  child: Text(
                    l10n(context, '已连接 daemon', 'Connected to daemon'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AthenaTextStyles.caption.copyWith(
                      color: colors.success,
                    ),
                  ),
                ),
                AthenaIconButton(
                  icon: AthenaIcons.systemUpdate,
                  tooltip: l10n(context, '检查更新', 'Check for updates'),
                  size: AthenaSize.controlSm,
                  iconSize: AthenaSize.iconSm,
                  onPressed: widget.onOpenUpdate,
                ),
                AthenaIconButton(
                  icon: AthenaIcons.bug,
                  tooltip: l10n(context, '报告问题…', 'Report a problem…'),
                  size: AthenaSize.controlSm,
                  iconSize: AthenaSize.iconSm,
                  onPressed: widget.onOpenReport,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _sidebarPanelLabel(BuildContext context, _PanelTab tab) => switch (tab) {
  _PanelTab.artifacts => l10n(context, '产物', 'Artifacts'),
  _PanelTab.routines => l10n(context, '定时任务', 'Routines'),
  _PanelTab.workflows => l10n(context, '工作流', 'Workflows'),
  _PanelTab.extensions => l10n(context, '市场', 'Marketplace'),
  _PanelTab.usage => l10n(context, '用量与费用', 'Usage & cost'),
  _PanelTab.tools => l10n(context, '内置工具', 'Built-in tools'),
  _PanelTab.remote => l10n(context, '远程访问', 'Remote access'),
  _PanelTab.diff ||
  _PanelTab.files ||
  _PanelTab.git ||
  _PanelTab.search ||
  _PanelTab.terminal ||
  _PanelTab.ask => tab.labelFor(context),
};

class _SidebarSectionLabel extends StatelessWidget {
  const _SidebarSectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AthenaSpacing.lg,
        AthenaSpacing.none,
        AthenaSpacing.lg,
        AthenaSpacing.xs,
      ),
      child: Text(
        label,
        style: AthenaTextStyles.captionStrong.copyWith(
          color: colors.textTertiary,
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.shortcut,
    this.dense = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final String? shortcut;

  /// 紧凑两列布局里使用的更小尺寸。
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.row);
    return Padding(
      padding: const EdgeInsets.only(bottom: AthenaSpacing.xxs),
      child: AthenaPressable(
        onTap: onTap,
        borderRadius: radius,
        semanticLabel: label,
        builder: (context, state) {
          final background = state.pressed
              ? colors.bgSelected
              : state.active
              ? colors.bgHover
              : selected
              ? colors.bgSelected
              : AthenaColors.transparent;
          return AnimatedContainer(
            duration: AthenaMotion.fast,
            curve: AthenaMotion.standard,
            height: dense
                ? AthenaSpacing.xxl2
                : AthenaSize.sidebarRowHeight + 2,
            padding: EdgeInsets.symmetric(
              horizontal: dense ? AthenaSpacing.xs : AthenaSpacing.sm,
            ),
            decoration: BoxDecoration(color: background, borderRadius: radius),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: dense ? AthenaSize.iconSm : AthenaSize.iconMd,
                  color: selected ? colors.textPrimary : colors.iconDefault,
                ),
                SizedBox(width: dense ? AthenaSpacing.xs : AthenaSpacing.sm),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        (dense
                                ? AthenaTextStyles.captionStrong
                                : AthenaTextStyles.ui)
                            .copyWith(
                              color: selected
                                  ? colors.textPrimary
                                  : colors.textSecondary,
                              fontWeight: selected
                                  ? AthenaFontWeight.medium
                                  : AthenaFontWeight.normal,
                            ),
                  ),
                ),
                if (shortcut != null) AthenaKbd(label: shortcut!),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProjectGroup {
  const _ProjectGroup({
    required this.key,
    required this.label,
    required this.scratch,
    required this.sessions,
  });

  final String key;
  final String label;
  final bool scratch;
  final List<SessionSummary> sessions;
}

List<_ProjectGroup> _groupSessionsByProject(List<SessionSummary> sessions) {
  final map = <String, List<SessionSummary>>{};
  for (final summary in sessions) {
    final key = summary.scratch || summary.projectPath.isEmpty
        ? ''
        : summary.projectPath;
    map.putIfAbsent(key, () => []).add(summary);
  }
  int latest(List<SessionSummary> list) {
    var value = 0;
    for (final s in list) {
      if (s.updatedAt > value) value = s.updatedAt;
    }
    return value;
  }

  final groups = <_ProjectGroup>[];
  for (final entry in map.entries) {
    final list = [...entry.value]
      ..sort((a, b) {
        final pinnedA = a.pinnedAt != null ? 1 : 0;
        final pinnedB = b.pinnedAt != null ? 1 : 0;
        if (pinnedA != pinnedB) return pinnedB.compareTo(pinnedA);
        return b.updatedAt.compareTo(a.updatedAt);
      });
    final path = entry.key;
    final segments = path
        .split(RegExp(r'[/\\]'))
        .where((s) => s.isNotEmpty)
        .toList();
    final label = path.isEmpty ? '' : (segments.isEmpty ? path : segments.last);
    groups.add(
      _ProjectGroup(
        key: path.isEmpty ? '__scratch__' : path,
        label: label,
        scratch: path.isEmpty,
        sessions: list,
      ),
    );
  }
  groups.sort((a, b) {
    if (a.scratch != b.scratch) return a.scratch ? 1 : -1;
    return latest(b.sessions).compareTo(latest(a.sessions));
  });
  return groups;
}

class _ProjectGroupHeader extends StatelessWidget {
  const _ProjectGroupHeader({
    required this.label,
    required this.scratch,
    required this.count,
    required this.collapsed,
    required this.onTap,
  });

  final String label;
  final bool scratch;
  final int count;
  final bool collapsed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final display = scratch ? l10n(context, '临时目录', 'Scratch') : label;
    return AthenaPressable(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AthenaRadius.lg),
      semanticLabel: display,
      builder: (context, state) {
        return Container(
          height: AthenaSize.controlMd,
          padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.xs2),
          decoration: BoxDecoration(
            color: state.active ? colors.bgHover : AthenaColors.transparent,
            borderRadius: BorderRadius.circular(AthenaRadius.lg),
          ),
          child: Row(
            children: [
              AnimatedRotation(
                turns: collapsed ? -0.25 : 0,
                duration: AthenaMotion.fast,
                curve: AthenaMotion.standard,
                child: Icon(
                  AthenaIcons.keyboardArrowDown,
                  size: AthenaSize.iconSm,
                  color: colors.textTertiary,
                ),
              ),
              const SizedBox(width: AthenaSpacing.xxs),
              if (!scratch) ...[
                _ProjectMark(color: _projectColorFor(colors, label)),
                const SizedBox(width: AthenaSpacing.xs2),
              ] else
                Icon(
                  AthenaIcons.hourglass,
                  size: AthenaSize.iconSm,
                  color: colors.textTertiary,
                ),
              if (scratch) const SizedBox(width: AthenaSpacing.xs2),
              Expanded(
                child: Text(
                  display,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AthenaTextStyles.captionStrong.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              Text(
                '$count',
                style: AthenaTextStyles.numericSmall.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

Color _projectColorFor(AthenaColors colors, String name) {
  final palette = [
    colors.projectBlue,
    colors.projectPurple,
    colors.projectGreen,
    colors.projectOrange,
    colors.projectPink,
    colors.projectRed,
    colors.projectYellow,
    colors.projectSlate,
  ];
  var hash = 0;
  for (final unit in name.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return palette[hash % palette.length];
}

class _ProjectMark extends StatelessWidget {
  const _ProjectMark({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(AthenaRadius.sm + 1),
      ),
      child: Icon(AthenaIcons.folder, size: 12, color: colors.onFill),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({
    required this.summary,
    required this.selected,
    required this.onTap,
  });

  final SessionSummary summary;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.row);
    final statusColor = _sessionStatusColor(context, summary.status);
    final waiting = _isWaitingSummary(summary);
    final running =
        summary.status == SessionStatus.running ||
        summary.status == SessionStatus.starting;
    final subtitle = summary.worktree?.branch ?? summary.branch;
    final tooltipParts = <String>[
      sessionStatusLabel(summary.status),
      if (subtitle != null && subtitle.isNotEmpty) subtitle,
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: AthenaSpacing.xxs),
      child: Tooltip(
        message: tooltipParts.join(' · '),
        child: AthenaPressable(
          onTap: onTap,
          borderRadius: radius,
          semanticLabel: summary.title ?? '新会话',
          builder: (context, state) {
            final background = selected
                ? colors.bgRaised
                : state.active
                ? colors.bgHover
                : AthenaColors.transparent;
            return AnimatedContainer(
              duration: AthenaMotion.fast,
              curve: AthenaMotion.standard,
              height: AthenaSize.sidebarRowHeight,
              padding: const EdgeInsets.only(
                left: AthenaSpacing.sm,
                right: AthenaSpacing.xs2,
              ),
              decoration: BoxDecoration(
                color: background,
                borderRadius: radius,
                border: selected
                    ? Border.all(
                        color: colors.borderSubtle,
                        width: AthenaSize.hairline,
                      )
                    : null,
                boxShadow: selected ? AthenaShadows.raised(context) : null,
              ),
              child: Row(
                children: [
                  AthenaAgentMark(
                    agentId: summary.agentId,
                    size: AthenaSize.iconSm,
                  ),
                  const SizedBox(width: AthenaSpacing.xs2),
                  Expanded(
                    child: Text(
                      summary.title ?? l10n(context, '新会话', 'New session'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AthenaTextStyles.ui.copyWith(
                        color: selected
                            ? colors.textPrimary
                            : colors.textSecondary,
                        fontWeight: selected
                            ? AthenaFontWeight.medium
                            : AthenaFontWeight.normal,
                      ),
                    ),
                  ),
                  const SizedBox(width: AthenaSpacing.xs),
                  if (waiting)
                    AthenaStatusDot(
                      color:
                          summary.status == SessionStatus.failed ||
                              summary.attention == SessionAttention.error
                          ? colors.danger
                          : colors.attentionDot,
                      size: AthenaSize.statusDot,
                      glow: true,
                    )
                  else if (running)
                    _TurnDots(color: colors.attentionDot)
                  else
                    Text(
                      _compactAgo(context, summary.updatedAt),
                      style: AthenaTextStyles.numericMicro.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                  if (!waiting && !running) ...[
                    const SizedBox(width: AthenaSpacing.xs2),
                    AthenaStatusDot(
                      color: statusColor.withValues(alpha: 0.9),
                      size: AthenaSize.statusDot,
                    ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

String _compactAgo(BuildContext context, int millis) {
  if (millis <= 0) return '';
  final diff = DateTime.now().millisecondsSinceEpoch - millis;
  if (diff < 0 || diff < 60 * 1000) {
    return l10n(context, '刚刚', 'now');
  }
  if (diff < 60 * 60 * 1000) return '${diff ~/ (60 * 1000)}m';
  if (diff < 24 * 60 * 60 * 1000) return '${diff ~/ (60 * 60 * 1000)}h';
  if (diff < 7 * 24 * 60 * 60 * 1000) {
    return '${diff ~/ (24 * 60 * 60 * 1000)}d';
  }
  final date = DateTime.fromMillisecondsSinceEpoch(millis);
  return '${date.month}/${date.day}';
}

/// 会话运行中的九点工作指示（对齐 Kettu 的 TurnDots 静态形态）。
class _TurnDots extends StatelessWidget {
  const _TurnDots({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    const opacities = [1.0, 0.72, 0.46, 0.72, 0.46, 0.26, 0.46, 0.26, 0.16];
    return SizedBox(
      width: AthenaSpacing.md,
      height: AthenaSpacing.md,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          for (var row = 0; row < 3; row++)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var col = 0; col < 3; col++)
                  Container(
                    width: 3,
                    height: 3,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: opacities[row * 3 + col]),
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _SessionPane extends StatefulWidget {
  const _SessionPane({
    super.key,
    required this.controller,
    required this.pane,
    required this.isActive,
    required this.onActivate,
    required this.onClose,
    required this.onSplit,
    required this.showDiffPanel,
    required this.onToggleDiffPanel,
    required this.diffCount,
    required this.canClose,
    required this.canSplit,
  });

  final WorkbenchController controller;
  final WorkbenchPane pane;
  final bool isActive;
  final VoidCallback onActivate;
  final VoidCallback onClose;
  final VoidCallback onSplit;
  final bool showDiffPanel;
  final VoidCallback onToggleDiffPanel;
  final int diffCount;
  final bool canClose;
  final bool canSplit;

  @override
  State<_SessionPane> createState() => _SessionPaneState();
}

class _SessionPaneState extends State<_SessionPane> {
  final TextEditingController _composer = TextEditingController();
  final FocusNode _composerFocus = FocusNode();
  final ScrollController _scroll = ScrollController();
  String _lastSignature = '';

  /// 距底部超过该距离时不再自动跟随新消息。
  static const double _autoScrollThreshold = 80;

  @override
  void dispose() {
    _composer.dispose();
    _composerFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  String _entrySignature(ThreadEntry entry) => switch (entry) {
    UserEntry entry => '${entry.id}:u:${entry.content.length}',
    AgentEntry entry =>
      '${entry.id}:a:${entry.markdown.length}:${entry.streaming}',
    ThoughtEntry entry =>
      '${entry.id}:t:${entry.markdown.length}:${entry.streaming}',
    ToolEntry entry =>
      '${entry.id}:x:${entry.status.wireName}:${entry.content.length}',
    _ => entry.id,
  };

  void _maybeAutoScroll() {
    final snapshot = widget.pane.snapshot;
    final signature = snapshot == null
        ? ''
        : snapshot.entries.map(_entrySignature).join('|');
    if (signature == _lastSignature) return;
    _lastSignature = signature;
    final stickToBottom =
        !_scroll.hasClients ||
        _scroll.position.extentAfter <= _autoScrollThreshold;
    if (!stickToBottom) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  void _send() {
    final text = _composer.text;
    if (text.trim().isEmpty) return;
    _composer.clear();
    unawaited(widget.controller.sendPrompt(text, paneKey: widget.pane.key));
  }

  void _fillComposer(String text) {
    _composer.text = text;
    _composer.selection = TextSelection.collapsed(offset: text.length);
    _composerFocus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final controller = widget.controller;
    final pane = widget.pane;
    final snapshot = pane.snapshot;
    _maybeAutoScroll();
    final title =
        snapshot?.session.title ??
        l10n(context, '未选择会话', 'No session selected');
    SessionSummary? currentSummary;
    if (snapshot != null) {
      for (final summary in controller.sessions) {
        if (summary.id == snapshot.session.id) {
          currentSummary = summary;
          break;
        }
      }
    }
    final running = snapshot?.session.status == SessionStatus.running;
    final branch = currentSummary?.worktree?.branch ?? currentSummary?.branch;
    int? contextTokens;
    if (snapshot != null) {
      for (final entry in snapshot.entries.reversed) {
        if (entry is TurnEndEntry) {
          contextTokens = entry.used;
          break;
        }
      }
    }
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => widget.onActivate(),
      child: ColoredBox(
        color: colors.bgApp,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (snapshot != null || controller.panes.length > 1)
              _PaneHeader(
                title: title,
                projectPath: snapshot?.session.projectPath,
                branch: branch,
                agentId:
                    snapshot?.session.agentId ?? controller.selectedAgentId,
                status: snapshot?.session.status,
                isActive: widget.isActive,
                diffCount: widget.diffCount,
                showDiffPanel: widget.showDiffPanel,
                showTitle: controller.panes.length > 1,
                onToggleDiffPanel: () {
                  widget.onActivate();
                  widget.onToggleDiffPanel();
                },
                onFork: () => unawaited(
                  widget.controller.forkSession(paneKey: widget.pane.key),
                ),
                onSplit: widget.canSplit ? widget.onSplit : null,
                onClose: widget.canClose ? widget.onClose : null,
                hasSnapshot: snapshot != null,
              ),
            if (widget.isActive && controller.actionError != null)
              _ErrorBanner(text: controller.actionError!),
            if (snapshot != null && snapshot.session.error != null)
              _ErrorBanner(
                text: 'Agent 启动失败：${snapshot.session.error!.message}',
              ),
            Expanded(
              child: snapshot == null
                  ? _EmptyConversation(onPickSuggestion: _fillComposer)
                  : snapshot.entries.isEmpty
                  ? _WelcomeView(
                      agentId: snapshot.session.agentId,
                      onPickSuggestion: _fillComposer,
                    )
                  : _ThreadView(
                      controller: controller,
                      pane: pane,
                      scrollController: _scroll,
                      entries: snapshot.entries,
                    ),
            ),
            _Composer(
              composer: _composer,
              focusNode: _composerFocus,
              running: running,
              onSend: _send,
              onStop: () => unawaited(controller.cancelTurn(paneKey: pane.key)),
              agentId: snapshot?.session.agentId ?? controller.selectedAgentId,
              projectPath:
                  snapshot?.session.projectPath ??
                  controller.selectedProjectPath,
              branch: branch,
              contextTokens: contextTokens,
            ),
          ],
        ),
      ),
    );
  }
}

class _PaneHeader extends StatelessWidget {
  const _PaneHeader({
    required this.title,
    required this.projectPath,
    required this.branch,
    required this.agentId,
    required this.status,
    required this.isActive,
    required this.diffCount,
    required this.showDiffPanel,
    required this.showTitle,
    required this.onToggleDiffPanel,
    required this.onFork,
    required this.onSplit,
    required this.onClose,
    required this.hasSnapshot,
  });

  final String title;
  final String? projectPath;
  final String? branch;
  final String agentId;
  final SessionStatus? status;
  final bool isActive;
  final int diffCount;
  final bool showDiffPanel;
  final bool showTitle;
  final VoidCallback onToggleDiffPanel;
  final VoidCallback onFork;
  final VoidCallback? onSplit;
  final VoidCallback? onClose;
  final bool hasSnapshot;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final subtitle = projectPath == null
        ? ''
        : (branch == null || branch!.isEmpty
              ? projectPath!
              : '$projectPath · $branch');
    return Container(
      height: 50,
      decoration: BoxDecoration(
        color: showTitle && isActive
            ? colors.bgSubtle.withValues(alpha: 0.45)
            : AthenaColors.transparent,
        border: Border(
          bottom: BorderSide(
            color: colors.borderSubtle,
            width: AthenaSize.borderWidth,
          ),
        ),
      ),
      padding: const EdgeInsets.only(
        left: AthenaSpacing.lg,
        right: AthenaSpacing.sm,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 380;
          final compact = constraints.maxWidth < 560;
          return Row(
            children: [
              if (showTitle && hasSnapshot) ...[
                AthenaAgentMark(agentId: agentId, size: AthenaSize.iconMd),
                const SizedBox(width: AthenaSpacing.sm),
              ],
              Expanded(
                child: showTitle
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AthenaTextStyles.titleSmall.copyWith(
                              color: isActive
                                  ? colors.textPrimary
                                  : colors.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                          if (hasSnapshot && subtitle.isNotEmpty) ...[
                            const SizedBox(height: AthenaSpacing.xxs),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AthenaTextStyles.caption.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                          ],
                        ],
                      )
                    : Row(
                        children: [
                          Icon(
                            AthenaIcons.folder,
                            size: AthenaSize.iconSm,
                            color: colors.textTertiary,
                          ),
                          const SizedBox(width: AthenaSpacing.xs2),
                          Flexible(
                            child: Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AthenaTextStyles.caption.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              if (hasSnapshot && !narrow) ...[
                AthenaButton(
                  label: showDiffPanel && isActive
                      ? l10n(context, '隐藏 Diff', 'Hide Diff')
                      : 'Diff (${diffCount.toString()})',
                  icon: AthenaIcons.diff,
                  variant: AthenaButtonVariant.ghost,
                  size: AthenaButtonSize.sm,
                  onPressed: onToggleDiffPanel,
                ),
              ],
              if (hasSnapshot && !compact) ...[
                const SizedBox(width: AthenaSpacing.xxs),
                AthenaButton(
                  label: l10n(context, '分叉', 'Fork'),
                  icon: AthenaIcons.callSplit,
                  variant: AthenaButtonVariant.ghost,
                  size: AthenaButtonSize.sm,
                  onPressed: onFork,
                ),
                const SizedBox(width: AthenaSpacing.xs),
                if (status != null) _StatusPill(status: status!),
                const SizedBox(width: AthenaSpacing.xs),
                Text(
                  agentId,
                  style: AthenaTextStyles.codeSmall.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ],
              if (onSplit != null) ...[
                const SizedBox(width: AthenaSpacing.xs),
                AthenaButton(
                  label: l10n(context, '+ 分屏', '+ Split'),
                  icon: AthenaIcons.add,
                  variant: AthenaButtonVariant.ghost,
                  size: AthenaButtonSize.sm,
                  onPressed: onSplit,
                ),
              ],
              if (onClose != null) ...[
                const SizedBox(width: AthenaSpacing.xxs),
                AthenaButton(
                  label: l10n(context, '关闭', 'Close'),
                  icon: AthenaIcons.close,
                  variant: AthenaButtonVariant.ghost,
                  size: AthenaButtonSize.sm,
                  onPressed: onClose,
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final SessionStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (Color fg, Color bg) = switch (status) {
      SessionStatus.running ||
      SessionStatus.starting => (colors.attention, colors.attentionSoft),
      SessionStatus.awaitingPermission => (
        colors.attention,
        colors.attentionSoft,
      ),
      SessionStatus.failed ||
      SessionStatus.authRequired => (colors.danger, colors.dangerSoft),
      SessionStatus.ready => (colors.textSecondary, colors.bgSubtle),
      SessionStatus.closed => (colors.textTertiary, colors.bgSubtle),
    };
    return Container(
      height: AthenaSize.controlSm,
      padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.sm),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AthenaRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          AthenaStatusDot(color: fg, size: AthenaSize.statusDot),
          const SizedBox(width: AthenaSpacing.xs2),
          Text(
            sessionStatusLabel(status),
            style: AthenaTextStyles.captionStrong.copyWith(color: fg),
          ),
        ],
      ),
    );
  }
}

/// 会话消息列表：正文居中成列（最大宽度对齐 Kettu 的会话列）。
class _ThreadView extends StatefulWidget {
  const _ThreadView({
    required this.controller,
    required this.pane,
    required this.scrollController,
    required this.entries,
  });

  final WorkbenchController controller;
  final WorkbenchPane pane;
  final ScrollController scrollController;
  final List<ThreadEntry> entries;

  @override
  State<_ThreadView> createState() => _ThreadViewState();
}

class _ThreadViewState extends State<_ThreadView> {
  static const double _jumpThreshold = 160;
  bool _showJump = false;

  @override
  void initState() {
    super.initState();
    widget.scrollController.addListener(_onScroll);
  }

  @override
  void didUpdateWidget(covariant _ThreadView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scrollController != widget.scrollController) {
      oldWidget.scrollController.removeListener(_onScroll);
      widget.scrollController.addListener(_onScroll);
    }
  }

  @override
  void dispose() {
    widget.scrollController.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    final controller = widget.scrollController;
    if (!controller.hasClients) return;
    final show = controller.position.extentAfter > _jumpThreshold;
    if (show != _showJump) setState(() => _showJump = show);
  }

  void _jumpToBottom() {
    final controller = widget.scrollController;
    if (!controller.hasClients) return;
    controller.animateTo(
      controller.position.maxScrollExtent,
      duration: AthenaMotion.slow,
      curve: AthenaMotion.standard,
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final side = constraints.maxWidth > AthenaSize.threadColumnWidth
                ? (constraints.maxWidth - AthenaSize.threadColumnWidth) / 2 +
                      AthenaSpacing.xxl
                : AthenaSpacing.xxl;
            return ScrollConfiguration(
              behavior: const ScrollBehavior().copyWith(scrollbars: false),
              child: ListView.builder(
                controller: widget.scrollController,
                padding: EdgeInsets.fromLTRB(
                  side,
                  AthenaSpacing.xl,
                  side,
                  AthenaSpacing.lg,
                ),
                itemCount: widget.entries.length,
                itemBuilder: (context, index) {
                  final entry = widget.entries[index];
                  return Padding(
                    key: ValueKey(entry.id),
                    padding: const EdgeInsets.only(bottom: AthenaSpacing.lg),
                    child: _EntryView(
                      entry: entry,
                      onOpenSession: (sessionId) =>
                          unawaited(widget.controller.selectSession(sessionId)),
                      onRespondPermission: (requestId, optionId) => unawaited(
                        widget.controller.respondPermission(
                          requestId,
                          optionId,
                          paneKey: widget.pane.key,
                        ),
                      ),
                      onRespondQuestions: (requestId, answers) => unawaited(
                        widget.controller.respondWithAnswers(
                          requestId,
                          answers,
                          paneKey: widget.pane.key,
                        ),
                      ),
                    ),
                  );
                },
              ),
            );
          },
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: AthenaSpacing.md,
          child: Center(
            child: AnimatedOpacity(
              opacity: _showJump ? 1 : 0,
              duration: AthenaMotion.fast,
              curve: AthenaMotion.standard,
              child: IgnorePointer(
                ignoring: !_showJump,
                child: AthenaPressable(
                  onTap: _jumpToBottom,
                  borderRadius: BorderRadius.circular(AthenaRadius.pill),
                  semanticLabel: l10n(context, '回到底部', 'Jump to latest'),
                  builder: (context, state) {
                    return Container(
                      height: AthenaSize.buttonHeight,
                      padding: const EdgeInsets.symmetric(
                        horizontal: AthenaSpacing.md,
                      ),
                      decoration: BoxDecoration(
                        color: state.active
                            ? colors.bgSubtle
                            : colors.bgSurface,
                        borderRadius: BorderRadius.circular(AthenaRadius.pill),
                        border: Border.all(
                          color: colors.borderDefault,
                          width: AthenaSize.borderWidth,
                        ),
                        boxShadow: AthenaShadows.popover(context),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            AthenaIcons.arrowDown,
                            size: AthenaSize.iconSm,
                            color: colors.textSecondary,
                          ),
                          const SizedBox(width: AthenaSpacing.xs2),
                          Text(
                            l10n(context, '回到底部', 'Jump to latest'),
                            style: AthenaTextStyles.captionStrong.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SessionDiffItem {
  const _SessionDiffItem({
    this.path,
    this.oldText,
    this.newText,
    this.unifiedText,
  });

  final String? path;
  final String? oldText;
  final String? newText;
  final String? unifiedText;
}

List<_SessionDiffItem> _collectSessionDiffs(SessionSnapshot? snapshot) {
  if (snapshot == null) return const [];
  final items = <_SessionDiffItem>[];
  for (final entry in snapshot.entries) {
    if (entry is! ToolEntry) continue;
    for (final content in entry.content) {
      switch (content) {
        case DiffToolContent(:final path, :final oldText, :final newText):
          items.add(
            _SessionDiffItem(path: path, oldText: oldText, newText: newText),
          );
        case MarkdownToolContent(:final markdown):
          if (!_looksLikeUnifiedDiff(markdown)) break;
          final lines = markdown.split('\n');
          String? path;
          var unified = markdown;
          if (lines.isNotEmpty &&
              !lines.first.startsWith('@@') &&
              !lines.first.startsWith('+') &&
              !lines.first.startsWith('-') &&
              !lines.first.startsWith('diff ')) {
            path = lines.first.trim();
            unified = lines.skip(1).join('\n');
          }
          items.add(_SessionDiffItem(path: path, unifiedText: unified));
        case RefToolContent():
          break;
      }
    }
  }
  return items;
}

class _DiffPanelBody extends StatelessWidget {
  const _DiffPanelBody({required this.diffs});

  final List<_SessionDiffItem> diffs;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return diffs.isEmpty
        ? _PanelHint(
            icon: AthenaIcons.diff,
            text: l10n(
              context,
              '本次会话还没有文件改动',
              'No file changes in this session yet',
            ),
          )
        : ListView.builder(
            padding: const EdgeInsets.fromLTRB(
              AthenaSpacing.md,
              AthenaSpacing.md,
              AthenaSpacing.md,
              AthenaSpacing.lg,
            ),
            itemCount: diffs.length,
            itemBuilder: (context, index) {
              final item = diffs[index];
              return Padding(
                key: ValueKey('diff-$index-${item.path ?? ''}'),
                padding: const EdgeInsets.only(bottom: AthenaSpacing.md),
                child: Container(
                  padding: const EdgeInsets.all(AthenaSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.bgSurface,
                    borderRadius: BorderRadius.circular(AthenaRadius.xxl),
                    border: Border.all(
                      color: colors.borderSubtle,
                      width: AthenaSize.borderWidth,
                    ),
                    boxShadow: AthenaShadows.card(context),
                  ),
                  child: _buildItem(context, item),
                ),
              );
            },
          );
  }

  Widget _buildItem(BuildContext context, _SessionDiffItem item) {
    final colors = context.colors;
    final unified = item.unifiedText;
    if (unified != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (item.path != null) ...[
            Row(
              children: [
                Icon(
                  AthenaIcons.description,
                  size: AthenaSize.iconSm,
                  color: colors.textTertiary,
                ),
                const SizedBox(width: AthenaSpacing.xs2),
                Expanded(
                  child: Text(
                    item.path!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AthenaTextStyles.codeSmall.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            if (unified.isNotEmpty) const SizedBox(height: AthenaSpacing.sm),
          ],
          if (unified.isNotEmpty) _UnifiedDiffCard(text: unified),
        ],
      );
    }
    return _DiffCard(
      path: item.path ?? '',
      oldText: item.oldText,
      newText: item.newText ?? '',
    );
  }
}

class _PanelTabChip extends StatelessWidget {
  const _PanelTabChip({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.lg);
    return AthenaPressable(
      onTap: onTap,
      borderRadius: radius,
      semanticLabel: label,
      builder: (context, state) {
        return AnimatedContainer(
          duration: AthenaMotion.fast,
          curve: AthenaMotion.standard,
          height: AthenaSize.controlSm,
          padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.xs2),
          decoration: BoxDecoration(
            color: selected
                ? colors.segmentThumb
                : state.active
                ? colors.bgHover
                : AthenaColors.transparent,
            borderRadius: radius,
            border: selected
                ? Border.all(
                    color: colors.borderSubtle,
                    width: AthenaSize.hairline,
                  )
                : null,
            boxShadow: selected ? AthenaShadows.raised(context) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: AthenaSize.iconSm,
                color: selected ? colors.textPrimary : colors.iconDefault,
              ),
              const SizedBox(width: AthenaSpacing.xs),
              Text(
                label,
                style: AthenaTextStyles.captionStrong.copyWith(
                  color: selected
                      ? colors.segmentTextActive
                      : colors.segmentText,
                  fontWeight: selected
                      ? AthenaFontWeight.semibold
                      : AthenaFontWeight.medium,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RightPanel extends StatelessWidget {
  const _RightPanel({
    required this.controller,
    required this.tab,
    required this.diffs,
    required this.onSelectTab,
    required this.onClose,
  });

  final WorkbenchController controller;
  final _PanelTab tab;
  final List<_SessionDiffItem> diffs;
  final ValueChanged<_PanelTab?> onSelectTab;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final sessionId = controller.selectedSessionId ?? 'none';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: AthenaSize.topBarHeight,
          child: Padding(
            padding: const EdgeInsets.only(
              left: AthenaSpacing.lg,
              right: AthenaSpacing.xs,
            ),
            child: Row(
              children: [
                Icon(
                  tab.icon,
                  size: AthenaSize.iconMd,
                  color: colors.iconDefault,
                ),
                const SizedBox(width: AthenaSpacing.sm),
                Expanded(
                  child: Text(
                    tab.titleFor(context),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AthenaTextStyles.titleSmall.copyWith(
                      color: colors.textPrimary,
                      fontSize: 14,
                    ),
                  ),
                ),
                if (tab == _PanelTab.diff)
                  Text(
                    l10n(
                      context,
                      '${diffs.length} 处改动',
                      '${diffs.length} changes',
                    ),
                    style: AthenaTextStyles.caption.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                const SizedBox(width: AthenaSpacing.xs),
                AthenaIconButton(
                  icon: AthenaIcons.close,
                  tooltip: l10n(context, '关闭面板', 'Close panel'),
                  onPressed: onClose,
                ),
              ],
            ),
          ),
        ),
        Container(height: AthenaSize.borderWidth, color: colors.borderSubtle),
        Container(
          margin: const EdgeInsets.fromLTRB(
            AthenaSpacing.sm2,
            AthenaSpacing.sm,
            AthenaSpacing.sm2,
            AthenaSpacing.sm,
          ),
          padding: const EdgeInsets.all(AthenaSpacing.xxs),
          decoration: BoxDecoration(
            color: colors.segmentTrack,
            borderRadius: BorderRadius.circular(AthenaRadius.xl),
          ),
          child: Wrap(
            spacing: AthenaSpacing.xxs,
            runSpacing: AthenaSpacing.xxs,
            children: [
              for (final item in _PanelTab.values)
                _PanelTabChip(
                  key: ValueKey('panel-tab-${item.name}'),
                  icon: item.icon,
                  label: item.labelFor(context),
                  selected: item == tab,
                  onTap: () => onSelectTab(item),
                ),
            ],
          ),
        ),
        Container(height: AthenaSize.borderWidth, color: colors.borderSubtle),
        Expanded(
          child: switch (tab) {
            _PanelTab.diff => _DiffPanelBody(diffs: diffs),
            _PanelTab.files => _FilesPanel(
              key: ValueKey('files-$sessionId'),
              controller: controller,
            ),
            _PanelTab.git => _GitPanel(
              key: ValueKey('git-$sessionId'),
              controller: controller,
            ),
            _PanelTab.search => _SearchPanel(
              key: ValueKey('search-$sessionId'),
              controller: controller,
            ),
            _PanelTab.terminal => _TerminalPanel(
              key: ValueKey('terminal-$sessionId'),
              controller: controller,
            ),
            _PanelTab.ask => _AskPanel(
              key: ValueKey('ask-$sessionId'),
              controller: controller,
            ),
            _PanelTab.routines => _RoutinesPanel(
              key: const ValueKey('routines'),
              controller: controller,
            ),
            _PanelTab.workflows => _WorkflowsPanel(
              key: const ValueKey('workflows'),
              controller: controller,
            ),
            _PanelTab.usage => _UsagePanel(
              key: const ValueKey('usage'),
              controller: controller,
            ),
            _PanelTab.artifacts => _ArtifactsPanel(
              key: const ValueKey('artifacts'),
              controller: controller,
            ),
            _PanelTab.extensions => _ExtensionsPanel(
              key: const ValueKey('extensions'),
              controller: controller,
            ),
            _PanelTab.tools => _ToolsPanel(
              key: const ValueKey('tools'),
              controller: controller,
            ),
            _PanelTab.remote => _RemotePanel(
              key: const ValueKey('remote'),
              controller: controller,
            ),
          },
        ),
      ],
    );
  }
}

TextField _panelTextField(
  BuildContext context, {
  Key? key,
  required TextEditingController controller,
  required String hint,
  int minLines = 1,
  int maxLines = 1,
  bool autofocus = false,
  void Function(String)? onSubmitted,
}) {
  final colors = context.colors;
  return TextField(
    key: key,
    controller: controller,
    autofocus: autofocus,
    minLines: minLines,
    maxLines: maxLines,
    onSubmitted: onSubmitted,
    style: AthenaTextStyles.body.copyWith(color: colors.textPrimary),
    cursorColor: colors.focus,
    decoration: athenaInputDecoration(context, hintText: hint),
  );
}

String _routineScheduleLabel(
  BuildContext context,
  RoutineSchedule schedule,
) => switch (schedule.kind) {
  RoutineScheduleKind.once => l10n(
    context,
    '一次性 ${schedule.at ?? ''}',
    'Once ${schedule.at ?? ''}',
  ),
  RoutineScheduleKind.every => l10n(
    context,
    '每隔 ${schedule.minutes ?? 0} 分钟',
    'Every ${schedule.minutes ?? 0} min',
  ),
  RoutineScheduleKind.weekly => l10n(
    context,
    '每周 ${(schedule.days ?? const []).map(_weekdayLabel).join('、')} ${schedule.time ?? ''}',
    'Weekly ${(schedule.days ?? const []).map((d) => '${d + 1}').join(',')} ${schedule.time ?? ''}',
  ),
};

String _weekdayLabel(int day) =>
    const ['周日', '周一', '周二', '周三', '周四', '周五', '周六'][day.clamp(0, 6)];

String _formatDateTime(int millis) {
  final date = DateTime.fromMillisecondsSinceEpoch(millis);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(date.month)}-${two(date.day)} '
      '${two(date.hour)}:${two(date.minute)}';
}

class _RoutinesPanel extends StatefulWidget {
  const _RoutinesPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_RoutinesPanel> createState() => _RoutinesPanelState();
}

class _RoutinesPanelState extends State<_RoutinesPanel> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _prompt = TextEditingController();
  final TextEditingController _minutes = TextEditingController(text: '30');
  List<Routine> _routines = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _agentId;

  @override
  void initState() {
    super.initState();
    _agentId = widget.controller.selectedAgentId.isEmpty
        ? null
        : widget.controller.selectedAgentId;
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _name.dispose();
    _prompt.dispose();
    _minutes.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final routines = await widget.controller.listRoutines();
      if (!mounted) return;
      setState(() {
        _routines = routines;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      final routines = await widget.controller.listRoutines();
      if (!mounted) return;
      setState(() {
        _routines = routines;
        _loading = false;
        _busy = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _busy = false;
        _loading = false;
      });
    }
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    final prompt = _prompt.text.trim();
    final minutes = int.tryParse(_minutes.text.trim());
    if (name.isEmpty || prompt.isEmpty) {
      setState(() => _error = '请填写任务名称和提示词');
      return;
    }
    if (minutes == null || minutes < 5 || minutes > 720) {
      setState(() => _error = '间隔需要在 5 到 720 分钟之间');
      return;
    }
    final agents = [
      for (final agent in widget.controller.agents)
        if (agent.available) agent,
    ];
    final preferred = widget.controller.selectedAgentId;
    final agentId =
        _agentId ??
        (preferred.isNotEmpty
            ? preferred
            : (agents.isNotEmpty ? agents.first.id : 'fake'));
    await _guard(() async {
      await widget.controller.createRoutine(
        RoutineCreateParams(
          name: name,
          prompt: prompt,
          schedule: RoutineSchedule.every(minutes: minutes),
          agentId: agentId,
          projectPath: widget.controller.selectedProjectPath,
        ),
      );
      if (mounted) {
        _name.clear();
        _prompt.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final agents = [
      for (final agent in widget.controller.agents)
        if (agent.available) agent,
    ];
    final preferred = widget.controller.selectedAgentId;
    final selectedAgent =
        _agentId ??
        (preferred.isNotEmpty
            ? preferred
            : (agents.isNotEmpty ? agents.first.id : 'fake'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) _PanelError(text: _error!),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(AthenaSpacing.md),
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: AthenaIconButton(
                  key: const ValueKey('routines-refresh'),
                  icon: AthenaIcons.sync,
                  tooltip: l10n(context, '刷新', 'Refresh'),
                  size: AthenaSize.controlSm,
                  iconSize: AthenaSize.iconSm,
                  onPressed: () => unawaited(_refresh()),
                ),
              ),
              const SizedBox(height: AthenaSpacing.xs),
              if (_loading && _routines.isEmpty)
                _PanelHint(text: l10n(context, '正在读取…', 'Loading…'))
              else if (_routines.isEmpty)
                _PanelHint(text: l10n(context, '还没有定时任务', 'No routines yet'))
              else
                for (final routine in _routines)
                  _RoutineCard(
                    key: ValueKey('routine-${routine.id}'),
                    routine: routine,
                    busy: _busy,
                    onToggle: () => unawaited(
                      _guard(
                        () => widget.controller.updateRoutine(
                          RoutineUpdateParams(
                            id: routine.id,
                            enabled: !routine.enabled,
                          ),
                        ),
                      ),
                    ),
                    onRun: () => unawaited(
                      _guard(() async {
                        await widget.controller.runRoutine(routine.id);
                      }),
                    ),
                    onDelete: () => unawaited(
                      _guard(() => widget.controller.deleteRoutine(routine.id)),
                    ),
                  ),
              const SizedBox(height: AthenaSpacing.lg),
              _PanelSectionTitle(title: l10n(context, '新建任务', 'New routine')),
              const SizedBox(height: AthenaSpacing.sm),
              _PanelBlock(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _panelTextField(
                      context,
                      key: const ValueKey('routine-name'),
                      controller: _name,
                      hint: l10n(context, '任务名称', 'Routine name'),
                    ),
                    const SizedBox(height: AthenaSpacing.sm),
                    _panelTextField(
                      context,
                      key: const ValueKey('routine-prompt'),
                      controller: _prompt,
                      hint: l10n(
                        context,
                        '每次运行时发送给 Agent 的提示词',
                        'Prompt sent to the agent on each run',
                      ),
                      minLines: 2,
                      maxLines: 4,
                    ),
                    const SizedBox(height: AthenaSpacing.sm),
                    _panelTextField(
                      context,
                      key: const ValueKey('routine-minutes'),
                      controller: _minutes,
                      hint: l10n(
                        context,
                        '间隔分钟（5–720）',
                        'Interval minutes (5–720)',
                      ),
                    ),
                    if (agents.isNotEmpty) ...[
                      const SizedBox(height: AthenaSpacing.sm),
                      Wrap(
                        spacing: AthenaSpacing.xs2,
                        runSpacing: AthenaSpacing.xs2,
                        children: [
                          for (final agent in agents)
                            _AgentChip(
                              agentId: agent.id,
                              label: agent.name,
                              selected: agent.id == selectedAgent,
                              onTap: () => setState(() => _agentId = agent.id),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AthenaSpacing.md),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _ActionButton(
                        key: const ValueKey('routine-create'),
                        label: _busy
                            ? l10n(context, '保存中…', 'Saving…')
                            : l10n(context, '创建任务', 'Create routine'),
                        primary: true,
                        onTap: () => unawaited(_create()),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _RoutineCard extends StatelessWidget {
  const _RoutineCard({
    super.key,
    required this.routine,
    required this.busy,
    required this.onToggle,
    required this.onRun,
    required this.onDelete,
  });

  final Routine routine;
  final bool busy;
  final VoidCallback onToggle;
  final VoidCallback onRun;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textTertiary,
    );
    final enabled = routine.enabled;
    return Container(
      margin: const EdgeInsets.only(bottom: AthenaSpacing.md),
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: AthenaShadows.card(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: AthenaSpacing.xxl2,
                height: AthenaSpacing.xxl2,
                decoration: BoxDecoration(
                  color: enabled ? colors.attentionSoft : colors.bgSubtle,
                  borderRadius: BorderRadius.circular(AthenaRadius.row),
                ),
                child: Icon(
                  AthenaIcons.schedule,
                  size: AthenaSize.iconMd,
                  color: enabled ? colors.attention : colors.textTertiary,
                ),
              ),
              const SizedBox(width: AthenaSpacing.sm2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      routine.name,
                      style: AthenaTextStyles.bodyStrong.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: AthenaSpacing.xxs),
                    Text(
                      l10n(
                        context,
                        '计划：${_routineScheduleLabel(context, routine.schedule)}',
                        'Schedule: ${_routineScheduleLabel(context, routine.schedule)}',
                      ),
                      style: AthenaTextStyles.caption.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: AthenaSpacing.sm),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AthenaSpacing.sm,
                  vertical: AthenaSpacing.xxs,
                ),
                decoration: BoxDecoration(
                  color: enabled ? colors.successSoft : colors.bgSubtle,
                  borderRadius: BorderRadius.circular(AthenaRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AthenaStatusDot(
                      color: enabled ? colors.success : colors.textTertiary,
                      size: AthenaSize.statusDot,
                    ),
                    const SizedBox(width: AthenaSpacing.xs),
                    Text(
                      enabled
                          ? l10n(context, '已启用', 'Enabled')
                          : l10n(context, '已停用', 'Disabled'),
                      style: AthenaTextStyles.captionStrong.copyWith(
                        color: enabled ? colors.success : colors.textTertiary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (routine.projectPath != null) ...[
            const SizedBox(height: AthenaSpacing.sm),
            Row(
              children: [
                Icon(
                  AthenaIcons.folder,
                  size: AthenaSize.iconSm,
                  color: colors.textTertiary,
                ),
                const SizedBox(width: AthenaSpacing.xs2),
                Expanded(
                  child: Text(
                    '目录：${routine.projectPath}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: caption,
                  ),
                ),
              ],
            ),
          ],
          if (routine.nextRunAt != null)
            Text('下次运行：${_formatDateTime(routine.nextRunAt!)}', style: caption),
          if (routine.lastRunAt != null)
            Text('上次运行：${_formatDateTime(routine.lastRunAt!)}', style: caption),
          if (routine.lastError != null)
            Padding(
              padding: const EdgeInsets.only(top: AthenaSpacing.xs),
              child: Text(
                '错误：${routine.lastError}',
                style: AthenaTextStyles.caption.copyWith(color: colors.danger),
              ),
            ),
          const SizedBox(height: AthenaSpacing.sm2),
          Wrap(
            spacing: AthenaSpacing.xs,
            runSpacing: AthenaSpacing.xs,
            children: [
              _ActionButton(
                key: ValueKey('routine-toggle-${routine.id}'),
                label: routine.enabled
                    ? l10n(context, '停用', 'Disable')
                    : l10n(context, '启用', 'Enable'),
                onTap: busy ? () {} : onToggle,
              ),
              _ActionButton(
                key: ValueKey('routine-run-${routine.id}'),
                label: l10n(context, '立即运行', 'Run now'),
                primary: true,
                onTap: busy ? () {} : onRun,
              ),
              _ActionButton(
                key: ValueKey('routine-delete-${routine.id}'),
                label: l10n(context, '删除', 'Delete'),
                onTap: busy ? () {} : onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String _workflowRunStatusLabel(
  BuildContext context,
  WorkflowRunStatus status,
) => switch (status) {
  WorkflowRunStatus.running => l10n(context, '运行中', 'Running'),
  WorkflowRunStatus.waitingReview => l10n(
    context,
    '等待审核',
    'Waiting for review',
  ),
  WorkflowRunStatus.completed => l10n(context, '已完成', 'Completed'),
  WorkflowRunStatus.failed => l10n(context, '失败', 'Failed'),
  WorkflowRunStatus.cancelled => l10n(context, '已取消', 'Cancelled'),
};

Color _workflowRunStatusColor(BuildContext context, WorkflowRunStatus status) {
  final colors = context.colors;
  return switch (status) {
    WorkflowRunStatus.running => colors.info,
    WorkflowRunStatus.waitingReview => colors.attention,
    WorkflowRunStatus.completed => colors.success,
    WorkflowRunStatus.failed => colors.danger,
    WorkflowRunStatus.cancelled => colors.textTertiary,
  };
}

IconData _workflowStepIcon(String status) => switch (status) {
  'running' => AthenaIcons.sync,
  'waiting_review' => AthenaIcons.pause,
  'completed' => AthenaIcons.checkCircle,
  'rejected' => AthenaIcons.cancel,
  'failed' => AthenaIcons.error,
  _ => AthenaIcons.radioUnchecked,
};

Color _workflowStepColor(BuildContext context, String status) {
  final colors = context.colors;
  return switch (status) {
    'completed' => colors.success,
    'running' => colors.info,
    'waiting_review' => colors.attention,
    'failed' || 'rejected' => colors.danger,
    _ => colors.textTertiary,
  };
}

class _WorkflowStepDraft {
  final TextEditingController title = TextEditingController();
  final TextEditingController prompt = TextEditingController();
  bool review = false;

  void dispose() {
    title.dispose();
    prompt.dispose();
  }
}

class _WorkflowsPanel extends StatefulWidget {
  const _WorkflowsPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_WorkflowsPanel> createState() => _WorkflowsPanelState();
}

class _WorkflowsPanelState extends State<_WorkflowsPanel> {
  final TextEditingController _name = TextEditingController();
  List<_WorkflowStepDraft> _drafts = [_WorkflowStepDraft()];
  List<WorkflowDefinition> _definitions = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _agentId;

  @override
  void initState() {
    super.initState();
    _agentId = widget.controller.selectedAgentId.isEmpty
        ? null
        : widget.controller.selectedAgentId;
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _name.dispose();
    for (final draft in _drafts) {
      draft.dispose();
    }
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final definitions = await widget.controller.listWorkflows();
      await widget.controller.listWorkflowRuns();
      if (!mounted) return;
      setState(() {
        _definitions = definitions;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      setState(() => _busy = false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _busy = false;
      });
    }
  }

  void _addStep() => setState(() => _drafts.add(_WorkflowStepDraft()));

  void _removeStep(int index) {
    if (_drafts.length <= 1) return;
    late _WorkflowStepDraft removed;
    setState(() {
      removed = _drafts.removeAt(index);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  Future<void> _create() async {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请填写工作流名称');
      return;
    }
    final steps = <WorkflowStep>[];
    for (var index = 0; index < _drafts.length; index++) {
      final title = _drafts[index].title.text.trim();
      final prompt = _drafts[index].prompt.text.trim();
      if (title.isEmpty || prompt.isEmpty) {
        setState(() => _error = '请填写每个步骤的标题和提示词');
        return;
      }
      steps.add(
        WorkflowStep(
          id: 'step-${index + 1}',
          title: title,
          prompt: prompt,
          review: _drafts[index].review,
        ),
      );
    }
    final agents = [
      for (final agent in widget.controller.agents)
        if (agent.available) agent,
    ];
    final preferred = widget.controller.selectedAgentId;
    final agentId =
        _agentId ??
        (preferred.isNotEmpty
            ? preferred
            : (agents.isNotEmpty ? agents.first.id : 'fake'));
    await _guard(() async {
      await widget.controller.createWorkflow(
        WorkflowCreateParams(
          name: name,
          agentId: agentId,
          projectPath: widget.controller.selectedProjectPath,
          steps: steps,
        ),
      );
      if (mounted) {
        final extras = _drafts.skip(1).toList();
        _name.clear();
        _drafts.first.title.clear();
        _drafts.first.prompt.clear();
        _drafts.first.review = false;
        _drafts = [_drafts.first];
        WidgetsBinding.instance.addPostFrameCallback((_) {
          for (final draft in extras) {
            draft.dispose();
          }
        });
      }
    });
  }

  Widget _buildStepDraft(BuildContext context, int index) {
    final colors = context.colors;
    final draft = _drafts[index];
    return Container(
      margin: const EdgeInsets.only(bottom: AthenaSpacing.sm),
      padding: const EdgeInsets.all(AthenaSpacing.sm),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: AthenaShadows.card(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '步骤 ${index + 1}',
                  style: AthenaTextStyles.caption.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              ),
              _ActionButton(
                key: ValueKey('workflow-step-review-$index'),
                label: draft.review ? '人工审核：开' : '人工审核：关',
                primary: draft.review,
                onTap: () => setState(() => draft.review = !draft.review),
              ),
              if (_drafts.length > 1) ...[
                const SizedBox(width: AthenaSpacing.xs),
                _ActionButton(
                  key: ValueKey('workflow-step-remove-$index'),
                  label: '移除',
                  onTap: () => _removeStep(index),
                ),
              ],
            ],
          ),
          const SizedBox(height: AthenaSpacing.xs),
          _panelTextField(
            context,
            key: ValueKey('workflow-step-title-$index'),
            controller: draft.title,
            hint: '步骤标题',
          ),
          const SizedBox(height: AthenaSpacing.xs),
          _panelTextField(
            context,
            key: ValueKey('workflow-step-prompt-$index'),
            controller: draft.prompt,
            hint: '发送给 Agent 的提示词',
            minLines: 2,
            maxLines: 4,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final runs = widget.controller.workflowRuns;
    final agents = [
      for (final agent in widget.controller.agents)
        if (agent.available) agent,
    ];
    final preferred = widget.controller.selectedAgentId;
    final selectedAgent =
        _agentId ??
        (preferred.isNotEmpty
            ? preferred
            : (agents.isNotEmpty ? agents.first.id : 'fake'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) _PanelError(text: _error!),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(AthenaSpacing.md),
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: AthenaIconButton(
                  key: const ValueKey('workflows-refresh'),
                  icon: AthenaIcons.sync,
                  tooltip: l10n(context, '刷新', 'Refresh'),
                  size: AthenaSize.controlSm,
                  iconSize: AthenaSize.iconSm,
                  onPressed: () => unawaited(_refresh()),
                ),
              ),
              const SizedBox(height: AthenaSpacing.xs),
              if (_loading && _definitions.isEmpty && runs.isEmpty)
                _PanelHint(text: l10n(context, '正在读取…', 'Loading…'))
              else if (_definitions.isEmpty && runs.isEmpty)
                _PanelHint(text: l10n(context, '还没有工作流', 'No workflows yet'))
              else ...[
                for (final definition in _definitions)
                  _WorkflowCard(
                    key: ValueKey('workflow-${definition.id}'),
                    definition: definition,
                    busy: _busy,
                    onRun: () => unawaited(
                      _guard(() async {
                        await widget.controller.runWorkflow(definition.id);
                      }),
                    ),
                    onDelete: () => unawaited(
                      _guard(
                        () => widget.controller.deleteWorkflow(definition.id),
                      ),
                    ),
                  ),
              ],
              if (runs.isNotEmpty) ...[
                const SizedBox(height: AthenaSpacing.md),
                _PanelSectionTitle(title: l10n(context, '运行记录', 'Run history')),
                const SizedBox(height: AthenaSpacing.sm),
                for (final run in runs)
                  _WorkflowRunCard(
                    key: ValueKey('workflow-run-${run.id}'),
                    run: run,
                    busy: _busy,
                    onApprove: () => unawaited(
                      _guard(() async {
                        await widget.controller.approveWorkflow(
                          run.id,
                          approved: true,
                        );
                      }),
                    ),
                    onReject: () => unawaited(
                      _guard(() async {
                        await widget.controller.approveWorkflow(
                          run.id,
                          approved: false,
                        );
                      }),
                    ),
                    onOpenSession: (sessionId) =>
                        unawaited(widget.controller.selectSession(sessionId)),
                  ),
              ],
              const SizedBox(height: AthenaSpacing.lg),
              _PanelSectionTitle(title: l10n(context, '新建工作流', 'New workflow')),
              const SizedBox(height: AthenaSpacing.sm),
              _PanelBlock(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _panelTextField(
                      context,
                      key: const ValueKey('workflow-name'),
                      controller: _name,
                      hint: l10n(context, '工作流名称', 'Workflow name'),
                    ),
                    const SizedBox(height: AthenaSpacing.sm),
                    for (var index = 0; index < _drafts.length; index++)
                      _buildStepDraft(context, index),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _ActionButton(
                        key: const ValueKey('workflow-add-step'),
                        label: l10n(context, '+ 添加步骤', '+ Add step'),
                        onTap: _addStep,
                      ),
                    ),
                    if (agents.isNotEmpty) ...[
                      const SizedBox(height: AthenaSpacing.sm),
                      Wrap(
                        spacing: AthenaSpacing.xs2,
                        runSpacing: AthenaSpacing.xs2,
                        children: [
                          for (final agent in agents)
                            _AgentChip(
                              agentId: agent.id,
                              label: agent.name,
                              selected: agent.id == selectedAgent,
                              onTap: () => setState(() => _agentId = agent.id),
                            ),
                        ],
                      ),
                    ],
                    const SizedBox(height: AthenaSpacing.md),
                    Align(
                      alignment: Alignment.centerRight,
                      child: _ActionButton(
                        key: const ValueKey('workflow-create'),
                        label: _busy
                            ? l10n(context, '保存中…', 'Saving…')
                            : l10n(context, '创建工作流', 'Create workflow'),
                        primary: true,
                        onTap: () => unawaited(_create()),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WorkflowCard extends StatelessWidget {
  const _WorkflowCard({
    super.key,
    required this.definition,
    required this.busy,
    required this.onRun,
    required this.onDelete,
  });

  final WorkflowDefinition definition;
  final bool busy;
  final VoidCallback onRun;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: AthenaSpacing.md),
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: AthenaShadows.card(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  definition.name,
                  style: AthenaTextStyles.bodyStrong.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              Text(
                definition.agentId,
                style: AthenaTextStyles.caption.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ],
          ),
          if (definition.description != null) ...[
            const SizedBox(height: AthenaSpacing.xs),
            Text(
              definition.description!,
              style: AthenaTextStyles.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: AthenaSpacing.sm),
          for (var index = 0; index < definition.steps.length; index++) ...[
            _WorkflowStepBox(index: index, step: definition.steps[index]),
            if (index < definition.steps.length - 1)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AthenaSpacing.xs),
                child: Row(
                  children: [
                    const SizedBox(width: AthenaSpacing.md),
                    Container(
                      width: AthenaSize.borderWidth,
                      height: AthenaSpacing.lg,
                      color: colors.borderStrong,
                    ),
                  ],
                ),
              ),
          ],
          const SizedBox(height: AthenaSpacing.sm),
          Row(
            children: [
              _ActionButton(
                key: ValueKey('workflow-run-${definition.id}'),
                label: l10n(context, '运行', 'Run'),
                primary: true,
                onTap: busy ? () {} : onRun,
              ),
              const SizedBox(width: AthenaSpacing.xs),
              _ActionButton(
                key: ValueKey('workflow-delete-${definition.id}'),
                label: l10n(context, '删除', 'Delete'),
                onTap: busy ? () {} : onDelete,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _WorkflowStepBox extends StatelessWidget {
  const _WorkflowStepBox({required this.index, required this.step});

  final int index;
  final WorkflowStep step;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AthenaSpacing.sm2,
        vertical: AthenaSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: colors.bgSubtle,
        borderRadius: BorderRadius.circular(AthenaRadius.row),
        border: Border.all(
          color: step.review
              ? colors.attention.withValues(alpha: 0.35)
              : colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
      ),
      child: Row(
        children: [
          AthenaStatusDot(
            color: step.review ? colors.attention : colors.borderStrong,
            size: AthenaSize.statusDot,
          ),
          const SizedBox(width: AthenaSpacing.sm2),
          Expanded(
            child: Text(
              '${index + 1}. ${step.title}',
              style: AthenaTextStyles.captionStrong.copyWith(
                color: colors.textPrimary,
              ),
            ),
          ),
          if (step.review)
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AthenaSpacing.sm,
                vertical: AthenaSpacing.xxs,
              ),
              decoration: BoxDecoration(
                color: colors.attentionSoft,
                borderRadius: BorderRadius.circular(AthenaRadius.pill),
              ),
              child: Text(
                l10n(context, '人工审核', 'Review'),
                style: AthenaTextStyles.captionStrong.copyWith(
                  color: colors.attention,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _WorkflowRunCard extends StatelessWidget {
  const _WorkflowRunCard({
    super.key,
    required this.run,
    required this.busy,
    required this.onApprove,
    required this.onReject,
    required this.onOpenSession,
  });

  final WorkflowRun run;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final ValueChanged<String> onOpenSession;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      margin: const EdgeInsets.only(bottom: AthenaSpacing.md),
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: AthenaShadows.card(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  run.name,
                  style: AthenaTextStyles.bodyStrong.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              Text(
                _workflowRunStatusLabel(context, run.status),
                style: AthenaTextStyles.caption.copyWith(
                  color: _workflowRunStatusColor(context, run.status),
                ),
              ),
            ],
          ),
          for (final step in run.steps)
            Padding(
              padding: const EdgeInsets.only(top: AthenaSpacing.xs),
              child: Row(
                children: [
                  Icon(
                    _workflowStepIcon(step.status),
                    size: AthenaSize.iconSm,
                    color: _workflowStepColor(context, step.status),
                  ),
                  const SizedBox(width: AthenaSpacing.xs),
                  Expanded(
                    child: Text(
                      step.review ? '${step.title} · 人工审核' : step.title,
                      style: AthenaTextStyles.caption.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  if (step.sessionId != null)
                    _ActionButton(
                      key: ValueKey(
                        'workflow-open-session-${run.id}-${step.stepId}',
                      ),
                      label: l10n(context, '打开会话', 'Open session'),
                      onTap: () => onOpenSession(step.sessionId!),
                    ),
                ],
              ),
            ),
          if (run.error != null) ...[
            const SizedBox(height: AthenaSpacing.xs),
            Text(
              run.error!,
              style: AthenaTextStyles.caption.copyWith(color: colors.danger),
            ),
          ],
          if (run.status == WorkflowRunStatus.waitingReview) ...[
            const SizedBox(height: AthenaSpacing.sm),
            Row(
              children: [
                _ActionButton(
                  key: ValueKey('workflow-approve-${run.id}'),
                  label: l10n(context, '审核通过', 'Approve'),
                  primary: true,
                  onTap: busy ? () {} : onApprove,
                ),
                const SizedBox(width: AthenaSpacing.xs),
                _ActionButton(
                  key: ValueKey('workflow-reject-${run.id}'),
                  label: l10n(context, '驳回', 'Reject'),
                  onTap: busy ? () {} : onReject,
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _UsagePanel extends StatefulWidget {
  const _UsagePanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_UsagePanel> createState() => _UsagePanelState();
}

class _UsagePanelState extends State<_UsagePanel> {
  UsageSummary? _summary;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final summary = await widget.controller.usageSummary();
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textSecondary,
    );
    final summary = _summary;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) _PanelError(text: _error!),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(AthenaSpacing.md),
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: AthenaIconButton(
                  key: const ValueKey('usage-refresh'),
                  icon: AthenaIcons.sync,
                  tooltip: l10n(context, '刷新', 'Refresh'),
                  size: AthenaSize.controlSm,
                  iconSize: AthenaSize.iconSm,
                  onPressed: () => unawaited(_refresh()),
                ),
              ),
              const SizedBox(height: AthenaSpacing.xs),
              if (_loading && summary == null)
                _PanelHint(text: l10n(context, '正在读取…', 'Loading…'))
              else if (summary == null)
                _PanelHint(text: l10n(context, '暂无用量数据', 'No usage data yet'))
              else ...[
                _PanelBlock(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AthenaSpacing.md,
                    vertical: AthenaSpacing.xs,
                  ),
                  child: Column(
                    children: [
                      _UsageRow(
                        label: l10n(context, '会话数', 'Sessions'),
                        value: '${summary.sessionCount}',
                      ),
                      _UsageRow(
                        label: l10n(context, '回合数', 'Turns'),
                        value: '${summary.turnCount}',
                      ),
                      _UsageRow(
                        label: l10n(context, '工具调用', 'Tool calls'),
                        value: '${summary.toolCount}',
                      ),
                      _UsageRow(
                        label: l10n(context, '输入 tokens', 'Input tokens'),
                        value: '${summary.inputTokens}',
                      ),
                      _UsageRow(
                        label: l10n(context, '输出 tokens', 'Output tokens'),
                        value: '${summary.outputTokens}',
                      ),
                      _UsageRow(
                        label: l10n(context, '缓存读取', 'Cache read'),
                        value: '${summary.cacheReadTokens}',
                      ),
                      _UsageRow(
                        label: l10n(context, '缓存写入', 'Cache write'),
                        value: '${summary.cacheWriteTokens}',
                      ),
                      _UsageRow(
                        label: l10n(context, '费用', 'Cost'),
                        value: summary.costUsd == null
                            ? l10n(context, '暂无计费数据', 'No pricing data')
                            : '\$${summary.costUsd!.toStringAsFixed(4)}',
                      ),
                    ],
                  ),
                ),
                if (summary.models.isNotEmpty) ...[
                  const SizedBox(height: AthenaSpacing.md),
                  _PanelSectionTitle(title: l10n(context, '按模型', 'By model')),
                  const SizedBox(height: AthenaSpacing.sm),
                  for (final model in summary.models)
                    Container(
                      margin: const EdgeInsets.only(bottom: AthenaSpacing.sm),
                      padding: const EdgeInsets.all(AthenaSpacing.md),
                      decoration: BoxDecoration(
                        color: colors.bgSurface,
                        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
                        border: Border.all(
                          color: colors.borderSubtle,
                          width: AthenaSize.borderWidth,
                        ),
                        boxShadow: AthenaShadows.card(context),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                AthenaIcons.bot,
                                size: AthenaSize.iconSm,
                                color: colors.textTertiary,
                              ),
                              const SizedBox(width: AthenaSpacing.xs2),
                              Expanded(
                                child: Text(
                                  model.model,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AthenaTextStyles.codeSmall.copyWith(
                                    color: colors.textPrimary,
                                    fontWeight: AthenaFontWeight.medium,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AthenaSpacing.xs),
                          Text(
                            l10n(
                              context,
                              '输入 ${model.inputTokens} · 输出 ${model.outputTokens}',
                              'Input ${model.inputTokens} · Output ${model.outputTokens}',
                            ),
                            style: caption,
                          ),
                          Text(
                            l10n(
                              context,
                              '缓存读 ${model.cacheReadTokens} · 写 ${model.cacheWriteTokens}',
                              'Cache read ${model.cacheReadTokens} · write ${model.cacheWriteTokens}',
                            ),
                            style: caption,
                          ),
                          if (model.costUsd != null)
                            Text(
                              l10n(
                                context,
                                '费用 \$${model.costUsd!.toStringAsFixed(4)}',
                                'Cost \$${model.costUsd!.toStringAsFixed(4)}',
                              ),
                              style: caption,
                            ),
                        ],
                      ),
                    ),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AthenaSpacing.sm),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: AthenaTextStyles.ui.copyWith(color: colors.textSecondary),
            ),
          ),
          Text(
            value,
            style: AthenaTextStyles.numeric.copyWith(color: colors.textPrimary),
          ),
        ],
      ),
    );
  }
}

String _artifactKindLabel(BuildContext context, ArtifactKind kind) =>
    switch (kind) {
      ArtifactKind.document => l10n(context, '文档', 'Document'),
      ArtifactKind.web => l10n(context, '网页', 'Web page'),
      ArtifactKind.slides => l10n(context, '幻灯片', 'Slides'),
      ArtifactKind.canvas => l10n(context, '画布', 'Canvas'),
    };

String _artifactExportFormat(ArtifactKind kind) => switch (kind) {
  ArtifactKind.document => 'docx',
  ArtifactKind.slides => 'pptx',
  ArtifactKind.web || ArtifactKind.canvas => 'html',
};

String _artifactExportLabel(BuildContext context, ArtifactKind kind) =>
    switch (kind) {
      ArtifactKind.document => l10n(context, '导出 DOCX', 'Export DOCX'),
      ArtifactKind.slides => l10n(context, '导出 PPTX', 'Export PPTX'),
      ArtifactKind.web ||
      ArtifactKind.canvas => l10n(context, '导出 HTML', 'Export HTML'),
    };

String _artifactSample(ArtifactKind kind) => switch (kind) {
  ArtifactKind.document => '# 新文档\n\n在这里写正文。\n\n- 要点一\n- 要点二',
  ArtifactKind.web =>
    '<!DOCTYPE html>\n<html><body><h1>Hello Athena</h1></body></html>',
  ArtifactKind.slides => '# 标题页\n- 要点一\n- 要点二\n\n# 第二页\n- 新的一段',
  ArtifactKind.canvas =>
    '<svg xmlns="http://www.w3.org/2000/svg" width="320" height="180">'
        '<rect width="320" height="180" fill="#f6f8fa"/>'
        '<text x="20" y="60" font-size="20">Canvas</text></svg>',
};

String _slidesToEditorText(JsonMap content) {
  final raw = content['slides'];
  if (raw is! List) return '';
  final buffer = StringBuffer();
  for (final item in raw) {
    if (item is! Map) continue;
    buffer.writeln('# ${item['title'] ?? ''}');
    final bullets = item['bullets'];
    if (bullets is List) {
      for (final bullet in bullets) {
        buffer.writeln('- $bullet');
      }
    }
    final notes = item['notes'];
    if (notes is String && notes.trim().isNotEmpty) {
      buffer.writeln('> ${notes.trim()}');
    }
    buffer.writeln();
  }
  return buffer.toString().trimRight();
}

JsonMap _slidesFromEditorText(String text) {
  final slides = <Map<String, Object?>>[];
  Map<String, Object?>? current;
  var bullets = <Object?>[];
  String? notes;
  void finish() {
    final slideTitle = current?['title'];
    if (current == null) return;
    final slide = <String, Object?>{
      'title': slideTitle,
      'bullets': List<Object?>.from(bullets),
    };
    final note = notes;
    if (note != null && note.trim().isNotEmpty) {
      slide['notes'] = note.trim();
    }
    slides.add(slide);
  }

  for (final rawLine in text.split('\n')) {
    final trimmed = rawLine.trim();
    if (trimmed.startsWith('# ')) {
      finish();
      current = {'title': trimmed.substring(2).trim()};
      bullets = <Object?>[];
      notes = null;
    } else if (trimmed.startsWith('> ')) {
      final note = trimmed.substring(2).trim();
      notes = notes == null ? note : '$notes\n$note';
    } else if (trimmed.startsWith('- ') || trimmed.startsWith('* ')) {
      if (current == null) {
        current = {'title': ''};
        bullets = <Object?>[];
        notes = null;
      }
      bullets.add(trimmed.substring(2).trim());
    } else if (trimmed.isNotEmpty) {
      if (current == null) {
        current = {'title': trimmed};
        bullets = <Object?>[];
        notes = null;
      } else {
        bullets.add(trimmed);
      }
    }
  }
  finish();
  if (slides.isEmpty) {
    return const {
      'slides': [
        {'title': '第一页', 'bullets': <Object?>[]},
      ],
    };
  }
  return {'slides': slides};
}

String _artifactToEditorText(ArtifactKind kind, JsonMap content) {
  switch (kind) {
    case ArtifactKind.document:
      final markdown = content['markdown'];
      return markdown is String ? markdown : '';
    case ArtifactKind.web:
      final html = content['html'];
      return html is String ? html : '';
    case ArtifactKind.slides:
      return _slidesToEditorText(content);
    case ArtifactKind.canvas:
      final svg = content['svg'];
      return svg is String ? svg : '';
  }
}

JsonMap _artifactFromEditorText(ArtifactKind kind, String text) =>
    switch (kind) {
      ArtifactKind.document => {'markdown': text},
      ArtifactKind.web => {'html': text},
      ArtifactKind.slides => _slidesFromEditorText(text),
      ArtifactKind.canvas => {'svg': text},
    };

List<({String title, List<String> bullets})> _artifactSlides(JsonMap content) {
  final raw = content['slides'];
  if (raw is! List) return const [];
  final slides = <({String title, List<String> bullets})>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final title = item['title'];
    final bullets = <String>[];
    final rawBullets = item['bullets'];
    if (rawBullets is List) {
      for (final bullet in rawBullets) {
        bullets.add('$bullet');
      }
    }
    slides.add((title: title is String ? title : '', bullets: bullets));
  }
  return slides;
}

class _ArtifactsPanel extends StatefulWidget {
  const _ArtifactsPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_ArtifactsPanel> createState() => _ArtifactsPanelState();
}

class _ArtifactsPanelState extends State<_ArtifactsPanel> {
  final TextEditingController _newTitle = TextEditingController();
  final TextEditingController _newContent = TextEditingController();
  final TextEditingController _editContent = TextEditingController();
  final TextEditingController _editNote = TextEditingController();
  final TextEditingController _commentAnchor = TextEditingController(
    text: 'overall',
  );
  final TextEditingController _commentText = TextEditingController();
  List<Artifact> _artifacts = const [];
  List<ArtifactComment> _comments = const [];
  ArtifactKind _newKind = ArtifactKind.document;
  bool _loading = true;
  bool _busy = false;
  bool _showCreate = false;
  String? _error;
  String? _status;
  String? _selectedId;
  int _selectedSlide = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _newTitle.dispose();
    _newContent.dispose();
    _editContent.dispose();
    _editNote.dispose();
    _commentAnchor.dispose();
    _commentText.dispose();
    super.dispose();
  }

  Artifact? get _selected {
    for (final artifact in _artifacts) {
      if (artifact.id == _selectedId) return artifact;
    }
    return null;
  }

  void _syncEditor(Artifact artifact) {
    _editContent.text = _artifactToEditorText(
      artifact.kind,
      artifact.current.content,
    );
    _editNote.clear();
    _commentAnchor.text = 'overall';
    _selectedSlide = 0;
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final artifacts = await widget.controller.listArtifacts();
      if (!mounted) return;
      Artifact? selected;
      for (final artifact in artifacts) {
        if (artifact.id == _selectedId) selected = artifact;
      }
      selected ??= artifacts.isNotEmpty ? artifacts.first : null;
      setState(() {
        _artifacts = artifacts;
        _selectedId = selected?.id;
        _loading = false;
      });
      if (selected != null) {
        _syncEditor(selected);
        await _loadComments(selected.id);
      } else {
        setState(() => _comments = const []);
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _loadComments(String artifactId) async {
    try {
      final comments = await widget.controller.listArtifactComments(artifactId);
      if (!mounted || _selectedId != artifactId) return;
      setState(() => _comments = comments);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = formatPortErrorMessage(error));
    }
  }

  Future<void> _selectArtifact(Artifact artifact) async {
    setState(() {
      _selectedId = artifact.id;
      _comments = const [];
      _error = null;
      _status = null;
    });
    _syncEditor(artifact);
    await _loadComments(artifact.id);
  }

  Future<void> _busyRun(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      setState(() => _busy = false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _busy = false;
      });
    }
  }

  Future<void> _create() async {
    final title = _newTitle.text.trim();
    if (title.isEmpty) {
      setState(() => _error = '请填写制品标题');
      return;
    }
    final content = _artifactFromEditorText(_newKind, _newContent.text);
    await _busyRun(() async {
      final artifact = await widget.controller.createArtifact(
        ArtifactCreateParams(title: title, kind: _newKind, content: content),
      );
      if (!mounted) return;
      _newTitle.clear();
      _newContent.clear();
      _selectedId = artifact.id;
      _showCreate = false;
    });
  }

  Future<void> _save() async {
    final selected = _selected;
    if (selected == null) return;
    final content = _artifactFromEditorText(selected.kind, _editContent.text);
    final note = _editNote.text.trim();
    _status = '已保存 v${selected.currentVersion + 1}';
    await _busyRun(() async {
      await widget.controller.updateArtifact(
        ArtifactUpdateParams(
          id: selected.id,
          content: content,
          note: note.isEmpty ? null : note,
        ),
      );
    });
  }

  void _selectNewKind(ArtifactKind kind) {
    setState(() {
      _newKind = kind;
      if (_newContent.text.trim().isEmpty) {
        _newContent.text = _artifactSample(kind);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final selected = _selected;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textSecondary,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) _PanelError(text: _error!),
        Expanded(
          child: ListView(
            key: const ValueKey('artifact-scroll'),
            padding: const EdgeInsets.all(AthenaSpacing.md),
            children: [
              Row(
                children: [
                  _ActionButton(
                    key: const ValueKey('artifact-new-toggle'),
                    label: _showCreate
                        ? l10n(context, '收起新建', 'Collapse')
                        : l10n(context, '新建制品', 'New artifact'),
                    primary: !_showCreate,
                    onTap: () => setState(() {
                      _showCreate = !_showCreate;
                      if (_showCreate && _newContent.text.trim().isEmpty) {
                        _newContent.text = _artifactSample(_newKind);
                      }
                    }),
                  ),
                  const Spacer(),
                  AthenaIconButton(
                    key: const ValueKey('artifact-refresh'),
                    icon: AthenaIcons.sync,
                    tooltip: l10n(context, '刷新', 'Refresh'),
                    size: AthenaSize.controlSm,
                    iconSize: AthenaSize.iconSm,
                    onPressed: () => unawaited(_refresh()),
                  ),
                ],
              ),
              if (_showCreate) ...[
                const SizedBox(height: AthenaSpacing.sm),
                Container(
                  padding: const EdgeInsets.all(AthenaSpacing.sm),
                  decoration: BoxDecoration(
                    color: colors.bgSurface,
                    borderRadius: BorderRadius.circular(AthenaRadius.xxl),
                    border: Border.all(
                      color: colors.borderSubtle,
                      width: AthenaSize.borderWidth,
                    ),
                    boxShadow: AthenaShadows.card(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _panelTextField(
                        context,
                        key: const ValueKey('artifact-title'),
                        controller: _newTitle,
                        hint: l10n(context, '制品标题', 'Artifact title'),
                      ),
                      const SizedBox(height: AthenaSpacing.xs),
                      Wrap(
                        spacing: AthenaSpacing.xs,
                        runSpacing: AthenaSpacing.xs,
                        children: [
                          for (final kind in ArtifactKind.values)
                            _AgentChip(
                              key: ValueKey('artifact-kind-${kind.wireName}'),
                              label: _artifactKindLabel(context, kind),
                              selected: kind == _newKind,
                              onTap: () => _selectNewKind(kind),
                            ),
                        ],
                      ),
                      const SizedBox(height: AthenaSpacing.xs),
                      _panelTextField(
                        context,
                        key: const ValueKey('artifact-content'),
                        controller: _newContent,
                        hint: l10n(
                          context,
                          '内容（Markdown / HTML / 幻灯片大纲 / SVG）',
                          'Content (Markdown / HTML / slide outline / SVG)',
                        ),
                        minLines: 4,
                        maxLines: 10,
                      ),
                      const SizedBox(height: AthenaSpacing.sm),
                      Align(
                        alignment: Alignment.centerRight,
                        child: _ActionButton(
                          key: const ValueKey('artifact-create'),
                          label: _busy
                              ? l10n(context, '保存中…', 'Saving…')
                              : l10n(context, '创建', 'Create'),
                          primary: true,
                          onTap: () => unawaited(_create()),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: AthenaSpacing.md),
              if (_loading && _artifacts.isEmpty)
                _PanelHint(text: l10n(context, '正在读取…', 'Loading…'))
              else if (_artifacts.isEmpty)
                _PanelHint(
                  text: l10n(context, '还没有 Artifacts', 'No artifacts yet'),
                )
              else
                for (final artifact in _artifacts)
                  Container(
                    key: ValueKey('artifact-card-${artifact.id}'),
                    margin: const EdgeInsets.only(bottom: AthenaSpacing.sm),
                    padding: const EdgeInsets.all(AthenaSpacing.sm),
                    decoration: BoxDecoration(
                      color: artifact.id == _selectedId
                          ? colors.bgSelected
                          : colors.bgSurface,
                      borderRadius: BorderRadius.circular(AthenaRadius.md),
                      border: Border.all(
                        color: artifact.id == _selectedId
                            ? colors.accent
                            : colors.borderDefault,
                        width: AthenaSize.borderWidth,
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: AthenaPressable(
                            key: ValueKey('artifact-select-${artifact.id}'),
                            onTap: () => unawaited(_selectArtifact(artifact)),
                            borderRadius: BorderRadius.circular(
                              AthenaRadius.row,
                            ),
                            builder: (context, state) {
                              return Container(
                                padding: const EdgeInsets.all(AthenaSpacing.xs),
                                decoration: BoxDecoration(
                                  color: state.active
                                      ? colors.bgHover
                                      : AthenaColors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    AthenaRadius.row,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      artifact.title,
                                      style: AthenaTextStyles.ui.copyWith(
                                        color: colors.textPrimary,
                                        fontWeight: state.active
                                            ? AthenaFontWeight.medium
                                            : AthenaFontWeight.normal,
                                      ),
                                    ),
                                    const SizedBox(height: AthenaSpacing.xs),
                                    Text(
                                      '${_artifactKindLabel(context, artifact.kind)} · '
                                      'v${artifact.currentVersion}'
                                      '${artifact.published ? ' · 已发布' : ''}',
                                      style: caption,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                        _ActionButton(
                          key: ValueKey('artifact-delete-${artifact.id}'),
                          label: l10n(context, '删除', 'Delete'),
                          onTap: _busy
                              ? () {}
                              : () => unawaited(
                                  _busyRun(
                                    () => widget.controller.deleteArtifact(
                                      artifact.id,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
              if (selected != null) ...[
                const SizedBox(height: AthenaSpacing.md),
                _buildDetail(context, selected),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildDetail(BuildContext context, Artifact artifact) {
    final colors = context.colors;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textPrimary,
    );
    final content = artifact.current.content;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          artifact.title,
          style: AthenaTextStyles.bodyStrong.copyWith(
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: AthenaSpacing.xs),
        Text(
          l10n(
            context,
            '${_artifactKindLabel(context, artifact.kind)} · 当前版本 v${artifact.currentVersion}',
            '${_artifactKindLabel(context, artifact.kind)} · current v${artifact.currentVersion}',
          ),
          style: AthenaTextStyles.caption.copyWith(color: colors.textSecondary),
        ),
        const SizedBox(height: AthenaSpacing.sm),
        Wrap(
          spacing: AthenaSpacing.xs,
          runSpacing: AthenaSpacing.xs,
          children: [
            _ActionButton(
              key: const ValueKey('artifact-export'),
              label: _artifactExportLabel(context, artifact.kind),
              onTap: _busy
                  ? () {}
                  : () => unawaited(
                      _busyRun(() async {
                        final result = await widget.controller.exportArtifact(
                          ArtifactExportParams(
                            id: artifact.id,
                            format: _artifactExportFormat(artifact.kind),
                          ),
                        );
                        _status = '已导出：${result.path}';
                      }),
                    ),
            ),
            _ActionButton(
              key: const ValueKey('artifact-publish'),
              label: artifact.published
                  ? l10n(context, '重新发布', 'Republish')
                  : l10n(context, '发布', 'Publish'),
              primary: !artifact.published,
              onTap: _busy
                  ? () {}
                  : () => unawaited(
                      _busyRun(() async {
                        final result = await widget.controller.publishArtifact(
                          ArtifactPublishParams(id: artifact.id),
                        );
                        _status = '已发布：${result.url}';
                      }),
                    ),
            ),
            if (artifact.publishedVersion != null)
              _ActionButton(
                key: const ValueKey('artifact-unpublish'),
                label: l10n(context, '取消发布', 'Unpublish'),
                onTap: _busy
                    ? () {}
                    : () => unawaited(
                        _busyRun(() async {
                          await widget.controller.unpublishArtifact(
                            artifact.id,
                          );
                          _status = '已取消发布';
                        }),
                      ),
              ),
          ],
        ),
        if (_status != null) ...[
          const SizedBox(height: AthenaSpacing.xs),
          Text(
            _status!,
            style: AthenaTextStyles.caption.copyWith(color: colors.success),
          ),
        ],
        const SizedBox(height: AthenaSpacing.md),
        _PanelSectionTitle(title: l10n(context, '预览', 'Preview')),
        const SizedBox(height: AthenaSpacing.xs),
        _buildPreview(context, artifact, content),
        const SizedBox(height: AthenaSpacing.md),
        _PanelSectionTitle(title: l10n(context, '版本历史', 'Version history')),
        const SizedBox(height: AthenaSpacing.xs),
        for (final version in artifact.versions.reversed)
          Padding(
            padding: const EdgeInsets.only(bottom: AthenaSpacing.xs),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'v${version.version}'
                    '${version.version == artifact.currentVersion ? '（当前）' : ''}'
                    '${version.note == null ? '' : ' · ${version.note}'}',
                    style: AthenaTextStyles.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                if (version.version != artifact.currentVersion)
                  _ActionButton(
                    key: ValueKey('artifact-revert-${version.version}'),
                    label: l10n(context, '还原', 'Restore'),
                    onTap: _busy
                        ? () {}
                        : () => unawaited(
                            _busyRun(() async {
                              await widget.controller.revertArtifact(
                                ArtifactRevertParams(
                                  id: artifact.id,
                                  version: version.version,
                                ),
                              );
                              _status = '已还原到版本 ${version.version}';
                            }),
                          ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: AthenaSpacing.md),
        _PanelSectionTitle(title: l10n(context, '评论', 'Comments')),
        const SizedBox(height: AthenaSpacing.xs),
        if (_comments.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: AthenaSpacing.xs),
            child: Text(
              l10n(context, '还没有评论', 'No comments yet'),
              style: AthenaTextStyles.caption.copyWith(
                color: colors.textTertiary,
              ),
            ),
          )
        else
          for (final comment in _comments)
            Padding(
              padding: const EdgeInsets.only(bottom: AthenaSpacing.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      '[${comment.anchor}] v${comment.version}'
                      '${comment.resolved ? '（已解决）' : ''}：${comment.text}',
                      style: caption,
                    ),
                  ),
                  if (!comment.resolved)
                    _ActionButton(
                      key: ValueKey('artifact-comment-resolve-${comment.id}'),
                      label: l10n(context, '解决', 'Resolve'),
                      onTap: _busy
                          ? () {}
                          : () => unawaited(
                              _busyRun(
                                () => widget.controller.resolveArtifactComment(
                                  ArtifactCommentResolveParams(
                                    artifactId: artifact.id,
                                    commentId: comment.id,
                                  ),
                                ),
                              ),
                            ),
                    ),
                ],
              ),
            ),
        const SizedBox(height: AthenaSpacing.xs),
        _panelTextField(
          context,
          key: const ValueKey('artifact-comment-anchor'),
          controller: _commentAnchor,
          hint: l10n(
            context,
            '评论锚点（overall / slide-1）',
            'Comment anchor (overall / slide-1)',
          ),
        ),
        const SizedBox(height: AthenaSpacing.xs),
        _panelTextField(
          context,
          key: const ValueKey('artifact-comment-text'),
          controller: _commentText,
          hint: l10n(context, '评论内容', 'Comment'),
        ),
        const SizedBox(height: AthenaSpacing.xs),
        Align(
          alignment: Alignment.centerRight,
          child: _ActionButton(
            key: const ValueKey('artifact-comment-add'),
            label: l10n(context, '添加评论', 'Add comment'),
            onTap: _busy
                ? () {}
                : () => unawaited(
                    _busyRun(() async {
                      final text = _commentText.text.trim();
                      if (text.isEmpty) return;
                      await widget.controller.addArtifactComment(
                        ArtifactCommentAddParams(
                          artifactId: artifact.id,
                          anchor: _commentAnchor.text.trim().isEmpty
                              ? 'overall'
                              : _commentAnchor.text.trim(),
                          text: text,
                        ),
                      );
                      _commentText.clear();
                    }),
                  ),
          ),
        ),
        const SizedBox(height: AthenaSpacing.md),
        _PanelSectionTitle(
          title: l10n(
            context,
            '编辑内容（保存为新版本）',
            'Edit content (saves a new version)',
          ),
        ),
        const SizedBox(height: AthenaSpacing.xs),
        _panelTextField(
          context,
          key: const ValueKey('artifact-edit-content'),
          controller: _editContent,
          hint: l10n(
            context,
            'Markdown / HTML / 幻灯片大纲（# 标题、- 要点）/ SVG',
            'Markdown / HTML / slide outline (# title, - bullet) / SVG',
          ),
          minLines: 4,
          maxLines: 10,
        ),
        const SizedBox(height: AthenaSpacing.xs),
        _panelTextField(
          context,
          key: const ValueKey('artifact-edit-note'),
          controller: _editNote,
          hint: l10n(context, '版本说明（可选）', 'Version note (optional)'),
        ),
        const SizedBox(height: AthenaSpacing.xs),
        Align(
          alignment: Alignment.centerRight,
          child: _ActionButton(
            key: const ValueKey('artifact-save'),
            label: _busy
                ? l10n(context, '保存中…', 'Saving…')
                : l10n(context, '保存新版本', 'Save new version'),
            primary: true,
            onTap: () => unawaited(_save()),
          ),
        ),
      ],
    );
  }

  Widget _buildPreview(
    BuildContext context,
    Artifact artifact,
    JsonMap content,
  ) {
    final colors = context.colors;
    switch (artifact.kind) {
      case ArtifactKind.slides:
        final slides = _artifactSlides(content);
        return Column(
          children: [
            for (var index = 0; index < slides.length; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: AthenaSpacing.sm),
                child: AthenaPressable(
                  key: ValueKey('artifact-slide-$index'),
                  borderRadius: BorderRadius.circular(AthenaRadius.md),
                  onTap: () {
                    setState(() {
                      _selectedSlide = index;
                      _commentAnchor.text = 'slide-${index + 1}';
                    });
                  },
                  builder: (context, state) => Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(AthenaSpacing.sm),
                    decoration: BoxDecoration(
                      color: state.active ? colors.bgSubtle : colors.bgRaised,
                      borderRadius: BorderRadius.circular(AthenaRadius.md),
                      border: Border.all(
                        color: _selectedSlide == index
                            ? colors.accent
                            : colors.borderDefault,
                        width: AthenaSize.borderWidth,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '第 ${index + 1} 页',
                          style: AthenaTextStyles.caption.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                        const SizedBox(height: AthenaSpacing.xs),
                        Text(
                          slides[index].title,
                          style: AthenaTextStyles.bodyStrong.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        for (final bullet in slides[index].bullets)
                          Text(
                            '• $bullet',
                            style: AthenaTextStyles.caption.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        );
      case ArtifactKind.document:
        final markdown = content['markdown'];
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AthenaSpacing.sm),
          decoration: BoxDecoration(
            color: colors.bgSurface,
            borderRadius: BorderRadius.circular(AthenaRadius.xxl),
            border: Border.all(
              color: colors.borderSubtle,
              width: AthenaSize.borderWidth,
            ),
            boxShadow: AthenaShadows.card(context),
          ),
          child: AthenaMarkdown(data: markdown is String ? markdown : ''),
        );
      case ArtifactKind.web:
        final html = content['html'];
        return _artifactSourcePreview(context, html is String ? html : '');
      case ArtifactKind.canvas:
        final svg = content['svg'];
        return _artifactSourcePreview(context, svg is String ? svg : '');
    }
  }

  Widget _artifactSourcePreview(BuildContext context, String source) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AthenaSpacing.sm),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: AthenaShadows.card(context),
      ),
      child: Text(
        source.isEmpty ? '（空）' : source,
        maxLines: 12,
        overflow: TextOverflow.ellipsis,
        style: AthenaTextStyles.codeSmall.copyWith(color: colors.textPrimary),
      ),
    );
  }
}

enum _ExtensionTab {
  plugins('插件'),
  skills('Skills'),
  mcp('MCP'),
  marketplace('市场'),
  bots('Bots');

  const _ExtensionTab(this.label);

  final String label;

  String labelFor(BuildContext context) => switch (this) {
    _ExtensionTab.plugins => l10n(context, '插件', 'Plugins'),
    _ExtensionTab.skills => 'Skills',
    _ExtensionTab.mcp => 'MCP',
    _ExtensionTab.marketplace => l10n(context, '市场', 'Marketplace'),
    _ExtensionTab.bots => 'Bots',
  };
}

IconData _extensionTabIcon(_ExtensionTab tab) => switch (tab) {
  _ExtensionTab.plugins => AthenaIcons.extension,
  _ExtensionTab.skills => AthenaIcons.sparkles,
  _ExtensionTab.mcp => AthenaIcons.plug,
  _ExtensionTab.bots => AthenaIcons.bot,
  _ExtensionTab.marketplace => AthenaIcons.store,
};

class _ExtensionCard extends StatelessWidget {
  const _ExtensionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: AthenaShadows.card(context),
      ),
      child: child,
    );
  }
}

class _ExtensionsPanel extends StatefulWidget {
  const _ExtensionsPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_ExtensionsPanel> createState() => _ExtensionsPanelState();
}

class _ExtensionsPanelState extends State<_ExtensionsPanel> {
  final TextEditingController _pluginPath = TextEditingController();
  final TextEditingController _skillName = TextEditingController();
  final TextEditingController _skillInstructions = TextEditingController();
  final TextEditingController _mcpName = TextEditingController();
  final TextEditingController _mcpCommand = TextEditingController();
  final TextEditingController _mcpArgs = TextEditingController();
  final TextEditingController _botName = TextEditingController();
  final TextEditingController _botRole = TextEditingController();
  List<PluginInfo> _plugins = const [];
  List<SkillInfo> _skills = const [];
  List<McpServerInfo> _mcpServers = const [];
  List<BotInfo> _bots = const [];
  List<MarketplaceItem> _marketplace = const [];
  _ExtensionTab _tab = _ExtensionTab.plugins;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _status;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _pluginPath.dispose();
    _skillName.dispose();
    _skillInstructions.dispose();
    _mcpName.dispose();
    _mcpCommand.dispose();
    _mcpArgs.dispose();
    _botName.dispose();
    _botRole.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final plugins = await widget.controller.listPlugins();
      final skills = await widget.controller.listSkills();
      final mcpServers = await widget.controller.listMcpServers();
      final bots = await widget.controller.listBots();
      final marketplace = await widget.controller.listMarketplace();
      if (!mounted) return;
      setState(() {
        _plugins = plugins;
        _skills = skills;
        _mcpServers = mcpServers;
        _bots = bots;
        _marketplace = marketplace;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _guard(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      await _refresh();
      if (!mounted) return;
      setState(() => _busy = false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _busy = false;
      });
    }
  }

  Future<void> _installPlugin() async {
    final path = _pluginPath.text.trim();
    if (path.isEmpty) {
      setState(() => _error = '请填写插件目录路径');
      return;
    }
    await _guard(() async {
      final plugin = await widget.controller.installPlugin(path);
      if (!mounted) return;
      _pluginPath.clear();
      _status = '已安装插件：${plugin.name}';
    });
  }

  Future<void> _createSkill() async {
    final name = _skillName.text.trim();
    final instructions = _skillInstructions.text.trim();
    if (name.isEmpty || instructions.isEmpty) {
      setState(() => _error = '请填写 Skill 名称和说明');
      return;
    }
    await _guard(() async {
      final skill = await widget.controller.createSkill(
        SkillCreateParams(name: name, instructions: instructions),
      );
      if (!mounted) return;
      _skillName.clear();
      _skillInstructions.clear();
      _status = '已创建 Skill：${skill.name}';
    });
  }

  Future<void> _createMcp() async {
    final name = _mcpName.text.trim();
    final command = _mcpCommand.text.trim();
    if (name.isEmpty || command.isEmpty) {
      setState(() => _error = '请填写 MCP 名称和命令');
      return;
    }
    final args = _mcpArgs.text.trim().isEmpty
        ? const <String>[]
        : _mcpArgs.text.trim().split(RegExp(r'\s+')).toList();
    await _guard(() async {
      final server = await widget.controller.createMcpServer(
        McpServerCreateParams(name: name, command: command, args: args),
      );
      if (!mounted) return;
      _mcpName.clear();
      _mcpCommand.clear();
      _mcpArgs.clear();
      _status = '已添加 MCP 服务器：${server.name}';
    });
  }

  Future<void> _createBot() async {
    final name = _botName.text.trim();
    final role = _botRole.text.trim();
    if (name.isEmpty) {
      setState(() => _error = '请填写 Bot 名称');
      return;
    }
    await _guard(() async {
      final bot = await widget.controller.createBot(
        BotCreateParams(name: name, role: role),
      );
      if (!mounted) return;
      _botName.clear();
      _botRole.clear();
      _status = '已创建 Bot：${bot.name}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) _PanelError(text: _error!),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AthenaSpacing.md,
            AthenaSpacing.xs,
            AthenaSpacing.md,
            AthenaSpacing.xs,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(AthenaSpacing.xxs),
                  decoration: BoxDecoration(
                    color: colors.segmentTrack,
                    borderRadius: BorderRadius.circular(AthenaRadius.xl),
                  ),
                  child: Wrap(
                    spacing: AthenaSpacing.xxs,
                    runSpacing: AthenaSpacing.xxs,
                    children: [
                      for (final tab in _ExtensionTab.values)
                        _PanelTabChip(
                          key: ValueKey('ext-tab-${tab.name}'),
                          icon: _extensionTabIcon(tab),
                          label: tab.labelFor(context),
                          selected: tab == _tab,
                          onTap: () => setState(() {
                            _tab = tab;
                            _status = null;
                          }),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: AthenaSpacing.xs),
              AthenaIconButton(
                key: const ValueKey('ext-refresh'),
                icon: AthenaIcons.sync,
                tooltip: l10n(context, '刷新', 'Refresh'),
                size: AthenaSize.controlSm,
                iconSize: AthenaSize.iconSm,
                onPressed: () => unawaited(_refresh()),
              ),
            ],
          ),
        ),
        if (_status != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
            child: Text(
              _status!,
              style: AthenaTextStyles.caption.copyWith(color: colors.success),
            ),
          ),
        Expanded(
          child: ListView(
            key: ValueKey('ext-scroll-${_tab.name}'),
            padding: const EdgeInsets.all(AthenaSpacing.md),
            children: _tabChildren(context),
          ),
        ),
      ],
    );
  }

  List<Widget> _tabChildren(BuildContext context) {
    final colors = context.colors;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textSecondary,
    );
    switch (_tab) {
      case _ExtensionTab.plugins:
        return [
          if (_loading && _plugins.isEmpty)
            const _PanelHint(text: '正在读取…')
          else if (_plugins.isEmpty)
            _PanelHint(
              text: l10n(context, '还没有安装插件', 'No plugins installed yet'),
            ),
          for (final plugin in _plugins)
            Padding(
              padding: const EdgeInsets.only(bottom: AthenaSpacing.sm),
              child: _ExtensionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            plugin.name,
                            style: AthenaTextStyles.bodyStrong.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          plugin.enabled ? '已启用' : '已停用',
                          style: AthenaTextStyles.caption.copyWith(
                            color: plugin.enabled
                                ? colors.success
                                : colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AthenaSpacing.xs),
                    Text(
                      '${plugin.id} · v${plugin.manifest.version} · '
                      '${plugin.source}',
                      style: caption,
                    ),
                    if (plugin.manifest.description != null)
                      Text(plugin.manifest.description!, style: caption),
                    if (plugin.manifest.instructions.isNotEmpty)
                      Text(
                        '注入说明：${plugin.manifest.instructions}',
                        style: caption,
                      ),
                    if (plugin.manifest.env.isNotEmpty)
                      Text(
                        '注入环境变量：${plugin.manifest.env.keys.join(', ')}',
                        style: caption,
                      ),
                    const SizedBox(height: AthenaSpacing.sm),
                    Wrap(
                      spacing: AthenaSpacing.xs,
                      runSpacing: AthenaSpacing.xs,
                      children: [
                        _ActionButton(
                          key: ValueKey('ext-plugin-toggle-${plugin.id}'),
                          label: plugin.enabled
                              ? l10n(context, '停用', 'Disable')
                              : l10n(context, '启用', 'Enable'),
                          primary: !plugin.enabled,
                          onTap: _busy
                              ? () {}
                              : () => unawaited(
                                  _guard(
                                    () => widget.controller.setPluginEnabled(
                                      plugin.id,
                                      !plugin.enabled,
                                    ),
                                  ),
                                ),
                        ),
                        _ActionButton(
                          key: ValueKey('ext-plugin-uninstall-${plugin.id}'),
                          label: l10n(context, '卸载', 'Uninstall'),
                          onTap: _busy
                              ? () {}
                              : () => unawaited(
                                  _guard(
                                    () => widget.controller.uninstallPlugin(
                                      plugin.id,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AthenaSpacing.md),
          _PanelSectionTitle(
            title: l10n(context, '从本地文件夹安装', 'Install from folder'),
          ),
          const SizedBox(height: AthenaSpacing.xs),
          _PanelBlock(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _panelTextField(
                  context,
                  key: const ValueKey('ext-plugin-path'),
                  controller: _pluginPath,
                  hint: l10n(
                    context,
                    '插件目录路径（包含 plugin.json）',
                    'Plugin folder path (with plugin.json)',
                  ),
                ),
                const SizedBox(height: AthenaSpacing.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: _ActionButton(
                    key: const ValueKey('ext-plugin-install'),
                    label: l10n(context, '安装插件', 'Install plugin'),
                    primary: true,
                    onTap: () => unawaited(_installPlugin()),
                  ),
                ),
              ],
            ),
          ),
        ];
      case _ExtensionTab.skills:
        return [
          for (final skill in _skills)
            Padding(
              padding: const EdgeInsets.only(bottom: AthenaSpacing.sm),
              child: _ExtensionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            skill.builtin ? '${skill.name}（内置）' : skill.name,
                            style: AthenaTextStyles.bodyStrong.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          skill.enabled ? '已启用' : '已停用',
                          style: AthenaTextStyles.caption.copyWith(
                            color: skill.enabled
                                ? colors.success
                                : colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                    if (skill.description.isNotEmpty)
                      Text(skill.description, style: caption),
                    Text(
                      skill.instructions,
                      style: caption,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: AthenaSpacing.sm),
                    Wrap(
                      spacing: AthenaSpacing.xs,
                      runSpacing: AthenaSpacing.xs,
                      children: [
                        _ActionButton(
                          key: ValueKey('ext-skill-toggle-${skill.id}'),
                          label: skill.enabled ? '停用' : '启用',
                          primary: !skill.enabled,
                          onTap: _busy
                              ? () {}
                              : () => unawaited(
                                  _guard(
                                    () => widget.controller.updateSkill(
                                      SkillUpdateParams(
                                        id: skill.id,
                                        enabled: !skill.enabled,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        if (!skill.builtin)
                          _ActionButton(
                            key: ValueKey('ext-skill-delete-${skill.id}'),
                            label: l10n(context, '删除', 'Delete'),
                            onTap: _busy
                                ? () {}
                                : () => unawaited(
                                    _guard(
                                      () => widget.controller.deleteSkill(
                                        skill.id,
                                      ),
                                    ),
                                  ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AthenaSpacing.md),
          _PanelSectionTitle(
            title: l10n(
              context,
              '新建 Skill（启用后注入所有 Agent 回合）',
              'New skill (applied to all agents when enabled)',
            ),
          ),
          const SizedBox(height: AthenaSpacing.xs),
          _PanelBlock(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _panelTextField(
                  context,
                  key: const ValueKey('ext-skill-name'),
                  controller: _skillName,
                  hint: l10n(context, 'Skill 名称', 'Skill name'),
                ),
                const SizedBox(height: AthenaSpacing.sm),
                _panelTextField(
                  context,
                  key: const ValueKey('ext-skill-instructions'),
                  controller: _skillInstructions,
                  hint: l10n(
                    context,
                    '给 Agent 的说明',
                    'Instructions for the agent',
                  ),
                  minLines: 2,
                  maxLines: 4,
                ),
                const SizedBox(height: AthenaSpacing.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: _ActionButton(
                    key: const ValueKey('ext-skill-create'),
                    label: l10n(context, '创建 Skill', 'Create skill'),
                    primary: true,
                    onTap: () => unawaited(_createSkill()),
                  ),
                ),
              ],
            ),
          ),
        ];
      case _ExtensionTab.mcp:
        return [
          if (_mcpServers.isEmpty)
            _PanelHint(
              text: l10n(context, '还没有 MCP 服务器', 'No MCP servers yet'),
            ),
          for (final server in _mcpServers)
            Padding(
              padding: const EdgeInsets.only(bottom: AthenaSpacing.sm),
              child: _ExtensionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            server.name,
                            style: AthenaTextStyles.bodyStrong.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          server.enabled ? '已启用' : '已停用',
                          style: AthenaTextStyles.caption.copyWith(
                            color: server.enabled
                                ? colors.success
                                : colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      '${server.command}${server.args.isEmpty ? '' : ' ${server.args.join(' ')}'}',
                      style: caption,
                    ),
                    if (server.env.isNotEmpty)
                      Text(
                        '环境变量：${server.env.keys.join(', ')}',
                        style: caption,
                      ),
                    const SizedBox(height: AthenaSpacing.sm),
                    Wrap(
                      spacing: AthenaSpacing.xs,
                      runSpacing: AthenaSpacing.xs,
                      children: [
                        _ActionButton(
                          key: ValueKey('ext-mcp-toggle-${server.id}'),
                          label: server.enabled
                              ? l10n(context, '停用', 'Disable')
                              : l10n(context, '启用', 'Enable'),
                          primary: !server.enabled,
                          onTap: _busy
                              ? () {}
                              : () => unawaited(
                                  _guard(
                                    () => widget.controller.updateMcpServer(
                                      McpServerUpdateParams(
                                        id: server.id,
                                        enabled: !server.enabled,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        _ActionButton(
                          key: ValueKey('ext-mcp-delete-${server.id}'),
                          label: '删除',
                          onTap: _busy
                              ? () {}
                              : () => unawaited(
                                  _guard(
                                    () => widget.controller.deleteMcpServer(
                                      server.id,
                                    ),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AthenaSpacing.md),
          _PanelSectionTitle(
            title: l10n(context, '添加 MCP 服务器', 'Add MCP server'),
          ),
          const SizedBox(height: AthenaSpacing.xs),
          _PanelBlock(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _panelTextField(
                  context,
                  key: const ValueKey('ext-mcp-name'),
                  controller: _mcpName,
                  hint: l10n(context, '名称', 'Name'),
                ),
                const SizedBox(height: AthenaSpacing.sm),
                _panelTextField(
                  context,
                  key: const ValueKey('ext-mcp-command'),
                  controller: _mcpCommand,
                  hint: l10n(context, '命令（如 npx）', 'Command (e.g. npx)'),
                ),
                const SizedBox(height: AthenaSpacing.sm),
                _panelTextField(
                  context,
                  key: const ValueKey('ext-mcp-args'),
                  controller: _mcpArgs,
                  hint: l10n(
                    context,
                    '参数（空格分隔）',
                    'Arguments (space separated)',
                  ),
                ),
                const SizedBox(height: AthenaSpacing.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: _ActionButton(
                    key: const ValueKey('ext-mcp-create'),
                    label: l10n(context, '添加服务器', 'Add server'),
                    primary: true,
                    onTap: () => unawaited(_createMcp()),
                  ),
                ),
              ],
            ),
          ),
        ];
      case _ExtensionTab.marketplace:
        return [
          Padding(
            padding: const EdgeInsets.only(bottom: AthenaSpacing.sm),
            child: Text(
              l10n(
                context,
                '内置离线目录：插件启用后对所有 Agent 生效，Skills 安装后默认启用。',
                'Built-in catalog: enabled plugins apply to all agents; skills are enabled on install.',
              ),
              style: caption,
            ),
          ),
          for (final item in _marketplace)
            Builder(
              builder: (context) {
                final installed = item.kind == MarketplaceItemKind.plugin
                    ? _plugins.any((plugin) => plugin.id == item.id)
                    : _skills.any((skill) => skill.id == 'skill-${item.id}');
                return Padding(
                  padding: const EdgeInsets.only(bottom: AthenaSpacing.sm),
                  child: _ExtensionCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.name,
                                style: AthenaTextStyles.bodyStrong.copyWith(
                                  color: colors.textPrimary,
                                ),
                              ),
                            ),
                            Text(
                              '${item.kind == MarketplaceItemKind.plugin ? '插件' : 'Skill'} · '
                              'v${item.version}',
                              style: AthenaTextStyles.caption.copyWith(
                                color: colors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AthenaSpacing.xs),
                        Text(item.description, style: caption),
                        if (item.env.isNotEmpty)
                          Text(
                            '环境变量：${item.env.keys.join(', ')}',
                            style: caption,
                          ),
                        const SizedBox(height: AthenaSpacing.sm),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _ActionButton(
                            key: ValueKey('ext-market-install-${item.id}'),
                            label: installed
                                ? l10n(context, '已安装', 'Installed')
                                : l10n(context, '安装', 'Install'),
                            primary: !installed,
                            onTap: _busy || installed
                                ? () {}
                                : () => unawaited(
                                    _guard(() async {
                                      final result = await widget.controller
                                          .installMarketplaceItem(item.id);
                                      _status = '已安装：${result.name}';
                                    }),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
        ];
      case _ExtensionTab.bots:
        return [
          if (_bots.isEmpty)
            _PanelHint(text: l10n(context, '还没有 Bot', 'No bots yet')),
          for (final bot in _bots)
            Padding(
              padding: const EdgeInsets.only(bottom: AthenaSpacing.sm),
              child: _ExtensionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            bot.name,
                            style: AthenaTextStyles.bodyStrong.copyWith(
                              color: colors.textPrimary,
                            ),
                          ),
                        ),
                        Text(
                          bot.enabled ? '已启用' : '已停用',
                          style: AthenaTextStyles.caption.copyWith(
                            color: bot.enabled
                                ? colors.success
                                : colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                    if (bot.role.isNotEmpty) Text(bot.role, style: caption),
                    const SizedBox(height: AthenaSpacing.sm),
                    Wrap(
                      spacing: AthenaSpacing.xs,
                      runSpacing: AthenaSpacing.xs,
                      children: [
                        _ActionButton(
                          key: ValueKey('ext-bot-toggle-${bot.id}'),
                          label: bot.enabled
                              ? l10n(context, '停用', 'Disable')
                              : l10n(context, '启用', 'Enable'),
                          primary: !bot.enabled,
                          onTap: _busy
                              ? () {}
                              : () => unawaited(
                                  _guard(
                                    () => widget.controller.updateBot(
                                      BotUpdateParams(
                                        id: bot.id,
                                        enabled: !bot.enabled,
                                      ),
                                    ),
                                  ),
                                ),
                        ),
                        _ActionButton(
                          key: ValueKey('ext-bot-delete-${bot.id}'),
                          label: '删除',
                          onTap: _busy
                              ? () {}
                              : () => unawaited(
                                  _guard(
                                    () => widget.controller.deleteBot(bot.id),
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          const SizedBox(height: AthenaSpacing.md),
          _PanelSectionTitle(title: l10n(context, '新建 Bot', 'New bot')),
          const SizedBox(height: AthenaSpacing.xs),
          _PanelBlock(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _panelTextField(
                  context,
                  key: const ValueKey('ext-bot-name'),
                  controller: _botName,
                  hint: l10n(context, 'Bot 名称', 'Bot name'),
                ),
                const SizedBox(height: AthenaSpacing.sm),
                _panelTextField(
                  context,
                  key: const ValueKey('ext-bot-role'),
                  controller: _botRole,
                  hint: l10n(context, '职责 / 角色说明', 'Role / responsibilities'),
                  minLines: 2,
                  maxLines: 4,
                ),
                const SizedBox(height: AthenaSpacing.sm),
                Align(
                  alignment: Alignment.centerRight,
                  child: _ActionButton(
                    key: const ValueKey('ext-bot-create'),
                    label: l10n(context, '创建 Bot', 'Create bot'),
                    primary: true,
                    onTap: () => unawaited(_createBot()),
                  ),
                ),
              ],
            ),
          ),
        ];
    }
  }
}

class _ToolsPanel extends StatefulWidget {
  const _ToolsPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_ToolsPanel> createState() => _ToolsPanelState();
}

class _ToolsPanelState extends State<_ToolsPanel> {
  final TextEditingController _url = TextEditingController();
  BrowserPage? _page;
  List<BuiltinToolInfo> _tools = const [];
  List<DeviceInfo> _devices = const [];
  bool _busy = false;
  String? _error;
  String? _status;
  bool _devicesLoaded = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshTools());
    unawaited(_refreshDevices());
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _refreshTools() async {
    try {
      final tools = await widget.controller.listTools();
      if (!mounted) return;
      setState(() => _tools = tools);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = formatPortErrorMessage(error));
    }
  }

  Future<void> _refreshDevices() async {
    try {
      final devices = await widget.controller.listDevices();
      if (!mounted) return;
      setState(() {
        _devices = devices;
        _devicesLoaded = true;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _devicesLoaded = true;
        _error = formatPortErrorMessage(error);
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      setState(() => _busy = false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _busy = false;
      });
    }
  }

  Future<void> _navigate() async {
    final url = _url.text.trim();
    if (url.isEmpty) {
      setState(() => _error = '请输入网址');
      return;
    }
    await _run(() async {
      final page = await widget.controller.browserNavigate(url);
      if (!mounted) return;
      setState(() {
        _page = page;
        _status = null;
      });
    });
  }

  Future<void> _click(String target) async {
    await _run(() async {
      final page = await widget.controller.browserClick(target);
      if (!mounted) return;
      setState(() => _page = page);
    });
  }

  Future<void> _back() async {
    await _run(() async {
      final page = await widget.controller.browserBack();
      if (!mounted) return;
      setState(() => _page = page);
    });
  }

  Future<void> _screenshot() async {
    await _run(() async {
      final result = await widget.controller.computerScreenshot();
      if (!mounted) return;
      setState(() => _status = '截图已保存：${result.path}');
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textSecondary,
    );
    final page = _page;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) _PanelError(text: _error!),
        Expanded(
          child: ListView(
            key: const ValueKey('tools-scroll'),
            padding: const EdgeInsets.all(AthenaSpacing.md),
            children: [
              _PanelSectionTitle(
                title: l10n(context, '内置浏览器', 'Built-in browser'),
              ),
              const SizedBox(height: AthenaSpacing.xs),
              _PanelBlock(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _panelTextField(
                            context,
                            key: const ValueKey('browser-url'),
                            controller: _url,
                            hint: 'https://example.com',
                            onSubmitted: (_) => unawaited(_navigate()),
                          ),
                        ),
                        const SizedBox(width: AthenaSpacing.xs),
                        _ActionButton(
                          key: const ValueKey('browser-go'),
                          label: _busy
                              ? l10n(context, '打开中…', 'Opening…')
                              : l10n(context, '打开', 'Open'),
                          primary: true,
                          onTap: () => unawaited(_navigate()),
                        ),
                      ],
                    ),
                    const SizedBox(height: AthenaSpacing.sm),
                    if (page == null)
                      Text(
                        l10n(
                          context,
                          '输入网址打开页面；Agent 可通过内置 MCP 工具（browser_navigate / browser_click / browser_snapshot）操作浏览器。',
                          'Enter a URL to open a page; agents can drive the browser via built-in MCP tools (browser_navigate / browser_click / browser_snapshot).',
                        ),
                        style: caption,
                      )
                    else ...[
                      Row(
                        children: [
                          Icon(
                            AthenaIcons.publicGlobe,
                            size: AthenaSize.iconSm,
                            color: colors.textTertiary,
                          ),
                          const SizedBox(width: AthenaSpacing.xs2),
                          Expanded(
                            child: Text(
                              page.title,
                              style: AthenaTextStyles.bodyStrong.copyWith(
                                color: colors.textPrimary,
                              ),
                            ),
                          ),
                          if (page.canGoBack)
                            _ActionButton(
                              key: const ValueKey('browser-back'),
                              label: l10n(context, '后退', 'Back'),
                              onTap: () => unawaited(_back()),
                            ),
                        ],
                      ),
                      const SizedBox(height: AthenaSpacing.xs),
                      Text(
                        page.url,
                        style: AthenaTextStyles.codeSmall.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                      const SizedBox(height: AthenaSpacing.sm),
                      Text(
                        page.text,
                        maxLines: 12,
                        overflow: TextOverflow.ellipsis,
                        style: caption,
                      ),
                      if (page.links.isNotEmpty) ...[
                        const SizedBox(height: AthenaSpacing.sm),
                        Wrap(
                          spacing: AthenaSpacing.xs,
                          runSpacing: AthenaSpacing.xs,
                          children: [
                            for (
                              var index = 0;
                              index < page.links.length;
                              index++
                            )
                              _ActionButton(
                                key: ValueKey('browser-link-$index'),
                                label: page.links[index].text,
                                onTap: () =>
                                    unawaited(_click(page.links[index].url)),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AthenaSpacing.md),
              _PanelSectionTitle(title: l10n(context, '工具状态', 'Tool status')),
              const SizedBox(height: AthenaSpacing.xs),
              _PanelBlock(
                padding: const EdgeInsets.symmetric(
                  horizontal: AthenaSpacing.md,
                  vertical: AthenaSpacing.xs,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final tool in _tools)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AthenaSpacing.xs,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(
                                top: AthenaSpacing.xs2,
                              ),
                              child: AthenaStatusDot(
                                color: tool.available
                                    ? colors.statusLive
                                    : colors.danger,
                                size: AthenaSize.statusDot,
                              ),
                            ),
                            const SizedBox(width: AthenaSpacing.sm),
                            Expanded(
                              child: Text(
                                l10n(
                                  context,
                                  '${tool.name}：${tool.available ? '可用' : '不可用'} · ${tool.description}',
                                  '${tool.name}: ${tool.available ? 'available' : 'unavailable'} · ${tool.description}',
                                ),
                                style: caption,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: AthenaSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: _PanelSectionTitle(
                      title: l10n(context, '设备', 'Devices'),
                    ),
                  ),
                  AthenaIconButton(
                    key: const ValueKey('devices-refresh'),
                    icon: AthenaIcons.sync,
                    tooltip: l10n(context, '刷新设备', 'Refresh devices'),
                    size: AthenaSize.controlSm,
                    iconSize: AthenaSize.iconSm,
                    onPressed: () => unawaited(_refreshDevices()),
                  ),
                ],
              ),
              const SizedBox(height: AthenaSpacing.xs),
              _PanelBlock(
                padding: const EdgeInsets.symmetric(
                  horizontal: AthenaSpacing.md,
                  vertical: AthenaSpacing.sm2,
                ),
                child: !_devicesLoaded
                    ? Text(
                        l10n(context, '正在检测设备…', 'Detecting devices…'),
                        style: caption,
                      )
                    : _devices.isEmpty
                    ? Text(
                        l10n(
                          context,
                          '没有检测到 Android 设备或 iOS 模拟器',
                          'No Android devices or iOS simulators detected',
                        ),
                        style: caption,
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final device in _devices)
                            Padding(
                              key: ValueKey('device-${device.id}'),
                              padding: const EdgeInsets.symmetric(
                                vertical: AthenaSpacing.xs,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    AthenaIcons.devices,
                                    size: AthenaSize.iconSm,
                                    color: colors.textTertiary,
                                  ),
                                  const SizedBox(width: AthenaSpacing.xs2),
                                  Expanded(
                                    child: Text(
                                      '${device.name} · ${device.platform} · ${device.state}',
                                      style: caption,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
              ),
              const SizedBox(height: AthenaSpacing.md),
              const _PanelSectionTitle(title: 'Computer use'),
              const SizedBox(height: AthenaSpacing.xs),
              _PanelBlock(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          AthenaIcons.camera,
                          size: AthenaSize.iconSm,
                          color: colors.textTertiary,
                        ),
                        const SizedBox(width: AthenaSpacing.xs2),
                        Expanded(
                          child: Text(
                            l10n(
                              context,
                              '截取当前屏幕并保存为图片，供 Agent 查看。',
                              'Capture the current screen to an image for the agent.',
                            ),
                            style: caption,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AthenaSpacing.sm),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: _ActionButton(
                        key: const ValueKey('computer-screenshot'),
                        label: l10n(context, '截取屏幕', 'Take screenshot'),
                        onTap: () => unawaited(_screenshot()),
                      ),
                    ),
                    if (_status != null) ...[
                      const SizedBox(height: AthenaSpacing.xs),
                      Text(
                        _status!,
                        style: AthenaTextStyles.caption.copyWith(
                          color: colors.success,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _QrPainter extends CustomPainter {
  const _QrPainter({
    required this.image,
    required this.foreground,
    required this.background,
  });

  final QrImage image;
  final Color foreground;
  final Color background;

  @override
  void paint(Canvas canvas, Size size) {
    const quiet = 4;
    final count = image.moduleCount + quiet * 2;
    final cell = size.shortestSide / count;
    canvas.drawRect(Offset.zero & size, Paint()..color = background);
    final paint = Paint()
      ..color = foreground
      ..style = PaintingStyle.fill;
    for (var row = 0; row < image.moduleCount; row++) {
      for (var column = 0; column < image.moduleCount; column++) {
        if (!image.isDark(row, column)) continue;
        canvas.drawRect(
          Rect.fromLTWH(
            (quiet + column) * cell,
            (quiet + row) * cell,
            cell,
            cell,
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrPainter oldDelegate) =>
      oldDelegate.image != image ||
      oldDelegate.foreground != foreground ||
      oldDelegate.background != background;
}

class _RemotePanel extends StatefulWidget {
  const _RemotePanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_RemotePanel> createState() => _RemotePanelState();
}

class _RemotePanelState extends State<_RemotePanel> {
  final TextEditingController _relayUrl = TextEditingController();
  final TextEditingController _relayToken = TextEditingController();
  final TextEditingController _sshName = TextEditingController();
  final TextEditingController _sshHost = TextEditingController();
  final TextEditingController _sshUser = TextEditingController();
  final TextEditingController _sshPort = TextEditingController();
  final TextEditingController _localPort = TextEditingController(text: '4567');
  final TextEditingController _remotePort = TextEditingController(text: '4567');
  final TextEditingController _sshRepo = TextEditingController();
  RemoteStatus? _status;
  List<SshTargetInfo> _targets = const [];
  bool _loading = true;
  bool _busy = false;
  String? _error;
  String? _message;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _relayUrl.dispose();
    _relayToken.dispose();
    _sshName.dispose();
    _sshHost.dispose();
    _sshUser.dispose();
    _sshPort.dispose();
    _localPort.dispose();
    _remotePort.dispose();
    _sshRepo.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final status = await widget.controller.remoteStatus();
      final targets = await widget.controller.listSshTargets();
      if (!mounted) return;
      if (_relayUrl.text.isEmpty && status.relayUrl != null) {
        _relayUrl.text = status.relayUrl!;
      }
      setState(() {
        _status = status;
        _targets = targets;
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (!mounted) return;
      final status = await widget.controller.remoteStatus();
      final targets = await widget.controller.listSshTargets();
      if (!mounted) return;
      setState(() {
        _status = status;
        _targets = targets;
        _busy = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _busy = false;
      });
    }
  }

  Future<void> _createPairing() async {
    _message = null;
    await _run(() async {
      await widget.controller.createRemotePairing();
      _message = '已生成配对二维码，请用手机扫码';
    });
  }

  Future<void> _cancelPairing() async {
    _message = null;
    await _run(() async {
      await widget.controller.cancelRemotePairing();
      _message = '已取消配对';
    });
  }

  Future<void> _applyRelay() async {
    final url = _relayUrl.text.trim();
    final token = _relayToken.text.trim();
    _message = null;
    await _run(() async {
      final status = await widget.controller.configureRemote(
        relayUrl: url.isEmpty ? null : url,
        relayToken: token.isEmpty ? null : token,
      );
      if (url.isEmpty) {
        _message = '已切换为局域网直连';
      } else {
        _message = '已应用中继设置';
        if (status.relayUrl != null) _relayUrl.text = status.relayUrl!;
      }
    });
  }

  Future<void> _createSshTarget() async {
    final name = _sshName.text.trim();
    final host = _sshHost.text.trim();
    if (name.isEmpty || host.isEmpty) {
      setState(() => _error = '请填写远程主机名称与地址');
      return;
    }
    final localPort = int.tryParse(_localPort.text.trim()) ?? 4567;
    final remotePort = int.tryParse(_remotePort.text.trim()) ?? 4567;
    final sshPortText = _sshPort.text.trim();
    final sshPort = sshPortText.isEmpty ? null : int.tryParse(sshPortText);
    _message = null;
    await _run(() async {
      final target = await widget.controller.createSshTarget(
        SshTargetCreateParams(
          name: name,
          host: host,
          user: _sshUser.text.trim().isEmpty ? null : _sshUser.text.trim(),
          sshPort: sshPort,
          localPort: localPort,
          remotePort: remotePort,
          remoteRepoPath: _sshRepo.text.trim().isEmpty
              ? null
              : _sshRepo.text.trim(),
        ),
      );
      _sshName.clear();
      _sshHost.clear();
      _sshUser.clear();
      _sshPort.clear();
      _sshRepo.clear();
      _message = '已添加远程主机：${target.name}';
    });
  }

  Future<void> _testSshTarget(SshTargetInfo target) async {
    _message = null;
    await _run(() async {
      final result = await widget.controller.testSshTarget(target.id);
      _message =
          '${target.name} SSH 测试${result.ok ? '成功' : '失败'}：${result.output}';
    });
  }

  Future<void> _toggleSshTunnel(SshTargetInfo target) async {
    _message = null;
    await _run(() async {
      if (target.tunnelRunning) {
        await widget.controller.closeSshTunnel(target.id);
        _message = '已关闭隧道：${target.name}';
      } else {
        final result = await widget.controller.openSshTunnel(target.id);
        _message =
            '隧道${result.running ? '已开启' : '开启失败'}：${target.name}'
            '（本地 ${result.localPort} → 远端 ${result.remotePort}）';
      }
    });
  }

  Future<void> _deploySshTarget(SshTargetInfo target) async {
    _message = null;
    await _run(() async {
      final result = await widget.controller.deploySshTarget(target.id);
      if (!result.ok) {
        _message = '部署失败：${result.output}';
        return;
      }
      final tunnel = await widget.controller.openSshTunnel(target.id);
      _message =
          '部署成功并${tunnel.running ? '已开启隧道' : '未开启隧道'}'
          '（token ${result.token}）';
    });
  }

  Future<void> _deleteSshTarget(SshTargetInfo target) async {
    _message = null;
    await _run(() async {
      await widget.controller.deleteSshTarget(target.id);
      _message = '已删除远程主机：${target.name}';
    });
  }

  List<Widget> _buildSshSection(BuildContext context, TextStyle caption) {
    final colors = context.colors;
    return [
      const SizedBox(height: AthenaSpacing.md),
      _PanelSectionTitle(title: l10n(context, 'SSH 远程主机', 'SSH remote hosts')),
      const SizedBox(height: AthenaSpacing.xs),
      Text(
        l10n(
          context,
          '通过 ssh -N -L 建立本地端口转发，访问远端 Athena daemon；可先测试 SSH 连通性。',
          'Forward a remote Athena daemon locally over ssh -N -L; test SSH connectivity first if needed.',
        ),
        style: caption,
      ),
      const SizedBox(height: AthenaSpacing.sm),
      if (_targets.isEmpty)
        Padding(
          padding: const EdgeInsets.only(bottom: AthenaSpacing.sm),
          child: Text(
            l10n(context, '还没有远程主机', 'No remote hosts yet'),
            style: caption,
          ),
        )
      else
        for (final target in _targets)
          Container(
            key: ValueKey('ssh-target-${target.id}'),
            margin: const EdgeInsets.only(bottom: AthenaSpacing.sm),
            padding: const EdgeInsets.all(AthenaSpacing.md),
            decoration: BoxDecoration(
              color: colors.bgSurface,
              borderRadius: BorderRadius.circular(AthenaRadius.xxl),
              border: Border.all(
                color: colors.borderSubtle,
                width: AthenaSize.borderWidth,
              ),
              boxShadow: AthenaShadows.card(context),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        target.name,
                        style: AthenaTextStyles.bodyStrong.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    Text(
                      target.tunnelRunning
                          ? l10n(context, '隧道已开启', 'Tunnel on')
                          : l10n(context, '未开启', 'Off'),
                      style: AthenaTextStyles.caption.copyWith(
                        color: target.tunnelRunning
                            ? colors.success
                            : colors.textTertiary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AthenaSpacing.xs),
                Text(
                  l10n(
                    context,
                    '${target.user == null ? '' : '${target.user}@'}${target.host}${target.sshPort == null ? '' : ':${target.sshPort}'} · 本地 ${target.localPort} → 远端 ${target.remotePort}',
                    '${target.user == null ? '' : '${target.user}@'}${target.host}${target.sshPort == null ? '' : ':${target.sshPort}'} · local ${target.localPort} → remote ${target.remotePort}',
                  ),
                  style: caption,
                ),
                if (target.remoteRepoPath != null)
                  Text(
                    l10n(
                      context,
                      '远端仓库：${target.remoteRepoPath}',
                      'Remote repo: ${target.remoteRepoPath}',
                    ),
                    style: caption,
                  ),
                const SizedBox(height: AthenaSpacing.sm),
                Wrap(
                  spacing: AthenaSpacing.xs,
                  runSpacing: AthenaSpacing.xs,
                  children: [
                    _ActionButton(
                      key: ValueKey('ssh-target-test-${target.id}'),
                      label: l10n(context, '测试 SSH', 'Test SSH'),
                      onTap: _busy
                          ? () {}
                          : () => unawaited(_testSshTarget(target)),
                    ),
                    _ActionButton(
                      key: ValueKey('ssh-target-tunnel-${target.id}'),
                      label: target.tunnelRunning
                          ? l10n(context, '关闭隧道', 'Close tunnel')
                          : l10n(context, '打开隧道', 'Open tunnel'),
                      primary: !target.tunnelRunning,
                      onTap: _busy
                          ? () {}
                          : () => unawaited(_toggleSshTunnel(target)),
                    ),
                    _ActionButton(
                      key: ValueKey('ssh-target-deploy-${target.id}'),
                      label: l10n(context, '部署并连接', 'Deploy & connect'),
                      primary: true,
                      onTap: _busy
                          ? () {}
                          : () => unawaited(_deploySshTarget(target)),
                    ),
                    _ActionButton(
                      key: ValueKey('ssh-target-delete-${target.id}'),
                      label: '删除',
                      onTap: _busy
                          ? () {}
                          : () => unawaited(_deleteSshTarget(target)),
                    ),
                  ],
                ),
              ],
            ),
          ),
      _panelTextField(
        context,
        key: const ValueKey('ssh-target-name'),
        controller: _sshName,
        hint: l10n(context, '名称（如 开发机）', 'Name (e.g. dev-box)'),
      ),
      const SizedBox(height: AthenaSpacing.xs),
      _panelTextField(
        context,
        key: const ValueKey('ssh-target-host'),
        controller: _sshHost,
        hint: l10n(context, '主机地址（host 或 IP）', 'Host or IP'),
      ),
      const SizedBox(height: AthenaSpacing.xs),
      _panelTextField(
        context,
        key: const ValueKey('ssh-target-user'),
        controller: _sshUser,
        hint: l10n(context, 'SSH 用户名（可选）', 'SSH user (optional)'),
      ),
      const SizedBox(height: AthenaSpacing.xs),
      _panelTextField(
        context,
        key: const ValueKey('ssh-target-ssh-port'),
        controller: _sshPort,
        hint: l10n(
          context,
          'SSH 端口（可选，默认 22）',
          'SSH port (optional, default 22)',
        ),
      ),
      const SizedBox(height: AthenaSpacing.xs),
      Row(
        children: [
          Expanded(
            child: _panelTextField(
              context,
              key: const ValueKey('ssh-target-local-port'),
              controller: _localPort,
              hint: l10n(context, '本地端口', 'Local port'),
            ),
          ),
          const SizedBox(width: AthenaSpacing.xs),
          Expanded(
            child: _panelTextField(
              context,
              key: const ValueKey('ssh-target-remote-port'),
              controller: _remotePort,
              hint: l10n(context, '远端端口', 'Remote port'),
            ),
          ),
        ],
      ),
      const SizedBox(height: AthenaSpacing.xs),
      _panelTextField(
        context,
        key: const ValueKey('ssh-target-repo'),
        controller: _sshRepo,
        hint: l10n(
          context,
          '远端仓库路径（部署用，可选，默认 ~/.athena/athena）',
          'Remote repo path (for deploy, optional)',
        ),
      ),
      const SizedBox(height: AthenaSpacing.xs),
      Align(
        alignment: Alignment.centerRight,
        child: _ActionButton(
          key: const ValueKey('ssh-target-create'),
          label: l10n(context, '添加远程主机', 'Add remote host'),
          primary: true,
          onTap: () => unawaited(_createSshTarget()),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textSecondary,
    );
    final status = _status;
    final pairing = status?.pairing;
    final qrImage = pairing == null
        ? null
        : QrImage(
            QrCode.fromData(
              data: pairing.url,
              errorCorrectLevel: QrErrorCorrectLevel.M,
            ),
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null) _PanelError(text: _error!),
        Expanded(
          child: ListView(
            key: const ValueKey('remote-scroll'),
            padding: const EdgeInsets.all(AthenaSpacing.md),
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: AthenaIconButton(
                  key: const ValueKey('remote-refresh'),
                  icon: AthenaIcons.sync,
                  tooltip: l10n(context, '刷新', 'Refresh'),
                  size: AthenaSize.controlSm,
                  iconSize: AthenaSize.iconSm,
                  onPressed: () => unawaited(_refresh()),
                ),
              ),
              const SizedBox(height: AthenaSpacing.xs),
              if (_loading && status == null)
                const _PanelHint(text: '正在读取…')
              else if (status != null) ...[
                Container(
                  padding: const EdgeInsets.all(AthenaSpacing.md),
                  decoration: BoxDecoration(
                    color: colors.bgSurface,
                    borderRadius: BorderRadius.circular(AthenaRadius.xxl),
                    border: Border.all(
                      color: colors.borderSubtle,
                      width: AthenaSize.borderWidth,
                    ),
                    boxShadow: AthenaShadows.card(context),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        status.running
                            ? l10n(
                                context,
                                'LAN 远程服务已启动',
                                'LAN remote service running',
                              )
                            : l10n(
                                context,
                                'LAN 远程服务未启动',
                                'LAN remote service stopped',
                              ),
                        style: AthenaTextStyles.bodyStrong.copyWith(
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: AthenaSpacing.xs),
                      if (status.url != null)
                        Text(
                          l10n(
                            context,
                            '地址：${status.url}',
                            'Address: ${status.url}',
                          ),
                          style: caption,
                        ),
                      Text(
                        l10n(
                          context,
                          '已配对连接：${status.pairedConnections}',
                          'Paired connections: ${status.pairedConnections}',
                        ),
                        style: caption,
                      ),
                      Text(
                        status.relayUrl == null
                            ? l10n(context, '模式：局域网直连', 'Mode: direct LAN')
                            : l10n(
                                context,
                                '模式：自建中继（${status.relayUrl}）',
                                'Mode: self-hosted relay (${status.relayUrl})',
                              ),
                        style: caption,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AthenaSpacing.sm),
                if (_message != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: AthenaSpacing.xs),
                    child: Text(
                      _message!,
                      style: AthenaTextStyles.caption.copyWith(
                        color: colors.success,
                      ),
                    ),
                  ),
                _PanelSectionTitle(
                  title: l10n(context, '中继设置', 'Relay settings'),
                ),
                const SizedBox(height: AthenaSpacing.xs),
                Text(
                  l10n(
                    context,
                    '留空地址使用局域网直连；填写自建 relay 地址后配对流量经中继转发。',
                    'Leave empty for direct LAN; set a self-hosted relay URL to forward pairing traffic.',
                  ),
                  style: caption,
                ),
                const SizedBox(height: AthenaSpacing.xs),
                _panelTextField(
                  context,
                  key: const ValueKey('remote-relay-url'),
                  controller: _relayUrl,
                  hint: l10n(
                    context,
                    'relay 地址（如 http://relay-host:4570）',
                    'Relay URL (e.g. http://relay-host:4570)',
                  ),
                ),
                const SizedBox(height: AthenaSpacing.xs),
                _panelTextField(
                  context,
                  key: const ValueKey('remote-relay-token'),
                  controller: _relayToken,
                  hint: l10n(
                    context,
                    'relay token（可选）',
                    'Relay token (optional)',
                  ),
                ),
                const SizedBox(height: AthenaSpacing.xs),
                Align(
                  alignment: Alignment.centerRight,
                  child: _ActionButton(
                    key: const ValueKey('remote-apply-relay'),
                    label: _busy
                        ? l10n(context, '应用中…', 'Applying…')
                        : l10n(context, '应用中继设置', 'Apply relay settings'),
                    primary: true,
                    onTap: () => unawaited(_applyRelay()),
                  ),
                ),
                const SizedBox(height: AthenaSpacing.md),
                if (pairing == null) ...[
                  Text(
                    l10n(
                      context,
                      '生成二维码后，用手机扫码打开远程审批页面；配对二维码 5 分钟内有效且只能使用一次。',
                      'Generate a QR code, then scan it with your phone to open remote approval; the code is valid for 5 minutes and single-use.',
                    ),
                    style: caption,
                  ),
                  const SizedBox(height: AthenaSpacing.sm),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _ActionButton(
                      key: const ValueKey('remote-create-pairing'),
                      label: _busy
                          ? l10n(context, '生成中…', 'Generating…')
                          : l10n(context, '生成配对二维码', 'Generate pairing QR'),
                      primary: true,
                      onTap: () => unawaited(_createPairing()),
                    ),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(AthenaSpacing.md),
                    decoration: BoxDecoration(
                      color: colors.bgSurface,
                      borderRadius: BorderRadius.circular(AthenaRadius.xxl),
                      border: Border.all(
                        color: colors.borderSubtle,
                        width: AthenaSize.borderWidth,
                      ),
                      boxShadow: AthenaShadows.card(context),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PanelSectionTitle(
                          title: l10n(
                            context,
                            '用手机扫码连接',
                            'Scan with your phone',
                          ),
                        ),
                        const SizedBox(height: AthenaSpacing.xs),
                        Text(
                          l10n(
                            context,
                            '二维码包含一次性配对密钥，请勿分享给他人。',
                            'The QR code contains a one-time pairing secret; do not share it.',
                          ),
                          style: caption,
                        ),
                        const SizedBox(height: AthenaSpacing.md),
                        Center(
                          child: SizedBox(
                            width: AthenaSpacing.xxxl * 7,
                            height: AthenaSpacing.xxxl * 7,
                            child: CustomPaint(
                              key: const ValueKey('remote-qr'),
                              painter: _QrPainter(
                                image: qrImage!,
                                foreground: colors.textPrimary,
                                background: colors.bgSurface,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: AthenaSpacing.md),
                        Text(
                          l10n(
                            context,
                            '确认码：${pairing.code}',
                            'Confirmation code: ${pairing.code}',
                          ),
                          style: AthenaTextStyles.title.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: AthenaSpacing.xs),
                        Text(
                          l10n(
                            context,
                            '配对地址：${pairing.url}',
                            'Pairing URL: ${pairing.url}',
                          ),
                          style: AthenaTextStyles.codeSmall.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                        Text(
                          l10n(
                            context,
                            '过期时间：${_formatDateTime(pairing.expiresAt)}',
                            'Expires: ${_formatDateTime(pairing.expiresAt)}',
                          ),
                          style: caption,
                        ),
                        const SizedBox(height: AthenaSpacing.sm),
                        Align(
                          alignment: Alignment.centerRight,
                          child: _ActionButton(
                            key: const ValueKey('remote-cancel-pairing'),
                            label: l10n(context, '取消配对', 'Cancel pairing'),
                            onTap: () => unawaited(_cancelPairing()),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                ..._buildSshSection(context, caption),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// 右侧面板块标题：标题 + 右侧动作。
class _PanelTitle extends StatelessWidget {
  const _PanelTitle({required this.title, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AthenaTextStyles.titleSmall.copyWith(
              color: colors.textPrimary,
              fontSize: 14,
            ),
          ),
        ),
        if (trailing != null) ...[
          const SizedBox(width: AthenaSpacing.sm),
          trailing!,
        ],
      ],
    );
  }
}

/// 右侧面板内的次级分组标题。
class _PanelSectionTitle extends StatelessWidget {
  const _PanelSectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Text(
      title,
      style: AthenaTextStyles.captionStrong.copyWith(
        color: colors.textTertiary,
        letterSpacing: 0.2,
      ),
    );
  }
}

/// 右侧面板里的浅色分组卡片。
class _PanelBlock extends StatelessWidget {
  const _PanelBlock({
    required this.child,
    this.padding = const EdgeInsets.all(AthenaSpacing.md),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: colors.bgSidebar,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
      ),
      child: child,
    );
  }
}

class _PanelHint extends StatelessWidget {
  const _PanelHint({required this.text, this.icon = AthenaIcons.inbox});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AthenaSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: AthenaSize.iconXl, color: colors.textDisabled),
            const SizedBox(height: AthenaSpacing.sm),
            Text(
              text,
              textAlign: TextAlign.center,
              style: AthenaTextStyles.caption.copyWith(
                color: colors.textTertiary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelError extends StatelessWidget {
  const _PanelError({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AthenaSpacing.md,
        vertical: AthenaSpacing.xs,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AthenaSpacing.sm2,
          vertical: AthenaSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: colors.dangerSoft,
          borderRadius: BorderRadius.circular(AthenaRadius.row),
          border: Border.all(
            color: colors.dangerBorder,
            width: AthenaSize.borderWidth,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              AthenaIcons.errorOutline,
              size: AthenaSize.iconSm,
              color: colors.danger,
            ),
            const SizedBox(width: AthenaSpacing.xs2),
            Expanded(
              child: Text(
                text,
                style: AthenaTextStyles.caption.copyWith(color: colors.danger),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PanelRow extends StatelessWidget {
  const _PanelRow({
    super.key,
    required this.label,
    required this.padding,
    this.selected = false,
    this.trailing,
    this.leading,
    required this.onTap,
  });

  final String label;
  final EdgeInsetsGeometry padding;
  final bool selected;
  final String? trailing;
  final Widget? leading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.lg);
    return Padding(
      padding: padding,
      child: AthenaPressable(
        onTap: onTap,
        borderRadius: radius,
        semanticLabel: label,
        builder: (context, state) {
          return AnimatedContainer(
            duration: AthenaMotion.fast,
            curve: AthenaMotion.standard,
            width: double.infinity,
            height: AthenaSize.controlMd,
            padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.sm),
            decoration: BoxDecoration(
              color: selected
                  ? colors.bgSelected
                  : state.active
                  ? colors.bgHover
                  : AthenaColors.transparent,
              borderRadius: radius,
            ),
            child: Row(
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: AthenaSpacing.xs2),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AthenaTextStyles.ui.copyWith(
                      color: colors.textPrimary,
                      fontWeight: selected
                          ? AthenaFontWeight.medium
                          : AthenaFontWeight.normal,
                    ),
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: AthenaSpacing.xs),
                  Text(
                    trailing!,
                    style: AthenaTextStyles.caption.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FilesPanel extends StatefulWidget {
  const _FilesPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_FilesPanel> createState() => _FilesPanelState();
}

class _FilesPanelState extends State<_FilesPanel> {
  final Map<String, List<WorkspaceFile>> _children = {};
  final Set<String> _expanded = {};
  final Set<String> _loadingDirs = {};
  final TextEditingController _editor = TextEditingController();
  String? _openPath;
  bool _dirty = false;
  bool _saving = false;
  bool _loadingFile = false;
  String? _message;
  String? _error;
  bool _noSession = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refreshRoot());
  }

  @override
  void dispose() {
    _editor.dispose();
    super.dispose();
  }

  Future<void> _loadDir(String path) async {
    if (_loadingDirs.contains(path)) return;
    setState(() => _loadingDirs.add(path));
    try {
      final items = await widget.controller.listFiles(path);
      if (!mounted) return;
      setState(() {
        _children[path] = items;
        _loadingDirs.remove(path);
        _error = null;
        _noSession = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingDirs.remove(path);
        _error = formatPortErrorMessage(error);
        _noSession = true;
      });
    }
  }

  Future<void> _refreshRoot() async {
    if (widget.controller.selectedSessionId == null) {
      setState(() => _noSession = true);
      return;
    }
    await _loadDir('');
  }

  Future<void> _refreshTree() async {
    setState(() {
      _children.clear();
      _expanded.clear();
      _error = null;
      _message = null;
    });
    await _loadDir('');
    final open = _openPath;
    if (open != null && mounted) {
      await _openFile(open);
    }
  }

  void _toggleDir(String path) {
    setState(() {
      if (_expanded.contains(path)) {
        _expanded.remove(path);
      } else {
        _expanded.add(path);
      }
    });
    if (!_children.containsKey(path)) unawaited(_loadDir(path));
  }

  Future<void> _openFile(String path) async {
    setState(() {
      _loadingFile = true;
      _error = null;
      _message = null;
    });
    try {
      final result = await widget.controller.readFile(path);
      if (!mounted) return;
      setState(() {
        _openPath = path;
        _editor.text = result.text;
        _dirty = false;
        _loadingFile = false;
        _message = result.truncated ? '文件过大，仅显示前 512 KB' : null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadingFile = false;
        _error = formatPortErrorMessage(error);
      });
    }
  }

  Future<void> _save() async {
    final path = _openPath;
    if (path == null || _saving) return;
    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });
    try {
      await widget.controller.writeFile(path, _editor.text);
      if (!mounted) return;
      setState(() {
        _saving = false;
        _dirty = false;
        _message = '已保存';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = formatPortErrorMessage(error);
      });
    }
  }

  List<Widget> _treeRows(BuildContext context, String parent, int depth) {
    final colors = context.colors;
    final entries = _children[parent] ?? const <WorkspaceFile>[];
    final rows = <Widget>[];
    for (final entry in entries) {
      final indent = EdgeInsets.only(left: AthenaSpacing.xs * (depth + 1));
      if (entry.isDirectory) {
        final expanded = _expanded.contains(entry.path);
        rows.add(
          _PanelRow(
            key: ValueKey('file-dir-${entry.path}'),
            padding: indent,
            leading: Icon(
              expanded ? AthenaIcons.chevronDown : AthenaIcons.chevronRight,
              size: AthenaSize.iconSm,
              color: colors.textTertiary,
            ),
            label: entry.name,
            selected: _openPath?.startsWith('${entry.path}/') ?? false,
            onTap: () => _toggleDir(entry.path),
          ),
        );
        if (expanded) {
          rows.addAll(_treeRows(context, entry.path, depth + 1));
        }
      } else {
        rows.add(
          _PanelRow(
            key: ValueKey('file-${entry.path}'),
            padding: indent,
            leading: Icon(
              AthenaIcons.file,
              size: AthenaSize.iconSm,
              color: colors.textTertiary,
            ),
            label: entry.name,
            selected: _openPath == entry.path,
            onTap: () => unawaited(_openFile(entry.path)),
          ),
        );
      }
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (_noSession && _children.isEmpty && _openPath == null) {
      return _PanelHint(
        text:
            _error ??
            l10n(context, '请先在左侧打开或新建一个会话', 'Open or create a session first'),
      );
    }
    final rows = _treeRows(context, '', 0);
    final loadingRoot = _loadingDirs.contains('');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AthenaSpacing.md,
            AthenaSpacing.xs,
            AthenaSpacing.xs,
            AthenaSpacing.xxs,
          ),
          child: Row(
            children: [
              Icon(
                AthenaIcons.folderOpen,
                size: AthenaSize.iconSm,
                color: colors.textTertiary,
              ),
              const SizedBox(width: AthenaSpacing.xs2),
              Expanded(
                child: Text(
                  l10n(context, '工作区', 'Workspace'),
                  style: AthenaTextStyles.captionStrong.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ),
              AthenaIconButton(
                icon: AthenaIcons.sync,
                tooltip: l10n(context, '刷新文件树', 'Refresh files'),
                size: AthenaSize.controlSm,
                iconSize: AthenaSize.iconSm,
                onPressed: () => unawaited(_refreshTree()),
              ),
            ],
          ),
        ),
        Expanded(
          flex: 2,
          child: rows.isEmpty
              ? _PanelHint(
                  icon: AthenaIcons.folderOpen,
                  text: loadingRoot
                      ? l10n(context, '正在读取…', 'Loading…')
                      : (_error ??
                            l10n(context, '工作区是空的', 'Workspace is empty')),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(
                    AthenaSpacing.sm,
                    AthenaSpacing.none,
                    AthenaSpacing.sm,
                    AthenaSpacing.sm,
                  ),
                  children: rows,
                ),
        ),
        Container(height: AthenaSize.borderWidth, color: colors.borderSubtle),
        Expanded(
          flex: 3,
          child: _openPath == null
              ? _PanelHint(
                  text: _loadingFile
                      ? l10n(context, '正在读取…', 'Loading…')
                      : (_error ??
                            l10n(
                              context,
                              '点击文件查看和编辑',
                              'Select a file to view and edit',
                            )),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        AthenaSpacing.md,
                        AthenaSpacing.sm,
                        AthenaSpacing.md,
                        AthenaSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            AthenaIcons.description,
                            size: AthenaSize.iconSm,
                            color: colors.textTertiary,
                          ),
                          const SizedBox(width: AthenaSpacing.xs2),
                          Expanded(
                            child: Text(
                              _openPath!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AthenaTextStyles.codeSmall.copyWith(
                                color: colors.textSecondary,
                              ),
                            ),
                          ),
                          if (_message != null) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: AthenaSpacing.xs2,
                                vertical: AthenaSpacing.xxs,
                              ),
                              decoration: BoxDecoration(
                                color: _message == '已保存'
                                    ? colors.successSoft
                                    : colors.bgSubtle,
                                borderRadius: BorderRadius.circular(
                                  AthenaRadius.pill,
                                ),
                              ),
                              child: Text(
                                _message!,
                                style: AthenaTextStyles.caption.copyWith(
                                  color: _message == '已保存'
                                      ? colors.success
                                      : colors.textTertiary,
                                ),
                              ),
                            ),
                            const SizedBox(width: AthenaSpacing.xs),
                          ],
                          _ActionButton(
                            label: _saving
                                ? l10n(context, '保存中…', 'Saving…')
                                : (_dirty
                                      ? l10n(context, '保存*', 'Save*')
                                      : l10n(context, '保存', 'Save')),
                            onTap: _saving ? () {} : () => unawaited(_save()),
                          ),
                        ],
                      ),
                    ),
                    if (_error != null) _PanelError(text: _error!),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AthenaSpacing.md,
                          AthenaSpacing.none,
                          AthenaSpacing.md,
                          AthenaSpacing.md,
                        ),
                        child: TextField(
                          key: const ValueKey('files-editor'),
                          controller: _editor,
                          onChanged: (_) {
                            if (!_dirty) setState(() => _dirty = true);
                          },
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: AthenaTextStyles.codeSmall.copyWith(
                            color: colors.textPrimary,
                            height: 1.6,
                          ),
                          cursorColor: colors.focus,
                          decoration: InputDecoration(
                            filled: true,
                            fillColor: colors.bgCodeBlock,
                            contentPadding: const EdgeInsets.all(
                              AthenaSpacing.md,
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AthenaRadius.xxl,
                              ),
                              borderSide: BorderSide(
                                color: colors.borderSubtle,
                                width: AthenaSize.borderWidth,
                              ),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(
                                AthenaRadius.xxl,
                              ),
                              borderSide: BorderSide(
                                color: colors.focus,
                                width: AthenaSize.borderWidthFocus,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _GitPanel extends StatefulWidget {
  const _GitPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_GitPanel> createState() => _GitPanelState();
}

class _GitPanelState extends State<_GitPanel> {
  GitStatusResult? _status;
  PullRequestInfo? _pr;
  bool _loading = true;
  String? _error;
  String? _selectedPath;
  String? _diff;
  bool _loadingDiff = false;

  @override
  void initState() {
    super.initState();
    unawaited(_refresh());
  }

  Future<void> _refresh() async {
    if (widget.controller.selectedSessionId == null) {
      setState(() => _loading = false);
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final status = await widget.controller.gitStatus();
      PullRequestInfo? pr;
      if (status.isRepo) {
        try {
          pr = await widget.controller.gitPullRequest();
        } on Object {
          pr = null;
        }
      }
      if (!mounted) return;
      setState(() {
        _status = status;
        _pr = pr;
        _loading = false;
      });
      final selected = _selectedPath;
      if (selected != null &&
          status.changes.any((change) => change.path == selected)) {
        await _selectChange(selected);
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _loading = false;
      });
    }
  }

  Future<void> _selectChange(String path) async {
    setState(() {
      _selectedPath = path;
      _loadingDiff = true;
      _diff = null;
    });
    try {
      final result = await widget.controller.gitDiff(path: path);
      if (!mounted || _selectedPath != path) return;
      setState(() {
        _diff = result.diff;
        _loadingDiff = false;
      });
    } on Object catch (error) {
      if (!mounted || _selectedPath != path) return;
      setState(() {
        _diff = formatPortErrorMessage(error);
        _loadingDiff = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final caption = AthenaTextStyles.caption.copyWith(
      color: colors.textTertiary,
    );
    if (_loading && _status == null) {
      return _PanelHint(
        text: l10n(context, '正在读取 Git 状态…', 'Reading Git status…'),
      );
    }
    if (widget.controller.selectedSessionId == null) {
      return _PanelHint(
        text: l10n(context, '请先在左侧打开或新建一个会话', 'Open or create a session first'),
      );
    }
    final status = _status;
    if (status == null) {
      return _PanelHint(
        text:
            _error ?? l10n(context, '无法读取 Git 状态', 'Could not read Git status'),
      );
    }
    if (!status.isRepo) {
      return _PanelHint(
        text: l10n(
          context,
          '当前工作目录不是 Git 仓库',
          'Workspace is not a Git repository',
        ),
      );
    }
    final pr = _pr;
    return ListView(
      padding: const EdgeInsets.all(AthenaSpacing.md),
      children: [
        _PanelTitle(
          title: l10n(
            context,
            '分支：${status.branch ?? '（游离 HEAD）'}',
            'Branch: ${status.branch ?? '(detached HEAD)'}',
          ),
          trailing: AthenaIconButton(
            icon: AthenaIcons.sync,
            tooltip: l10n(context, '刷新', 'Refresh'),
            onPressed: () => unawaited(_refresh()),
          ),
        ),
        const SizedBox(height: AthenaSpacing.sm),
        _PanelBlock(
          padding: const EdgeInsets.all(AthenaSpacing.sm2),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                AthenaIcons.gitBranch,
                size: AthenaSize.iconSm,
                color: colors.textTertiary,
              ),
              const SizedBox(width: AthenaSpacing.xs2),
              Expanded(
                child: Text(
                  pr == null
                      ? l10n(context, '没有关联的 PR', 'No linked PR')
                      : 'PR #${pr.number} · ${pr.state} · ${pr.title}\n${pr.url}',
                  style: caption,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AthenaSpacing.md),
        _PanelSectionTitle(
          title: l10n(
            context,
            '改动 (${status.changes.length})',
            'Changes (${status.changes.length})',
          ),
        ),
        if (status.changes.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AthenaSpacing.xs),
            child: Text(
              l10n(context, '工作区干净', 'Working tree clean'),
              style: caption,
            ),
          )
        else
          for (final change in status.changes)
            _PanelRow(
              label: change.path,
              padding: const EdgeInsets.only(top: AthenaSpacing.xs),
              selected: _selectedPath == change.path,
              trailing: change.status.trim(),
              onTap: () => unawaited(_selectChange(change.path)),
            ),
        if (_selectedPath != null) ...[
          const SizedBox(height: AthenaSpacing.sm),
          if (_loadingDiff)
            Text(l10n(context, '正在加载 diff…', 'Loading diff…'), style: caption)
          else if (_diff != null && _diff!.trim().isNotEmpty)
            _UnifiedDiffCard(text: _diff!)
          else
            Text(l10n(context, '没有差异', 'No diff'), style: caption),
        ],
        const SizedBox(height: AthenaSpacing.lg),
        _PanelSectionTitle(title: l10n(context, '最近提交', 'Recent commits')),
        if (status.commits.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AthenaSpacing.xs),
            child: Text(
              l10n(context, '还没有提交', 'No commits yet'),
              style: caption,
            ),
          )
        else
          _PanelBlock(
            padding: const EdgeInsets.symmetric(
              horizontal: AthenaSpacing.md,
              vertical: AthenaSpacing.xs,
            ),
            child: Column(
              children: [
                for (var i = 0; i < status.commits.length; i++) ...[
                  if (i > 0)
                    Container(
                      height: AthenaSize.hairline,
                      color: colors.borderSubtle,
                    ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AthenaSpacing.sm,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(
                            top: AthenaSpacing.xxs,
                          ),
                          child: Icon(
                            AthenaIcons.gitBranch,
                            size: AthenaSize.iconSm,
                            color: colors.textTertiary,
                          ),
                        ),
                        const SizedBox(width: AthenaSpacing.xs2),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                status.commits[i].subject,
                                style: AthenaTextStyles.ui.copyWith(
                                  color: colors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: AthenaSpacing.xxs),
                              Text(
                                '${status.commits[i].author} ${status.commits[i].hash}',
                                style: caption,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _SearchPanel extends StatefulWidget {
  const _SearchPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_SearchPanel> createState() => _SearchPanelState();
}

class _SearchPanelState extends State<_SearchPanel> {
  final TextEditingController _query = TextEditingController();
  List<FileSearchMatch> _matches = const [];
  bool _loading = false;
  bool _searched = false;
  String? _error;

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    final query = _query.text.trim();
    if (query.isEmpty || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final matches = await widget.controller.searchFiles(query);
      if (!mounted) return;
      setState(() {
        _matches = matches;
        _loading = false;
        _searched = true;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _loading = false;
        _searched = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (widget.controller.selectedSessionId == null) {
      return _PanelHint(
        text: l10n(context, '请先在左侧打开或新建一个会话', 'Open or create a session first'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(AthenaSpacing.md),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('search-query'),
                  controller: _query,
                  style: AthenaTextStyles.body.copyWith(
                    color: colors.textPrimary,
                  ),
                  cursorColor: colors.focus,
                  onSubmitted: (_) => unawaited(_search()),
                  decoration: athenaInputDecoration(
                    context,
                    hintText: l10n(
                      context,
                      '搜索工作区文本…',
                      'Search workspace text…',
                    ),
                    prefixIcon: Icon(
                      AthenaIcons.search,
                      size: AthenaSize.iconMd,
                      color: colors.textTertiary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AthenaSpacing.xs),
              _ActionButton(
                key: const ValueKey('search-submit'),
                label: _loading
                    ? l10n(context, '搜索中…', 'Searching…')
                    : l10n(context, '搜索', 'Search'),
                primary: true,
                onTap: () => unawaited(_search()),
              ),
            ],
          ),
        ),
        if (_error != null) _PanelError(text: _error!),
        if (_searched && _matches.isEmpty && _error == null)
          _PanelHint(text: l10n(context, '没有找到匹配内容', 'No matches found'))
        else ...[
          if (_searched)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
              child: Text(
                l10n(
                  context,
                  '${_matches.length} 条结果',
                  '${_matches.length} results',
                ),
                style: AthenaTextStyles.caption.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ),
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(AthenaSpacing.md),
              itemCount: _matches.length,
              itemBuilder: (context, index) {
                final match = _matches[index];
                return Padding(
                  key: ValueKey('search-${match.path}-${match.line}'),
                  padding: const EdgeInsets.only(bottom: AthenaSpacing.sm),
                  child: Container(
                    padding: const EdgeInsets.all(AthenaSpacing.sm),
                    decoration: BoxDecoration(
                      color: colors.bgSurface,
                      borderRadius: BorderRadius.circular(AthenaRadius.xxl),
                      border: Border.all(
                        color: colors.borderSubtle,
                        width: AthenaSize.borderWidth,
                      ),
                      boxShadow: AthenaShadows.card(context),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${match.path}:${match.line}',
                          style: AthenaTextStyles.codeSmall.copyWith(
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: AthenaSpacing.xs),
                        Text(
                          match.text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AthenaTextStyles.codeSmall.copyWith(
                            color: colors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _TerminalPanel extends StatefulWidget {
  const _TerminalPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_TerminalPanel> createState() => _TerminalPanelState();
}

class _TerminalPanelState extends State<_TerminalPanel> {
  final TextEditingController _command = TextEditingController();
  String _output = '';
  bool _running = false;
  String? _error;

  @override
  void dispose() {
    _command.dispose();
    super.dispose();
  }

  Future<void> _run() async {
    final command = _command.text.trim();
    if (command.isEmpty || _running) return;
    _command.clear();
    setState(() {
      _running = true;
      _error = null;
      _output += '\$ $command\n';
    });
    try {
      final result = await widget.controller.runTerminal(command);
      if (!mounted) return;
      setState(() {
        _running = false;
        var next = result.output;
        if (next.isNotEmpty && !next.endsWith('\n')) next = '$next\n';
        _output = '$_output$next[退出码 ${result.exitCode}]\n';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _running = false;
        _error = formatPortErrorMessage(error);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (widget.controller.selectedSessionId == null) {
      return _PanelHint(
        text: l10n(context, '请先在左侧打开或新建一个会话', 'Open or create a session first'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              AthenaSpacing.md,
              AthenaSpacing.none,
              AthenaSpacing.md,
              AthenaSpacing.sm,
            ),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AthenaSpacing.md),
              decoration: BoxDecoration(
                color: colors.bgCodeBlock,
                borderRadius: BorderRadius.circular(AthenaRadius.xxl),
                border: Border.all(
                  color: colors.borderSubtle,
                  width: AthenaSize.borderWidth,
                ),
                boxShadow: AthenaShadows.card(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        AthenaIcons.terminal,
                        size: AthenaSize.iconSm,
                        color: colors.textTertiary,
                      ),
                      const SizedBox(width: AthenaSpacing.xs2),
                      Expanded(
                        child: Text(
                          l10n(context, '命令输出', 'Output'),
                          style: AthenaTextStyles.captionStrong.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      ),
                      AthenaIconButton(
                        icon: AthenaIcons.trash,
                        tooltip: l10n(context, '清空输出', 'Clear output'),
                        size: AthenaSize.controlSm,
                        iconSize: AthenaSize.iconSm,
                        onPressed: _output.isEmpty
                            ? null
                            : () => setState(() {
                                _output = '';
                                _error = null;
                              }),
                      ),
                    ],
                  ),
                  const SizedBox(height: AthenaSpacing.xs),
                  Container(
                    height: AthenaSize.hairline,
                    color: colors.borderSubtle,
                  ),
                  const SizedBox(height: AthenaSpacing.sm),
                  Expanded(
                    child: SingleChildScrollView(
                      child: SelectableText(
                        _output.isEmpty
                            ? l10n(
                                context,
                                '在会话工作目录中执行命令',
                                'Run commands in the session workspace',
                              )
                            : _output,
                        style: AthenaTextStyles.codeSmall.copyWith(
                          color: _output.isEmpty
                              ? colors.textTertiary
                              : colors.textPrimary,
                          height: 1.6,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_error != null) _PanelError(text: _error!),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AthenaSpacing.md,
            AthenaSpacing.none,
            AthenaSpacing.md,
            AthenaSpacing.md,
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('terminal-command'),
                  controller: _command,
                  style: AthenaTextStyles.codeSmall.copyWith(
                    color: colors.textPrimary,
                  ),
                  cursorColor: colors.focus,
                  onSubmitted: (_) => unawaited(_run()),
                  decoration: athenaInputDecoration(
                    context,
                    hintText: l10n(context, '输入命令…', 'Enter a command…'),
                    prefixIcon: Padding(
                      padding: const EdgeInsets.only(
                        left: AthenaSpacing.sm2,
                        right: AthenaSpacing.xs,
                      ),
                      child: Text(
                        '\$',
                        style: AthenaTextStyles.code.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AthenaSpacing.xs),
              _ActionButton(
                key: const ValueKey('terminal-run'),
                label: _running
                    ? l10n(context, '运行中…', 'Running…')
                    : l10n(context, '运行', 'Run'),
                primary: true,
                onTap: () => unawaited(_run()),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AskPanel extends StatefulWidget {
  const _AskPanel({super.key, required this.controller});

  final WorkbenchController controller;

  @override
  State<_AskPanel> createState() => _AskPanelState();
}

class _AskPanelState extends State<_AskPanel> {
  final TextEditingController _question = TextEditingController();
  String? _answer;
  String? _error;
  bool _asking = false;

  @override
  void dispose() {
    _question.dispose();
    super.dispose();
  }

  Future<void> _ask() async {
    final question = _question.text.trim();
    if (question.isEmpty || _asking) return;
    setState(() {
      _asking = true;
      _error = null;
      _answer = null;
    });
    try {
      final result = await widget.controller.sideQuestion(question);
      if (!mounted) return;
      setState(() {
        _answer = result.answer;
        _asking = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = formatPortErrorMessage(error);
        _asking = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    if (widget.controller.selectedSessionId == null) {
      return _PanelHint(
        text: l10n(context, '请先在左侧打开或新建一个会话', 'Open or create a session first'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.all(AthenaSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n(
                  context,
                  '旁路问答不会写入会话线程',
                  'Side questions do not modify the session thread',
                ),
                style: AthenaTextStyles.caption.copyWith(
                  color: colors.textTertiary,
                ),
              ),
              const SizedBox(height: AthenaSpacing.xs),
              TextField(
                key: const ValueKey('ask-question'),
                controller: _question,
                minLines: 2,
                maxLines: 4,
                style: AthenaTextStyles.body.copyWith(
                  color: colors.textPrimary,
                ),
                cursorColor: colors.focus,
                decoration: athenaInputDecoration(
                  context,
                  hintText: l10n(
                    context,
                    '向当前 Agent 提一个问题…',
                    'Ask the current agent a question…',
                  ),
                ),
              ),
              const SizedBox(height: AthenaSpacing.sm),
              Align(
                alignment: Alignment.centerRight,
                child: _ActionButton(
                  key: const ValueKey('ask-submit'),
                  label: _asking
                      ? l10n(context, '思考中…', 'Thinking…')
                      : l10n(context, '提问', 'Ask'),
                  primary: true,
                  onTap: () => unawaited(_ask()),
                ),
              ),
            ],
          ),
        ),
        if (_error != null) _PanelError(text: _error!),
        if (_asking)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
            child: _PanelHint(text: l10n(context, '正在思考…', 'Thinking…')),
          ),
        if (_answer != null)
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AthenaSpacing.md,
                AthenaSpacing.none,
                AthenaSpacing.md,
                AthenaSpacing.md,
              ),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(AthenaSpacing.md),
                decoration: BoxDecoration(
                  color: colors.bgSurface,
                  borderRadius: BorderRadius.circular(AthenaRadius.xxl),
                  border: Border.all(
                    color: colors.borderSubtle,
                    width: AthenaSize.borderWidth,
                  ),
                  boxShadow: AthenaShadows.card(context),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          AthenaIcons.sparkles,
                          size: AthenaSize.iconSm,
                          color: colors.attention,
                        ),
                        const SizedBox(width: AthenaSpacing.xs2),
                        Text(
                          l10n(context, '回答', 'Answer'),
                          style: AthenaTextStyles.captionStrong.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AthenaSpacing.sm),
                    AthenaMarkdown(data: _answer!),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

List<(IconData, String, String)> _starterSuggestions(BuildContext context) => [
  (
    AthenaIcons.menuBook,
    l10n(context, '解释这个项目', 'Explain this project'),
    l10n(
      context,
      '请先浏览当前项目，用简洁的方式解释它的目录结构和主要模块。',
      'Explore this project and briefly explain its structure and main modules.',
    ),
  ),
  (
    AthenaIcons.bug,
    l10n(context, '查找潜在问题', 'Find potential issues'),
    l10n(
      context,
      '请检查当前工作区最近的改动，找出潜在的问题并给出修复建议。',
      'Review the recent changes in this workspace, find potential issues, and suggest fixes.',
    ),
  ),
  (
    AthenaIcons.science,
    l10n(context, '补充测试', 'Write missing tests'),
    l10n(
      context,
      '请为当前项目补充缺失的单元测试，并运行它们确认结果。',
      'Add missing unit tests for this project and run them to verify.',
    ),
  ),
];

class _WelcomeView extends StatelessWidget {
  const _WelcomeView({required this.agentId, required this.onPickSuggestion});

  final String agentId;
  final ValueChanged<String> onPickSuggestion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final suggestions = _starterSuggestions(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AthenaSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: colors.attentionSoft,
                  shape: BoxShape.circle,
                ),
                child: const Center(child: AthenaBrandMark(size: 38)),
              ),
              const SizedBox(height: AthenaSpacing.lg),
              Text(
                l10n(context, '有什么可以帮你的？', 'What can I help you with?'),
                textAlign: TextAlign.center,
                style: AthenaTextStyles.heading.copyWith(
                  color: colors.textPrimary,
                  fontSize: 20,
                ),
              ),
              const SizedBox(height: AthenaSpacing.sm),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AthenaAgentMark(agentId: agentId, size: AthenaSize.iconSm),
                  const SizedBox(width: AthenaSpacing.xs2),
                  Text(
                    agentId,
                    style: AthenaTextStyles.codeSmall.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                  const SizedBox(width: AthenaSpacing.xs2),
                  Text(
                    l10n(context, '· 已就绪', '· Ready'),
                    style: AthenaTextStyles.caption.copyWith(
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AthenaSpacing.xl),
              Wrap(
                spacing: AthenaSpacing.sm,
                runSpacing: AthenaSpacing.sm,
                alignment: WrapAlignment.center,
                children: [
                  for (final (icon, label, prompt) in suggestions)
                    _SuggestionChip(
                      icon: icon,
                      label: label,
                      onTap: () => onPickSuggestion(prompt),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyConversation extends StatelessWidget {
  const _EmptyConversation({required this.onPickSuggestion});

  final ValueChanged<String> onPickSuggestion;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final suggestions = _starterSuggestions(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AthenaSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AthenaBrandMark(size: 44),
              const SizedBox(height: AthenaSpacing.lg),
              Text(
                l10n(context, '还没有会话', 'No sessions yet'),
                style: AthenaTextStyles.title.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: AthenaSpacing.xs2),
              Text(
                l10n(
                  context,
                  '在下方输入内容开始第一次对话，或点击「新建会话」。',
                  'Type below to start your first conversation, or click "New session".',
                ),
                textAlign: TextAlign.center,
                style: AthenaTextStyles.body.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: AthenaSpacing.xl),
              Wrap(
                spacing: AthenaSpacing.sm,
                runSpacing: AthenaSpacing.sm,
                alignment: WrapAlignment.center,
                children: [
                  for (final (icon, label, prompt) in suggestions)
                    _SuggestionChip(
                      icon: icon,
                      label: label,
                      onTap: () => onPickSuggestion(prompt),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SuggestionChip extends StatelessWidget {
  const _SuggestionChip({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.pill);
    return AthenaPressable(
      onTap: onTap,
      borderRadius: radius,
      semanticLabel: label,
      builder: (context, state) {
        return AnimatedContainer(
          duration: AthenaMotion.fast,
          curve: AthenaMotion.standard,
          height: AthenaSize.buttonHeight,
          padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
          decoration: BoxDecoration(
            color: state.active ? colors.bgSelected : colors.bgSubtle,
            borderRadius: radius,
            border: Border.all(
              color: state.active ? colors.borderStrong : colors.borderSubtle,
              width: AthenaSize.borderWidth,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AthenaSize.iconSm, color: colors.iconDefault),
              const SizedBox(width: AthenaSpacing.xs2),
              Text(
                label,
                style: AthenaTextStyles.captionStrong.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Composer extends StatefulWidget {
  const _Composer({
    required this.composer,
    required this.focusNode,
    required this.running,
    required this.onSend,
    required this.onStop,
    required this.agentId,
    required this.projectPath,
    required this.branch,
    required this.contextTokens,
  });

  final TextEditingController composer;
  final FocusNode focusNode;
  final bool running;
  final VoidCallback onSend;
  final VoidCallback onStop;
  final String agentId;
  final String? projectPath;
  final String? branch;
  final int? contextTokens;

  @override
  State<_Composer> createState() => _ComposerState();
}

class _ComposerState extends State<_Composer> {
  bool _hasText = false;
  bool _focused = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _hasText = widget.composer.text.trim().isNotEmpty;
    _focused = widget.focusNode.hasFocus;
    widget.composer.addListener(_onTextChanged);
    widget.focusNode.addListener(_onFocusChanged);
  }

  @override
  void didUpdateWidget(covariant _Composer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.composer != widget.composer) {
      oldWidget.composer.removeListener(_onTextChanged);
      widget.composer.addListener(_onTextChanged);
      _hasText = widget.composer.text.trim().isNotEmpty;
    }
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocusChanged);
      widget.focusNode.addListener(_onFocusChanged);
      _focused = widget.focusNode.hasFocus;
    }
  }

  @override
  void dispose() {
    widget.composer.removeListener(_onTextChanged);
    widget.focusNode.removeListener(_onFocusChanged);
    super.dispose();
  }

  void _onTextChanged() {
    final hasText = widget.composer.text.trim().isNotEmpty;
    if (hasText != _hasText) setState(() => _hasText = hasText);
  }

  void _onFocusChanged() {
    if (widget.focusNode.hasFocus != _focused) {
      setState(() => _focused = widget.focusNode.hasFocus);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final projectName =
        widget.projectPath == null || widget.projectPath!.isEmpty
        ? l10n(context, '临时目录', 'Scratch')
        : widget.projectPath!
              .split(RegExp(r'[/\\]'))
              .where((s) => s.isNotEmpty)
              .toList()
              .last;
    return LayoutBuilder(
      builder: (context, constraints) {
        final side = constraints.maxWidth > AthenaSize.composerMaxWidth
            ? (constraints.maxWidth - AthenaSize.composerMaxWidth) / 2
            : AthenaSpacing.xxl;
        final radius = BorderRadius.circular(AthenaRadius.dialog);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            side,
            AthenaSpacing.xs,
            side,
            AthenaSpacing.md,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              MouseRegion(
                onEnter: (_) => setState(() => _hovered = true),
                onExit: (_) => setState(() => _hovered = false),
                child: AnimatedContainer(
                  duration: AthenaMotion.fast,
                  curve: AthenaMotion.standard,
                  decoration: BoxDecoration(
                    color: colors.composerBg,
                    borderRadius: radius,
                    border: Border.all(
                      color: _focused
                          ? colors.focus.withValues(alpha: 0.55)
                          : _hovered
                          ? colors.borderDefault
                          : colors.composerBorder,
                      width: AthenaSize.borderWidth,
                    ),
                    boxShadow: [
                      ...AthenaShadows.composer(context),
                      if (_focused)
                        BoxShadow(
                          color: colors.focus.withValues(alpha: 0.14),
                          spreadRadius: 3,
                        ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AthenaSpacing.lg,
                          AthenaSpacing.md,
                          AthenaSpacing.lg,
                          AthenaSpacing.xs,
                        ),
                        child: CallbackShortcuts(
                          bindings: {
                            const SingleActivator(LogicalKeyboardKey.enter):
                                widget.onSend,
                            const SingleActivator(
                              LogicalKeyboardKey.numpadEnter,
                            ): widget.onSend,
                          },
                          child: TextField(
                            controller: widget.composer,
                            focusNode: widget.focusNode,
                            minLines: 1,
                            maxLines: 8,
                            style: AthenaTextStyles.prose.copyWith(
                              color: colors.textPrimary,
                            ),
                            cursorColor: colors.focus,
                            cursorWidth: 1.5,
                            decoration: InputDecoration.collapsed(
                              hintText: widget.running
                                  ? l10n(
                                      context,
                                      '排队一条消息 · 回车插话',
                                      'Queue a message · Enter to steer',
                                    )
                                  : l10n(
                                      context,
                                      '给 Agent 发消息…',
                                      'Message the agent…',
                                    ),
                              hintStyle: AthenaTextStyles.prose.copyWith(
                                color: colors.textPlaceholder,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AthenaSpacing.sm,
                          AthenaSpacing.xxs,
                          AthenaSpacing.sm,
                          AthenaSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: AthenaSpacing.xs),
                            _ComposerMeta(
                              icon: AthenaIcons.bot,
                              leading: AthenaAgentMark(
                                agentId: widget.agentId,
                                size: AthenaSize.iconSm,
                              ),
                              label: widget.agentId,
                            ),
                            if (widget.branch != null &&
                                widget.branch!.isNotEmpty) ...[
                              const SizedBox(width: AthenaSpacing.sm),
                              _ComposerMeta(
                                icon: AthenaIcons.gitBranch,
                                label: widget.branch!,
                              ),
                            ],
                            const Spacer(),
                            if (widget.running) ...[
                              if (_hasText) ...[
                                AthenaButton(
                                  label: l10n(context, '插话', 'Steer'),
                                  icon: AthenaIcons.send,
                                  variant: AthenaButtonVariant.secondary,
                                  size: AthenaButtonSize.sm,
                                  onPressed: widget.onSend,
                                ),
                                const SizedBox(width: AthenaSpacing.sm),
                              ],
                              _StopButton(
                                tooltip: l10n(context, '停止', 'Stop'),
                                onTap: widget.onStop,
                              ),
                            ] else
                              AnimatedOpacity(
                                opacity: _hasText ? 1 : 0.55,
                                duration: AthenaMotion.fast,
                                curve: AthenaMotion.standard,
                                child: AthenaButton(
                                  label: l10n(context, '发送', 'Send'),
                                  icon: AthenaIcons.arrowUp,
                                  variant: AthenaButtonVariant.primary,
                                  size: AthenaButtonSize.md,
                                  onPressed: widget.onSend,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: AthenaSpacing.xs2),
              Container(
                height: AthenaSize.controlMd,
                padding: const EdgeInsets.symmetric(
                  horizontal: AthenaSpacing.sm2,
                ),
                decoration: BoxDecoration(
                  color: colors.composerTrayBg,
                  borderRadius: BorderRadius.circular(AthenaRadius.row),
                  border: Border.all(
                    color: colors.composerBorder,
                    width: AthenaSize.hairline,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      AthenaIcons.folder,
                      size: AthenaSize.iconSm,
                      color: colors.textTertiary,
                    ),
                    const SizedBox(width: AthenaSpacing.xs2),
                    Flexible(
                      child: Text(
                        projectName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AthenaTextStyles.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    if (widget.contextTokens != null) ...[
                      const Spacer(),
                      Icon(
                        AthenaIcons.donut,
                        size: AthenaSize.iconSm,
                        color: colors.textTertiary,
                      ),
                      const SizedBox(width: AthenaSpacing.xs2),
                      Text(
                        l10n(
                          context,
                          '上下文 ${_formatTokens(widget.contextTokens!)}',
                          'Context ${_formatTokens(widget.contextTokens!)}',
                        ),
                        style: AthenaTextStyles.numericSmall.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

String _formatTokens(int tokens) {
  if (tokens < 1000) return '$tokens';
  if (tokens < 1000000) return '${(tokens / 1000).toStringAsFixed(1)}k';
  return '${(tokens / 1000000).toStringAsFixed(1)}M';
}

class _ComposerMeta extends StatelessWidget {
  const _ComposerMeta({this.icon, this.leading, required this.label});

  final IconData? icon;
  final Widget? leading;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (leading != null)
          leading!
        else if (icon != null)
          Icon(icon, size: AthenaSize.iconSm, color: colors.textTertiary),
        const SizedBox(width: AthenaSpacing.xs2),
        Text(
          label,
          style: AthenaTextStyles.caption.copyWith(color: colors.textTertiary),
        ),
      ],
    );
  }
}

class _StopButton extends StatelessWidget {
  const _StopButton({required this.tooltip, required this.onTap});

  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Tooltip(
      message: tooltip,
      child: AthenaPressable(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AthenaRadius.pill),
        semanticLabel: tooltip,
        builder: (context, state) {
          return AnimatedContainer(
            duration: AthenaMotion.fast,
            curve: AthenaMotion.standard,
            width: AthenaSize.buttonHeight,
            height: AthenaSize.buttonHeight,
            decoration: BoxDecoration(
              color: state.active
                  ? Color.lerp(colors.stopBg, colors.textSecondary, 0.25)!
                  : colors.stopBg,
              shape: BoxShape.circle,
              boxShadow: AthenaShadows.card(context),
            ),
            child: Center(
              child: Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: colors.stopFg,
                  borderRadius: BorderRadius.circular(AthenaRadius.xs),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _EntryView extends StatelessWidget {
  const _EntryView({
    required this.entry,
    required this.onOpenSession,
    required this.onRespondPermission,
    required this.onRespondQuestions,
  });

  final ThreadEntry entry;
  final ValueChanged<String> onOpenSession;
  final PermissionResponder onRespondPermission;
  final QuestionResponder onRespondQuestions;

  @override
  Widget build(BuildContext context) {
    return switch (entry) {
      UserEntry entry => _UserBubble(entry: entry),
      AgentEntry entry => _AgentMessage(entry: entry),
      ThoughtEntry entry => _ThoughtBlock(entry: entry),
      ToolEntry entry => _ToolCard(
        entry: entry,
        onRespondPermission: onRespondPermission,
        onRespondQuestions: onRespondQuestions,
      ),
      SubagentEntry entry => Align(
        alignment: Alignment.centerLeft,
        child: AthenaButton(
          label: l10n(
            context,
            '打开子会话 ${entry.sessionId}',
            'Open child session ${entry.sessionId}',
          ),
          icon: AthenaIcons.gitBranch,
          variant: AthenaButtonVariant.secondary,
          size: AthenaButtonSize.sm,
          onPressed: () => onOpenSession(entry.sessionId),
        ),
      ),
      PlanEntry entry => _PlanCard(entry: entry),
      NoticeEntry entry => _NoticeCard(entry: entry),
      CompactionEntry() => const _CaptionLine(text: '上下文已压缩'),
      TurnEndEntry entry => _TurnEndLine(entry: entry),
    };
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.entry});

  final UserEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final text = entry.content
        .map(
          (item) => switch (item) {
            TextUserContent(:final text) => text,
            RefUserContent() => '[引用内容]',
          },
        )
        .join('\n');
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth * 0.82;
        return Align(
          alignment: Alignment.centerRight,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: maxWidth > 560 ? 560 : maxWidth,
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AthenaSpacing.md + AthenaSpacing.xxs,
                vertical: AthenaSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: colors.bubbleBg,
                borderRadius: BorderRadius.circular(AthenaRadius.xxl),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (entry.steered == true) ...[
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          AthenaIcons.subdirectoryArrow,
                          size: AthenaSize.iconSm,
                          color: colors.textTertiary,
                        ),
                        const SizedBox(width: AthenaSpacing.xxs),
                        Text(
                          l10n(context, '插话', 'Steered'),
                          style: AthenaTextStyles.caption.copyWith(
                            color: colors.textTertiary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: AthenaSpacing.xs),
                  ],
                  Text(
                    text,
                    style: AthenaTextStyles.prose.copyWith(
                      color: colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _AgentMessage extends StatelessWidget {
  const _AgentMessage({required this.entry});

  final AgentEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final data = entry.streaming ? '${entry.markdown} ▍' : entry.markdown;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AthenaMarkdown(data: data),
        if (entry.streaming)
          Padding(
            padding: const EdgeInsets.only(top: AthenaSpacing.xs),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _TurnDots(color: colors.attentionDot),
                const SizedBox(width: AthenaSpacing.sm),
                Text(
                  l10n(context, '处理中', 'Working'),
                  style: AthenaTextStyles.caption.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ThoughtBlock extends StatefulWidget {
  const _ThoughtBlock({required this.entry});

  final ThoughtEntry entry;

  @override
  State<_ThoughtBlock> createState() => _ThoughtBlockState();
}

class _ThoughtBlockState extends State<_ThoughtBlock> {
  late bool _expanded = widget.entry.streaming;

  @override
  void didUpdateWidget(covariant _ThoughtBlock oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.entry.streaming && !oldWidget.entry.streaming) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final entry = widget.entry;
    final duration = entry.durationMs == null
        ? ''
        : ' · ${(entry.durationMs! / 1000).toStringAsFixed(1)} s';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AthenaPressable(
          onTap: () => setState(() => _expanded = !_expanded),
          borderRadius: BorderRadius.circular(AthenaRadius.lg),
          semanticLabel: '思考',
          builder: (context, state) {
            return Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AthenaSpacing.xs2,
                vertical: AthenaSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: state.active ? colors.bgHover : AthenaColors.transparent,
                borderRadius: BorderRadius.circular(AthenaRadius.lg),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    AthenaIcons.psychology,
                    size: AthenaSize.iconSm,
                    color: colors.textTertiary,
                  ),
                  const SizedBox(width: AthenaSpacing.xs2),
                  Text(
                    '${l10n(context, '思考', 'Thinking')}$duration',
                    style: AthenaTextStyles.captionStrong.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(width: AthenaSpacing.xxs),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: AthenaMotion.fast,
                    curve: AthenaMotion.standard,
                    child: Icon(
                      AthenaIcons.keyboardArrowDown,
                      size: AthenaSize.iconSm,
                      color: colors.textTertiary,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.only(
              top: AthenaSpacing.xs,
              left: AthenaSpacing.md,
            ),
            child: Container(
              padding: const EdgeInsets.only(left: AthenaSpacing.md),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: colors.borderSubtle,
                    width: AthenaSize.borderWidthStrong,
                  ),
                ),
              ),
              child: AthenaMarkdown(
                data: entry.streaming ? '${entry.markdown}…' : entry.markdown,
                baseStyle: AthenaTextStyles.body.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _ToolCard extends StatefulWidget {
  const _ToolCard({
    required this.entry,
    required this.onRespondPermission,
    required this.onRespondQuestions,
  });

  final ToolEntry entry;
  final PermissionResponder onRespondPermission;
  final QuestionResponder onRespondQuestions;

  @override
  State<_ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<_ToolCard> {
  late bool _expanded = widget.entry.permission != null;

  @override
  void didUpdateWidget(covariant _ToolCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.entry.permission != null && oldWidget.entry.permission == null) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final entry = widget.entry;
    final permission = entry.permission;
    final statusColor = _toolStatusColor(context, entry.status);
    final hasDetails =
        entry.rawInput != null && entry.rawInput!.isNotEmpty ||
        permission != null ||
        entry.permissionResult != null ||
        entry.content.isNotEmpty;
    final expanded = permission != null || _expanded;
    return Container(
      decoration: BoxDecoration(
        color: colors.bgSubtle.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: permission != null
              ? colors.attention.withValues(alpha: 0.35)
              : colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AthenaPressable(
            enabled: hasDetails && permission == null,
            onTap: () => setState(() => _expanded = !_expanded),
            semanticLabel: entry.title,
            builder: (context, state) {
              return Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AthenaSpacing.md,
                  vertical: AthenaSpacing.sm2,
                ),
                color: state.active && permission == null
                    ? colors.bgHover
                    : AthenaColors.transparent,
                child: Row(
                  children: [
                    _ToolStatusIcon(status: entry.status),
                    const SizedBox(width: AthenaSpacing.sm),
                    Expanded(
                      child: Text(
                        entry.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AthenaTextStyles.ui.copyWith(
                          color: colors.textPrimary,
                          fontWeight: AthenaFontWeight.medium,
                        ),
                      ),
                    ),
                    const SizedBox(width: AthenaSpacing.sm),
                    Text(
                      toolStatusLabel(entry.status),
                      style: AthenaTextStyles.caption.copyWith(
                        color: statusColor,
                      ),
                    ),
                    if (hasDetails && permission == null) ...[
                      const SizedBox(width: AthenaSpacing.xs2),
                      AnimatedRotation(
                        turns: expanded ? 0.5 : 0,
                        duration: AthenaMotion.fast,
                        curve: AthenaMotion.standard,
                        child: Icon(
                          AthenaIcons.keyboardArrowDown,
                          size: AthenaSize.iconSm,
                          color: colors.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AthenaSpacing.md,
                AthenaSpacing.none,
                AthenaSpacing.md,
                AthenaSpacing.md,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (entry.rawInput != null && entry.rawInput!.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(AthenaSpacing.sm2),
                      decoration: BoxDecoration(
                        color: colors.bgCodeBlock,
                        borderRadius: BorderRadius.circular(AthenaRadius.row),
                      ),
                      child: SelectableText(
                        entry.rawInput!,
                        style: AthenaTextStyles.codeSmall.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                    const SizedBox(height: AthenaSpacing.sm),
                  ],
                  if (permission != null) ...[
                    _ApprovalPanel(
                      entry: entry,
                      permission: permission,
                      onSelect: widget.onRespondPermission,
                      onRespondQuestions: widget.onRespondQuestions,
                    ),
                  ] else if (entry.permissionResult != null) ...[
                    _PermissionResultLine(result: entry.permissionResult!),
                  ],
                  ..._contentWidgets(context, entry),
                ],
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _contentWidgets(BuildContext context, ToolEntry entry) {
    final colors = context.colors;
    final widgets = <Widget>[];
    for (final content in entry.content) {
      switch (content) {
        case MarkdownToolContent(:final markdown):
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(top: AthenaSpacing.sm),
              child: _looksLikeUnifiedDiff(markdown)
                  ? _UnifiedDiffCard(text: markdown)
                  : SelectableText(
                      markdown,
                      style: AthenaTextStyles.codeSmall.copyWith(
                        color: colors.textSecondary,
                        height: 1.55,
                      ),
                    ),
            ),
          );
        case DiffToolContent(:final path, :final oldText, :final newText):
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(top: AthenaSpacing.sm),
              child: _DiffCard(path: path, oldText: oldText, newText: newText),
            ),
          );
        case RefToolContent():
          break;
      }
    }
    return widgets;
  }
}

class _ToolStatusIcon extends StatelessWidget {
  const _ToolStatusIcon({required this.status});

  final ToolStatus status;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return switch (status) {
      ToolStatus.completed => Icon(
        AthenaIcons.checkCircle,
        size: AthenaSize.iconMd,
        color: colors.success,
      ),
      ToolStatus.failed => Icon(
        AthenaIcons.error,
        size: AthenaSize.iconMd,
        color: colors.danger,
      ),
      ToolStatus.cancelled => Icon(
        AthenaIcons.block,
        size: AthenaSize.iconMd,
        color: colors.textTertiary,
      ),
      ToolStatus.pending => Icon(
        AthenaIcons.schedule,
        size: AthenaSize.iconMd,
        color: colors.textTertiary,
      ),
      ToolStatus.inProgress => Icon(
        AthenaIcons.sync,
        size: AthenaSize.iconMd,
        color: colors.accent,
      ),
    };
  }
}

class _ApprovalPanel extends StatelessWidget {
  const _ApprovalPanel({
    required this.entry,
    required this.permission,
    required this.onSelect,
    required this.onRespondQuestions,
  });

  final ToolEntry entry;
  final PendingPermission permission;
  final PermissionResponder onSelect;
  final QuestionResponder onRespondQuestions;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final questions = permission.questions;
    final hasQuestions = questions != null && questions.isNotEmpty;
    final risky =
        !hasQuestions &&
        (permission.risk == PermissionRisk.risky ||
            permission.risk == PermissionRisk.destructive ||
            permission.risky == true ||
            isRiskyCommand(entry.rawInput, title: entry.title));
    return Container(
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.xl),
        border: Border.all(
          color: risky
              ? colors.danger.withValues(alpha: 0.45)
              : colors.borderDefault,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: AthenaShadows.card(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                risky ? AthenaIcons.gppMaybe : AthenaIcons.shield,
                size: AthenaSize.iconMd,
                color: risky ? colors.danger : colors.attention,
              ),
              const SizedBox(width: AthenaSpacing.xs2),
              Expanded(
                child: Text(
                  hasQuestions
                      ? l10n(context, '需要你的回答', 'Your answer is needed')
                      : l10n(context, '需要你的授权', 'Your approval is needed'),
                  style: AthenaTextStyles.bodyStrong.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              if (risky) ...[
                const SizedBox(width: AthenaSpacing.sm),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AthenaSpacing.sm,
                    vertical: AthenaSpacing.xxs,
                  ),
                  decoration: BoxDecoration(
                    color: colors.dangerSoft,
                    borderRadius: BorderRadius.circular(AthenaRadius.pill),
                    border: Border.all(
                      color: colors.dangerBorder,
                      width: AthenaSize.borderWidth,
                    ),
                  ),
                  child: Text(
                    l10n(context, '高风险命令', 'High-risk command'),
                    style: AthenaTextStyles.captionStrong.copyWith(
                      color: colors.danger,
                    ),
                  ),
                ),
              ],
            ],
          ),
          if (permission.reason != null &&
              permission.reason!.trim().isNotEmpty) ...[
            const SizedBox(height: AthenaSpacing.xs),
            Text(
              permission.reason!,
              style: AthenaTextStyles.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
          if (risky) ...[
            const SizedBox(height: AthenaSpacing.xs),
            Text(
              l10n(
                context,
                '检测到高风险操作，请确认后再执行。',
                'High-risk operation detected. Please confirm before running.',
              ),
              style: AthenaTextStyles.caption.copyWith(color: colors.danger),
            ),
          ],
          if (hasQuestions)
            _QuestionForm(
              questions: questions,
              permission: permission,
              onRespondQuestions: onRespondQuestions,
            )
          else if (permission.options.isNotEmpty) ...[
            const SizedBox(height: AthenaSpacing.md),
            Wrap(
              spacing: AthenaSpacing.xs2,
              runSpacing: AthenaSpacing.xs2,
              children: [
                for (final option in permission.options)
                  _PermissionButton(
                    option: option,
                    onTap: () => onSelect(permission.requestId, option.id),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _QuestionForm extends StatefulWidget {
  const _QuestionForm({
    required this.questions,
    required this.permission,
    required this.onRespondQuestions,
  });

  final List<PendingQuestion> questions;
  final PendingPermission permission;
  final QuestionResponder onRespondQuestions;

  @override
  State<_QuestionForm> createState() => _QuestionFormState();
}

class _QuestionFormState extends State<_QuestionForm> {
  late final List<Set<int>> _choices = [
    for (final _ in widget.questions) <int>{},
  ];
  late final List<TextEditingController> _texts = [
    for (final _ in widget.questions) TextEditingController(),
  ];

  @override
  void dispose() {
    for (final controller in _texts) {
      controller.dispose();
    }
    super.dispose();
  }

  void _toggle(int question, int optionIndex, bool multiSelect) {
    setState(() {
      final selected = _choices[question];
      if (multiSelect) {
        if (!selected.add(optionIndex)) selected.remove(optionIndex);
      } else if (selected.contains(optionIndex)) {
        selected.clear();
      } else {
        selected
          ..clear()
          ..add(optionIndex);
      }
    });
  }

  void _submit() {
    final answers = <QuestionAnswer>[];
    for (var index = 0; index < widget.questions.length; index++) {
      final choices = _choices[index].toList()..sort();
      final text = _texts[index].text.trim();
      answers.add(
        QuestionAnswer(
          question: index,
          choices: choices,
          text: text.isEmpty ? null : text,
        ),
      );
    }
    widget.onRespondQuestions(widget.permission.requestId, answers);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < widget.questions.length; index++) ...[
          if (index > 0) const SizedBox(height: AthenaSpacing.md),
          _buildQuestion(context, index, widget.questions[index]),
        ],
        const SizedBox(height: AthenaSpacing.md),
        AthenaButton(
          label: l10n(context, '提交回答', 'Submit answers'),
          icon: AthenaIcons.send,
          variant: AthenaButtonVariant.primary,
          size: AthenaButtonSize.sm,
          onPressed: _submit,
        ),
      ],
    );
  }

  Widget _buildQuestion(
    BuildContext context,
    int index,
    PendingQuestion question,
  ) {
    final colors = context.colors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (question.header.trim().isNotEmpty) ...[
          Text(
            question.header,
            style: AthenaTextStyles.captionStrong.copyWith(
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: AthenaSpacing.xs),
        ],
        Text(
          question.question,
          style: AthenaTextStyles.bodyStrong.copyWith(
            color: colors.textPrimary,
          ),
        ),
        const SizedBox(height: AthenaSpacing.sm),
        for (
          var optionIndex = 0;
          optionIndex < question.options.length;
          optionIndex++
        )
          Padding(
            padding: const EdgeInsets.only(bottom: AthenaSpacing.xs),
            child: _QuestionOptionTile(
              option: question.options[optionIndex],
              selected: _choices[index].contains(optionIndex),
              multiSelect: question.multiSelect,
              onTap: () => _toggle(index, optionIndex, question.multiSelect),
            ),
          ),
        if (question.allowsText) ...[
          const SizedBox(height: AthenaSpacing.xs),
          TextField(
            controller: _texts[index],
            obscureText: question.secret,
            style: AthenaTextStyles.body.copyWith(color: colors.textPrimary),
            cursorColor: colors.focus,
            decoration: athenaInputDecoration(
              context,
              hintText: question.secret
                  ? l10n(context, '输入回答（不会保存）', 'Answer (not stored)')
                  : l10n(context, '输入回答…', 'Type an answer…'),
            ),
          ),
        ],
      ],
    );
  }
}

class _QuestionOptionTile extends StatelessWidget {
  const _QuestionOptionTile({
    required this.option,
    required this.selected,
    required this.multiSelect,
    required this.onTap,
  });

  final QuestionOption option;
  final bool selected;
  final bool multiSelect;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.row);
    return AthenaPressable(
      onTap: onTap,
      borderRadius: radius,
      semanticLabel: option.label,
      builder: (context, state) {
        return AnimatedContainer(
          duration: AthenaMotion.fast,
          curve: AthenaMotion.standard,
          padding: const EdgeInsets.symmetric(
            horizontal: AthenaSpacing.md,
            vertical: AthenaSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: selected
                ? colors.infoSoft
                : state.active
                ? colors.bgHover
                : colors.bgSurface,
            borderRadius: radius,
            border: Border.all(
              color: selected ? colors.focus : colors.borderDefault,
              width: selected
                  ? AthenaSize.borderWidthStrong
                  : AthenaSize.borderWidth,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                multiSelect
                    ? (selected
                          ? AthenaIcons.checkbox
                          : AthenaIcons.checkboxBlank)
                    : (selected
                          ? AthenaIcons.radioChecked
                          : AthenaIcons.radioUnchecked),
                size: AthenaSize.iconMd,
                color: selected ? colors.focus : colors.iconDefault,
              ),
              const SizedBox(width: AthenaSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      option.label,
                      style: AthenaTextStyles.body.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    if (option.description != null &&
                        option.description!.trim().isNotEmpty) ...[
                      const SizedBox(height: AthenaSpacing.xxs),
                      Text(
                        option.description!,
                        style: AthenaTextStyles.caption.copyWith(
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PermissionButton extends StatelessWidget {
  const _PermissionButton({required this.option, required this.onTap});

  final PermissionOption option;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final solid = option.kind == PermissionKind.allowOnce;
    final borderColor = switch (option.kind) {
      PermissionKind.allowOnce || PermissionKind.allowAlways => colors.accent,
      PermissionKind.rejectOnce => colors.borderDefault,
      PermissionKind.rejectAlways => colors.danger,
    };
    final textColor = switch (option.kind) {
      PermissionKind.allowOnce => colors.onFill,
      PermissionKind.allowAlways => colors.accent,
      PermissionKind.rejectOnce => colors.textPrimary,
      PermissionKind.rejectAlways => colors.danger,
    };
    final radius = BorderRadius.circular(AthenaRadius.xl);
    return AthenaPressable(
      onTap: onTap,
      borderRadius: radius,
      semanticLabel: option.name,
      builder: (context, state) {
        final fill = solid
            ? (state.active
                  ? Color.lerp(colors.accent, colors.onFill, 0.10)!
                  : colors.accent)
            : state.active
            ? colors.bgHover
            : colors.bgSurface;
        return AnimatedContainer(
          duration: AthenaMotion.fast,
          curve: AthenaMotion.standard,
          height: AthenaSize.buttonHeight,
          padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: radius,
            border: solid
                ? null
                : Border.all(color: borderColor, width: AthenaSize.borderWidth),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (option.kind == PermissionKind.allowOnce)
                Padding(
                  padding: const EdgeInsets.only(right: AthenaSpacing.xs2),
                  child: Icon(
                    AthenaIcons.check,
                    size: AthenaSize.iconSm,
                    color: textColor,
                  ),
                ),
              Text(
                option.name,
                style: AthenaTextStyles.label.copyWith(color: textColor),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _PermissionResultLine extends StatelessWidget {
  const _PermissionResultLine({required this.result});

  final PermissionResult result;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (text, color, icon) = switch (result) {
      PermissionOptionResult(:final kind)
          when kind == PermissionKind.allowOnce ||
              kind == PermissionKind.allowAlways =>
        (
          l10n(context, '已允许', 'Allowed'),
          colors.success,
          AthenaIcons.checkCircle,
        ),
      PermissionOptionResult() => (
        l10n(context, '已拒绝', 'Denied'),
        colors.danger,
        AthenaIcons.block,
      ),
      PermissionCancelled() => (
        l10n(context, '授权已取消', 'Request cancelled'),
        colors.textTertiary,
        AthenaIcons.cancel,
      ),
      PermissionWithdrawn() => (
        l10n(context, '请求已撤回', 'Request withdrawn'),
        colors.textTertiary,
        AthenaIcons.cancel,
      ),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: AthenaSize.iconSm, color: color),
        const SizedBox(width: AthenaSpacing.xs2),
        Text(text, style: AthenaTextStyles.caption.copyWith(color: color)),
      ],
    );
  }
}

bool _looksLikeUnifiedDiff(String text) =>
    text.contains('\n@@ ') ||
    text.startsWith('@@ ') ||
    text.startsWith('diff ') ||
    text.contains('\ndiff ');

List<String> _splitLines(String text) {
  var normalized = text.replaceAll('\r\n', '\n');
  if (normalized.endsWith('\n')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  if (normalized.isEmpty) return const [];
  final lines = normalized.split('\n');
  if (lines.length <= 200) return lines;
  return [...lines.take(200), '… 还有 ${lines.length - 200} 行'];
}

class _DiffCard extends StatelessWidget {
  const _DiffCard({
    required this.path,
    required this.oldText,
    required this.newText,
  });

  final String path;
  final String? oldText;
  final String newText;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lines = <Widget>[];
    if (oldText != null) {
      for (final line in _splitLines(oldText!)) {
        lines.add(_DiffLine(text: '- $line', background: colors.diffDel));
      }
    }
    for (final line in _splitLines(newText)) {
      lines.add(_DiffLine(text: '+ $line', background: colors.diffAdd));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              AthenaIcons.description,
              size: AthenaSize.iconSm,
              color: colors.textTertiary,
            ),
            const SizedBox(width: AthenaSpacing.xs2),
            Flexible(
              child: Text(
                path,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AthenaTextStyles.codeSmall.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        if (lines.isNotEmpty) ...[
          const SizedBox(height: AthenaSpacing.xs),
          Container(
            decoration: BoxDecoration(
              color: colors.bgCodeBlock,
              borderRadius: BorderRadius.circular(AthenaRadius.row),
              border: Border.all(
                color: colors.borderSubtle,
                width: AthenaSize.hairline,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: lines,
            ),
          ),
        ],
      ],
    );
  }
}

class _UnifiedDiffCard extends StatelessWidget {
  const _UnifiedDiffCard({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lines = <Widget>[];
    for (final line in _splitLines(text)) {
      final Color background;
      Color? foreground;
      if (line.startsWith('@@')) {
        background = colors.bgSubtle;
        foreground = colors.textSecondary;
      } else if (line.startsWith('+') && !line.startsWith('+++')) {
        background = colors.diffAdd;
      } else if (line.startsWith('-') && !line.startsWith('---')) {
        background = colors.diffDel;
      } else if (line.startsWith('diff ') ||
          line.startsWith('index ') ||
          line.startsWith('---') ||
          line.startsWith('+++')) {
        background = AthenaColors.transparent;
        foreground = colors.textTertiary;
      } else {
        background = AthenaColors.transparent;
      }
      lines.add(
        _DiffLine(text: line, background: background, foreground: foreground),
      );
    }
    return Container(
      decoration: BoxDecoration(
        color: colors.bgCodeBlock,
        borderRadius: BorderRadius.circular(AthenaRadius.row),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.hairline,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: lines,
      ),
    );
  }
}

class _DiffLine extends StatelessWidget {
  const _DiffLine({
    required this.text,
    required this.background,
    this.foreground,
  });

  final String text;
  final Color background;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      color: background,
      padding: const EdgeInsets.symmetric(
        horizontal: AthenaSpacing.sm2,
        vertical: AthenaSpacing.xxs,
      ),
      child: Text(
        text,
        softWrap: true,
        style: AthenaTextStyles.codeSmall.copyWith(
          color: foreground ?? colors.textPrimary,
          height: 1.6,
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.entry});

  final PlanEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final done = entry.items
        .where((item) => item.status == PlanStatus.completed)
        .length;
    return Container(
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.xxl),
        border: Border.all(
          color: colors.borderSubtle,
          width: AthenaSize.borderWidth,
        ),
        boxShadow: AthenaShadows.card(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                AthenaIcons.checklist,
                size: AthenaSize.iconMd,
                color: colors.textSecondary,
              ),
              const SizedBox(width: AthenaSpacing.xs2),
              Text(
                l10n(context, '计划', 'Plan'),
                style: AthenaTextStyles.captionStrong.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              const Spacer(),
              Text(
                '$done/${entry.items.length}',
                style: AthenaTextStyles.caption.copyWith(
                  color: colors.textTertiary,
                ),
              ),
            ],
          ),
          for (final item in entry.items)
            Padding(
              padding: const EdgeInsets.only(top: AthenaSpacing.sm),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: AthenaSpacing.xxs),
                    child: Icon(
                      switch (item.status) {
                        PlanStatus.completed => AthenaIcons.checkCircle,
                        PlanStatus.inProgress => AthenaIcons.radioChecked,
                        PlanStatus.pending => AthenaIcons.radioUnchecked,
                      },
                      size: AthenaSize.iconSm,
                      color: switch (item.status) {
                        PlanStatus.completed => colors.success,
                        PlanStatus.inProgress => colors.attention,
                        PlanStatus.pending => colors.textTertiary,
                      },
                    ),
                  ),
                  const SizedBox(width: AthenaSpacing.sm),
                  Expanded(
                    child: Text(
                      item.content,
                      style: AthenaTextStyles.body.copyWith(
                        color: item.status == PlanStatus.completed
                            ? colors.textSecondary
                            : colors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.entry});

  final NoticeEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final (accent, background, border, icon) = switch (entry.severity) {
      NoticeSeverity.error => (
        colors.danger,
        colors.dangerSoft,
        colors.dangerBorder,
        AthenaIcons.errorOutline,
      ),
      NoticeSeverity.warning => (
        colors.warning,
        colors.warningSoft,
        colors.borderSubtle,
        AthenaIcons.warning,
      ),
      NoticeSeverity.info => (
        colors.info,
        colors.infoSoft,
        colors.borderSubtle,
        AthenaIcons.info,
      ),
    };
    return Container(
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(AthenaRadius.xl),
        border: Border.all(color: border, width: AthenaSize.borderWidth),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: AthenaSize.iconMd, color: accent),
          const SizedBox(width: AthenaSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  entry.title,
                  style: AthenaTextStyles.bodyStrong.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                if (entry.description != null) ...[
                  const SizedBox(height: AthenaSpacing.xxs),
                  Text(
                    entry.description!,
                    style: AthenaTextStyles.caption.copyWith(
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CaptionLine extends StatelessWidget {
  const _CaptionLine({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Row(
      children: [
        Expanded(
          child: Container(
            height: AthenaSize.hairline,
            color: colors.borderSubtle,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
          child: Text(
            text,
            style: AthenaTextStyles.caption.copyWith(
              color: colors.textTertiary,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: AthenaSize.hairline,
            color: colors.borderSubtle,
          ),
        ),
      ],
    );
  }
}

class _TurnEndLine extends StatelessWidget {
  const _TurnEndLine({required this.entry});

  final TurnEndEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final label = entry.stopReason == StopReason.cancelled
        ? l10n(context, '已停止', 'Stopped')
        : l10n(context, '回合结束', 'Turn ended');
    final seconds = (entry.durationMs / 1000).toStringAsFixed(1);
    return Row(
      children: [
        Expanded(
          child: Container(
            height: AthenaSize.hairline,
            color: colors.borderSubtle,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
          child: Text(
            '$label · $seconds s',
            style: AthenaTextStyles.numericSmall.copyWith(
              color: colors.textTertiary,
            ),
          ),
        ),
        Expanded(
          child: Container(
            height: AthenaSize.hairline,
            color: colors.borderSubtle,
          ),
        ),
      ],
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AthenaSpacing.xl,
        AthenaSpacing.sm,
        AthenaSpacing.xl,
        AthenaSpacing.none,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AthenaSpacing.md,
          vertical: AthenaSpacing.sm2,
        ),
        decoration: BoxDecoration(
          color: colors.dangerSoft,
          borderRadius: BorderRadius.circular(AthenaRadius.xl),
          border: Border.all(
            color: colors.dangerBorder,
            width: AthenaSize.borderWidth,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              AthenaIcons.errorOutline,
              size: AthenaSize.iconMd,
              color: colors.danger,
            ),
            const SizedBox(width: AthenaSpacing.sm),
            Expanded(
              child: Text(
                text,
                style: AthenaTextStyles.caption.copyWith(color: colors.danger),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    return AthenaButton(
      label: label,
      size: AthenaButtonSize.sm,
      variant: primary
          ? AthenaButtonVariant.primary
          : AthenaButtonVariant.secondary,
      onPressed: onTap,
    );
  }
}

class _StatusView extends StatelessWidget {
  const _StatusView({
    this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
    this.showProgress = true,
  });

  final String? title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool showProgress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return ColoredBox(
      color: colors.bgSidebar,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(AthenaSpacing.xxl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const AthenaBrandMark(size: 44),
              const SizedBox(height: AthenaSpacing.lg),
              if (showProgress) ...[
                const AthenaSpinner(size: 18),
                const SizedBox(height: AthenaSpacing.lg),
              ],
              if (title != null) ...[
                Text(
                  title!,
                  style: AthenaTextStyles.title.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: AthenaSpacing.sm),
              ],
              Text(
                message,
                textAlign: TextAlign.center,
                style: AthenaTextStyles.body.copyWith(
                  color: colors.textSecondary,
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: AthenaSpacing.lg),
                AthenaButton(
                  label: actionLabel!,
                  variant: AthenaButtonVariant.primary,
                  onPressed: onAction,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _AgentChip extends StatelessWidget {
  const _AgentChip({
    super.key,
    this.agentId,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String? agentId;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.pill);
    return AthenaPressable(
      onTap: onTap,
      borderRadius: radius,
      semanticLabel: label,
      builder: (context, state) {
        final background = selected
            ? colors.accent
            : state.active
            ? colors.bgSelected
            : colors.bgSurface;
        return AnimatedContainer(
          duration: AthenaMotion.fast,
          curve: AthenaMotion.standard,
          height: AthenaSize.controlMd,
          padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.sm2),
          decoration: BoxDecoration(
            color: background,
            borderRadius: radius,
            border: selected
                ? null
                : Border.all(
                    color: state.active
                        ? colors.borderStrong
                        : colors.borderDefault,
                    width: AthenaSize.borderWidth,
                  ),
            boxShadow: selected ? AthenaShadows.card(context) : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (agentId != null) ...[
                AthenaAgentMark(
                  agentId: agentId!,
                  size: AthenaSize.iconSm,
                  tint: selected ? colors.onFill : null,
                ),
                const SizedBox(width: AthenaSpacing.xs2),
              ],
              Text(
                label,
                style: AthenaTextStyles.captionStrong.copyWith(
                  color: selected ? colors.onFill : colors.textPrimary,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// 会话状态的中文标签。
String sessionStatusLabel(SessionStatus status) => switch (status) {
  SessionStatus.starting => '启动中',
  SessionStatus.authRequired => '需要登录',
  SessionStatus.ready => '空闲',
  SessionStatus.running => '运行中',
  SessionStatus.awaitingPermission => '等待授权',
  SessionStatus.failed => '失败',
  SessionStatus.closed => '已关闭',
};

/// 工具状态的中文标签。
String toolStatusLabel(ToolStatus status) => switch (status) {
  ToolStatus.pending => '等待中',
  ToolStatus.inProgress => '进行中',
  ToolStatus.completed => '已完成',
  ToolStatus.failed => '失败',
  ToolStatus.cancelled => '已取消',
};

Color _sessionStatusColor(BuildContext context, SessionStatus status) {
  final colors = context.colors;
  return switch (status) {
    SessionStatus.running || SessionStatus.awaitingPermission => colors.accent,
    SessionStatus.failed => colors.danger,
    SessionStatus.ready => colors.textSecondary,
    _ => colors.textTertiary,
  };
}

Color _toolStatusColor(BuildContext context, ToolStatus status) {
  final colors = context.colors;
  return switch (status) {
    ToolStatus.completed => colors.success,
    ToolStatus.failed => colors.danger,
    ToolStatus.cancelled => colors.textTertiary,
    ToolStatus.pending || ToolStatus.inProgress => colors.accent,
  };
}
