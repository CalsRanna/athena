import 'dart:async';

import 'package:athena_core/athena_core.dart';
import 'package:athena_desktop/src/workbench_controller.dart';
import 'package:athena_ui/athena_ui.dart';
import 'package:flutter/material.dart';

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
  final TextEditingController _composer = TextEditingController();
  final ScrollController _scroll = ScrollController();
  String _lastSignature = '';

  /// 距底部超过该距离时不再自动跟随新消息。
  static const double _autoScrollThreshold = 80;

  @override
  void initState() {
    super.initState();
    _ownsController = widget.controller == null;
    _controller = widget.controller ?? WorkbenchController();
    _controller.addListener(_onControllerChanged);
    unawaited(_controller.start());
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    if (_ownsController) _controller.dispose();
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    final snapshot = _controller.snapshot;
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

  void _send() {
    final text = _composer.text;
    if (text.trim().isEmpty) return;
    _composer.clear();
    unawaited(_controller.sendPrompt(text));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final state = _controller.connectionState;
        return Scaffold(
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
              composer: _composer,
              scroll: _scroll,
              onSend: _send,
            ),
          },
        );
      },
    );
  }
}

class _ConnectedWorkbench extends StatelessWidget {
  const _ConnectedWorkbench({
    required this.controller,
    required this.composer,
    required this.scroll,
    required this.onSend,
  });

