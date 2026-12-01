import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';

/// A tool-permission prompt.
///
/// This is not a convenience: `approval/request` is a Host waterfall, so until
/// it is answered the tool call that triggered it does not proceed and the turn
/// stalls. The card therefore sits above the composer, not in a dismissible
/// snackbar, and states plainly what will run.
class ApprovalCard extends StatelessWidget {
  const ApprovalCard({
    super.key,
    required this.approval,
    required this.onDecide,
    required this.onDecline,
    this.locale = 'zh',
    this.position = 1,
    this.total = 1,
  });

  final PendingApproval approval;
  final void Function(ApprovalOutcome outcome) onDecide;
  final VoidCallback onDecline;
  final String locale;

  /// 1-based index of this card in the pending queue.
  final int position;

  /// How many approvals are waiting.
  final int total;

  /// Tallest the reason may grow before it scrolls.
  ///
  /// A long justification must not push the action row off-screen or shift it
  /// between taps: the buttons stay at a fixed offset above the composer so a
  /// thumb (or a test) can find them every time.
  static const double _reasonMaxHeight = 108;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final request = approval.request;
    final reason = request.reasonFor(locale);

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      decoration: BoxDecoration(
        color: theme.colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.tertiary.withValues(alpha: 0.4)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
            child: Row(
              children: [
                Icon(Icons.lock_outline, size: 16, color: theme.colorScheme.onTertiaryContainer),
                const SizedBox(width: 6),
                Text(
                  total > 1 ? '需要授权（$position / $total）' : '需要授权',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onTertiaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  request.toolName,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontFamily: 'monospace',
                    color: theme.colorScheme.onTertiaryContainer,
                  ),
                ),
              ],
            ),
          ),
          if (reason.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: _reasonMaxHeight),
                child: SingleChildScrollView(
                  child: Text(
                    reason,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      color: theme.colorScheme.onTertiaryContainer,
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ),
          if (total > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
              child: Text(
                '答完这个还有 ${total - position} 个',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onTertiaryContainer,
                ),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onDecline,
                  child: const Text('交给其他端'),
                ),
                const SizedBox(width: 4),
                // Reject is the safe default and the one a phone user reaches
                // for when they cannot read the whole command.
                OutlinedButton(
                  onPressed: () => onDecide(ApprovalOutcome.rejected),
                  child: const Text('拒绝'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  onPressed: () => onDecide(ApprovalOutcome.allowedOnce),
                  child: const Text('允许一次'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A structured question from the agent.
///
/// `intent` changes presentation only — the answer encoding is identical either
/// way, so an unknown intent falls back to the generic option list rather than
/// failing.
class QuestionCard extends StatefulWidget {
  const QuestionCard({
    super.key,
    required this.pending,
    required this.onAnswer,
    required this.onDecline,
  });

  final PendingQuestion pending;
  final void Function(List<QuestionAnswer> answers) onAnswer;
  final VoidCallback onDecline;

  @override
  State<QuestionCard> createState() => _QuestionCardState();
}

class _QuestionCardState extends State<QuestionCard> {
  final Map<String, Set<String>> _selected = <String, Set<String>>{};
  final Map<String, TextEditingController> _custom = <String, TextEditingController>{};

  @override
  void dispose() {
    for (final controller in _custom.values) {
      controller.dispose();
    }
    super.dispose();
  }

  Set<String> _selection(String id) => _selected.putIfAbsent(id, () => <String>{});

  TextEditingController _customFor(String id) =>
      _custom.putIfAbsent(id, TextEditingController.new);

  bool get _canSubmit {
    for (final question in widget.pending.question.questions) {
      final hasOption = _selection(question.id).isNotEmpty;
      final hasText = _customFor(question.id).text.trim().isNotEmpty;
      if (!hasOption && !hasText) return false;
    }
    return true;
  }

  void _submit() {
    final answers = <QuestionAnswer>[];
    for (final question in widget.pending.question.questions) {
      final custom = _customFor(question.id).text.trim();
      answers.add(QuestionAnswer(
        id: question.id,
        selected: _selection(question.id).toList(growable: false),
        custom: custom.isEmpty ? null : custom,
      ));
    }
    widget.onAnswer(answers);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final question = widget.pending.question;

    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.help_outline,
                  size: 16, color: theme.colorScheme.onSecondaryContainer),
              const SizedBox(width: 6),
              Text(
                question.timed ? 'Agent 正在等待回答' : 'Agent 提问',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSecondaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          for (final item in question.questions) _buildQuestion(context, item),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton(onPressed: widget.onDecline, child: const Text('交给其他端')),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: _canSubmit ? _submit : null,
                child: const Text('提交'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuestion(BuildContext context, QuestionItem item) {
    final theme = Theme.of(context);
    final selection = _selection(item.id);
    // A plan-review question is a yes/no on a document; showing its options as
    // plain buttons reads better than a checkbox list.
    final isPlanReview = item.intent?.kind == 'plan-review';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (item.header != null && item.header!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 2),
            child: Text(
              item.header!,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        Text(item.question, style: theme.textTheme.bodyMedium),
        if (item.detail != null && item.detail!.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              item.detail!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSecondaryContainer,
              ),
            ),
          ),
        const SizedBox(height: 8),
        if (item.options.isNotEmpty)
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in item.options)
                FilterChip(
                  label: Text(option.label),
                  selected: selection.contains(option.label),
                  onSelected: (on) => setState(() {
                    if (!item.multiSelect) selection.clear();
                    if (on) {
                      selection.add(option.label);
                    } else {
                      selection.remove(option.label);
                    }
                  }),
                ),
            ],
          ),
        if (!isPlanReview && item.options.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: TextField(
              controller: _customFor(item.id),
              minLines: 1,
              maxLines: 4,
              style: const TextStyle(fontSize: 13),
              decoration: const InputDecoration(
                isDense: true,
                border: OutlineInputBorder(),
                hintText: '输入回答',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        const SizedBox(height: 4),
      ],
    );
  }
}