  final WorkbenchController controller;
  final TextEditingController composer;
  final ScrollController scroll;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Sidebar(controller: controller),
        Expanded(
          child: _MainPane(
            controller: controller,
            composer: composer,
            scroll: scroll,
            onSend: onSend,
          ),
        ),
      ],
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.controller});

  final WorkbenchController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final availableAgents = [
      for (final agent in controller.agents)
        if (agent.available) agent,
    ];
    return Container(
      width: AthenaSize.sidebarWidth,
      decoration: BoxDecoration(
        color: colors.bgSidebar,
        border: Border(
          right: BorderSide(
            color: colors.borderSubtle,
            width: AthenaSize.borderWidth,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AthenaSpacing.lg,
              AthenaSpacing.lg,
              AthenaSpacing.lg,
              AthenaSpacing.md,
            ),
            child: Text(
              'Athena',
              style: AthenaTextStyles.title.copyWith(color: colors.textPrimary),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
            child: _ActionButton(
              label: '新建会话',
              primary: true,
              onTap: () => unawaited(controller.createSession()),
            ),
          ),
          if (availableAgents.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AthenaSpacing.md,
                AthenaSpacing.md,
                AthenaSpacing.md,
                AthenaSpacing.xs,
              ),
              child: Text(
                '新会话 Agent',
                style: AthenaTextStyles.caption.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
              child: Wrap(
                spacing: AthenaSpacing.xs,
                runSpacing: AthenaSpacing.xs,
                children: [
                  for (final agent in availableAgents)
                    _AgentChip(
                      label: agent.name,
                      selected: agent.id == controller.selectedAgentId,
                      onTap: () => controller.selectAgent(agent.id),
                    ),
                ],
              ),
            ),
          ],
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AthenaSpacing.md,
              AthenaSpacing.md,
              AthenaSpacing.md,
              AthenaSpacing.xs,
            ),
            child: Text(
              '工作目录',
              style: AthenaTextStyles.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AthenaSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  controller.selectedProjectPath ?? '临时目录（未选择项目）',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AthenaTextStyles.caption.copyWith(
                    color: controller.selectedProjectPath == null
                        ? colors.textTertiary
                        : colors.textPrimary,
                  ),
                ),
                const SizedBox(height: AthenaSpacing.xs),
                Row(
                  children: [
                    Expanded(
                      child: _ActionButton(
                        label: '选择文件夹',
                        onTap: () => unawaited(controller.chooseProject()),
                      ),
                    ),
                    if (controller.selectedProjectPath != null) ...[
                      const SizedBox(width: AthenaSpacing.xs),
                      _ActionButton(
                        label: '清除',
                        onTap: controller.clearProject,
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AthenaSpacing.md),
          Expanded(
            child: controller.sessions.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(AthenaSpacing.lg),
                    child: Text(
                      '还没有会话',
                      style: AthenaTextStyles.caption.copyWith(
                        color: colors.textTertiary,
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AthenaSpacing.sm,
                    ),
                    itemCount: controller.sessions.length,
                    itemBuilder: (context, index) {
                      final summary = controller.sessions[index];
                      return _SessionRow(
                        summary: summary,
                        selected: summary.id == controller.selectedSessionId,
                        onTap: () =>
                            unawaited(controller.selectSession(summary.id)),
                      );
                    },
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(AthenaSpacing.lg),
            child: Text(
              '已连接 daemon',
              style: AthenaTextStyles.caption.copyWith(color: colors.success),
            ),
          ),
        ],
      ),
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
    final radius = BorderRadius.circular(AthenaRadius.lg);
    return Padding(
      padding: const EdgeInsets.only(bottom: AthenaSpacing.xs),
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(
            horizontal: AthenaSpacing.md,
            vertical: AthenaSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: selected ? colors.bgSelected : null,
            borderRadius: radius,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                summary.title ?? '新会话',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AthenaTextStyles.body.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: AthenaSpacing.xs),
              Text(
                sessionStatusLabel(summary.status),
                style: AthenaTextStyles.caption.copyWith(
                  color: _sessionStatusColor(context, summary.status),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MainPane extends StatelessWidget {
  const _MainPane({
    required this.controller,
    required this.composer,
    required this.scroll,
    required this.onSend,
  });

  final WorkbenchController controller;
  final TextEditingController composer;
  final ScrollController scroll;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final snapshot = controller.snapshot;
    final title = snapshot?.session.title ?? '未选择会话';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AthenaSpacing.xl,
            vertical: AthenaSpacing.md,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: colors.borderSubtle,
                width: AthenaSize.borderWidth,
              ),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AthenaTextStyles.title.copyWith(
                        color: colors.textPrimary,
                      ),
                    ),
                    if (snapshot != null) ...[
                      const SizedBox(height: AthenaSpacing.xs),
                      Text(
                        snapshot.session.projectPath,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AthenaTextStyles.caption.copyWith(
                          color: colors.textTertiary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (snapshot != null) ...[
                Text(
                  sessionStatusLabel(snapshot.session.status),
                  style: AthenaTextStyles.caption.copyWith(
                    color: _sessionStatusColor(
                      context,
                      snapshot.session.status,
                    ),
                  ),
                ),
                const SizedBox(width: AthenaSpacing.sm),
                Text(
                  snapshot.session.agentId,
                  style: AthenaTextStyles.caption.copyWith(
                    color: colors.textTertiary,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (controller.actionError != null)
          _ErrorBanner(text: controller.actionError!),
        if (snapshot != null && snapshot.session.error != null)
          _ErrorBanner(text: 'Agent 启动失败：${snapshot.session.error!.message}'),
        Expanded(
          child: snapshot == null
              ? const _EmptyConversation()
              : ListView.builder(
                  controller: scroll,
                  padding: const EdgeInsets.all(AthenaSpacing.xl),
                  itemCount: snapshot.entries.length,
                  itemBuilder: (context, index) {
                    final entry = snapshot.entries[index];
                    return Padding(
                      key: ValueKey(entry.id),
                      padding: const EdgeInsets.only(bottom: AthenaSpacing.lg),
                      child: _EntryView(entry: entry),
                    );
                  },
                ),
        ),
        _Composer(controller: controller, composer: composer, onSend: onSend),
      ],
    );
  }
}

class _EmptyConversation extends StatelessWidget {
  const _EmptyConversation();

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AthenaSpacing.xxl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '还没有会话',
                style: AthenaTextStyles.title.copyWith(
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: AthenaSpacing.sm),
              Text(
                '在下方输入内容开始第一次对话，或点击「新建会话」。',
                textAlign: TextAlign.center,
                style: AthenaTextStyles.body.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.composer,
    required this.onSend,
  });

  final WorkbenchController controller;
  final TextEditingController composer;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final running = controller.isTurnRunning;
    final radius = BorderRadius.circular(AthenaRadius.lg);
    return Container(
      padding: const EdgeInsets.all(AthenaSpacing.lg),
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(
            color: colors.borderSubtle,
            width: AthenaSize.borderWidth,
          ),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: composer,
              style: AthenaTextStyles.body.copyWith(color: colors.textPrimary),
              cursorColor: colors.accent,
              minLines: 1,
              maxLines: 5,
              decoration: InputDecoration(
                hintText: running ? '回合进行中，可先停止…' : '给 Agent 发消息…',
                hintStyle: AthenaTextStyles.body.copyWith(
                  color: colors.textPlaceholder,
                ),
                filled: true,
                fillColor: colors.bgSurface,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AthenaSpacing.md,
                  vertical: AthenaSpacing.sm,
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: radius,
                  borderSide: BorderSide(
                    color: colors.borderDefault,
                    width: AthenaSize.borderWidth,
                  ),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: radius,
                  borderSide: BorderSide(
                    color: colors.controlOn,
                    width: AthenaSize.borderWidthFocus,
                  ),
                ),
              ),
              onSubmitted: (_) {
                if (!running) onSend();
              },
            ),
          ),
          const SizedBox(width: AthenaSpacing.sm),
          _ActionButton(
            label: running ? '停止' : '发送',
            primary: !running,
            onTap: running ? () => unawaited(controller.cancelTurn()) : onSend,
          ),
        ],
      ),
    );
  }
}

class _EntryView extends StatelessWidget {
  const _EntryView({required this.entry});

  final ThreadEntry entry;

  @override
  Widget build(BuildContext context) {
    return switch (entry) {
      UserEntry entry => _UserBubble(entry: entry),
      AgentEntry entry => _AgentMessage(entry: entry),
      ThoughtEntry entry => _ThoughtBlock(entry: entry),
      ToolEntry entry => _ToolCard(entry: entry),
      SubagentEntry entry => _CaptionLine(text: '子会话：${entry.sessionId}'),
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
    return Align(
      alignment: Alignment.centerRight,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AthenaSpacing.md,
            vertical: AthenaSpacing.sm,
          ),
          decoration: BoxDecoration(
            color: colors.bgSubtle,
            borderRadius: BorderRadius.circular(AthenaRadius.lg),
          ),
          child: Text(
            text,
            style: AthenaTextStyles.body.copyWith(color: colors.textPrimary),
          ),
        ),
      ),
    );
  }
}

class _AgentMessage extends StatelessWidget {
  const _AgentMessage({required this.entry});

  final AgentEntry entry;

  @override
  Widget build(BuildContext context) {
    final data = entry.streaming ? '${entry.markdown}▍' : entry.markdown;
    return AthenaMarkdown(data: data);
  }
}

class _ThoughtBlock extends StatelessWidget {
  const _ThoughtBlock({required this.entry});

  final ThoughtEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final label = entry.durationMs == null
        ? '思考'
        : '思考 · ${entry.durationMs} ms';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AthenaTextStyles.caption.copyWith(color: colors.textTertiary),
        ),
        const SizedBox(height: AthenaSpacing.xs),
        AthenaMarkdown(
          data: entry.streaming ? '${entry.markdown}…' : entry.markdown,
          baseStyle: AthenaTextStyles.body.copyWith(color: colors.textTertiary),
        ),
      ],
    );
  }
}

class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.entry});

  final ToolEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.lg),
        border: Border.all(
          color: colors.borderDefault,
          width: AthenaSize.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AthenaTextStyles.bodyStrong.copyWith(
                    color: colors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(width: AthenaSpacing.sm),
              Text(
                toolStatusLabel(entry.status),
                style: AthenaTextStyles.caption.copyWith(
                  color: _toolStatusColor(context, entry.status),
                ),
              ),
            ],
          ),
          if (entry.rawInput != null && entry.rawInput!.isNotEmpty) ...[
            const SizedBox(height: AthenaSpacing.sm),
            Text(
              entry.rawInput!,
              style: AthenaTextStyles.codeSmall.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
          ..._contentWidgets(context, entry),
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
              child: Text(
                markdown,
                style: AthenaTextStyles.codeSmall.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          );
        case DiffToolContent(:final path):
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(top: AthenaSpacing.sm),
              child: Text(
                path,
                style: AthenaTextStyles.codeSmall.copyWith(
                  color: colors.textSecondary,
                ),
              ),
            ),
          );
        case RefToolContent():
          break;
      }
    }
    return widgets;
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({required this.entry});

  final PlanEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.lg),
        border: Border.all(
          color: colors.borderDefault,
          width: AthenaSize.borderWidth,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '计划',
            style: AthenaTextStyles.label.copyWith(color: colors.textSecondary),
          ),
          for (final item in entry.items)
            Padding(
              padding: const EdgeInsets.only(top: AthenaSpacing.xs),
              child: Text(
                '${_planBullet(item.status)} ${item.content}',
                style: AthenaTextStyles.body.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _planBullet(PlanStatus status) => switch (status) {
    PlanStatus.completed => '✓',
    PlanStatus.inProgress => '◐',
    PlanStatus.pending => '○',
  };
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({required this.entry});

  final NoticeEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final accent = switch (entry.severity) {
      NoticeSeverity.error => colors.danger,
      NoticeSeverity.warning => colors.warning,
      NoticeSeverity.info => colors.borderDefault,
    };
    return Container(
      padding: const EdgeInsets.all(AthenaSpacing.md),
      decoration: BoxDecoration(
        color: colors.bgSurface,
        borderRadius: BorderRadius.circular(AthenaRadius.lg),
        border: Border.all(color: accent, width: AthenaSize.borderWidth),
      ),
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
            const SizedBox(height: AthenaSpacing.xs),
            Text(
              entry.description!,
              style: AthenaTextStyles.caption.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ],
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
    return Text(
      text,
      style: AthenaTextStyles.caption.copyWith(color: colors.textTertiary),
    );
  }
}

class _TurnEndLine extends StatelessWidget {
  const _TurnEndLine({required this.entry});

  final TurnEndEntry entry;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final label = entry.stopReason == StopReason.cancelled ? '已停止' : '回合结束';
    final seconds = (entry.durationMs / 1000).toStringAsFixed(1);
    return Center(
      child: Text(
        '$label · $seconds s',
        style: AthenaTextStyles.caption.copyWith(color: colors.textTertiary),
      ),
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
        AthenaSpacing.md,
        AthenaSpacing.xl,
        AthenaSpacing.none,
      ),
      child: Container(
        padding: const EdgeInsets.all(AthenaSpacing.md),
        decoration: BoxDecoration(
          color: colors.bgSurface,
          borderRadius: BorderRadius.circular(AthenaRadius.lg),
          border: Border.all(
            color: colors.danger,
            width: AthenaSize.borderWidth,
          ),
        ),
        child: Text(
          text,
          style: AthenaTextStyles.caption.copyWith(color: colors.danger),
        ),
      ),
    );
  }
}

class _AgentChip extends StatelessWidget {
  const _AgentChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.pill);
    return Material(
      color: selected ? colors.accent : colors.bgSurface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AthenaSpacing.sm,
            vertical: AthenaSpacing.xs,
          ),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: selected
                ? null
                : Border.all(
                    color: colors.borderDefault,
                    width: AthenaSize.borderWidth,
                  ),
          ),
          child: Text(
            label,
            style: AthenaTextStyles.caption.copyWith(
              color: selected ? colors.onFill : colors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.label,
    required this.onTap,
    this.primary = false,
  });

  final String label;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final radius = BorderRadius.circular(AthenaRadius.lg);
    return Material(
      color: primary ? colors.accent : colors.bgSurface,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AthenaSpacing.md,
            vertical: AthenaSpacing.sm,
          ),
          decoration: BoxDecoration(
            borderRadius: radius,
            border: primary
                ? null
                : Border.all(
                    color: colors.borderDefault,
                    width: AthenaSize.borderWidth,
                  ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AthenaTextStyles.label.copyWith(
              color: primary ? colors.onFill : colors.textPrimary,
            ),
          ),
        ),
      ),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AthenaSpacing.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (showProgress) ...[
              const SizedBox(
                width: AthenaSize.iconXl,
                height: AthenaSize.iconXl,
                child: CircularProgressIndicator(),
              ),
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
              _ActionButton(
                label: actionLabel!,
                primary: true,
                onTap: onAction!,
              ),
            ],
          ],
        ),
      ),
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
