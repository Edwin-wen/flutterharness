import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';

import 'markdown_body.dart';

/// One tool invocation, collapsed by default.
///
/// The card answers three questions in one line — what ran, did it work, and
/// can I see the output — because on a phone the user scans a transcript for
/// failures far more often than reads it top to bottom.
class ToolCard extends StatefulWidget {
  const ToolCard({super.key, required this.call});

  final ToolCallBlock call;

  @override
  State<ToolCard> createState() => _ToolCardState();
}

class _ToolCardState extends State<ToolCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final call = widget.call;
    final result = call.result;
    final failed = call.isError;
    final pending = result == null;

    final accent = failed
        ? theme.colorScheme.error
        : pending
            ? theme.colorScheme.tertiary
            : theme.colorScheme.primary;

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: theme.colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    _StatusDot(color: accent, spinning: pending),
                    const SizedBox(width: 8),
                    Text(
                      call.name,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        call.summary,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    Icon(
                      _expanded ? Icons.expand_less : Icons.expand_more,
                      size: 18,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
                if (_expanded) ...[
                  const SizedBox(height: 10),
                  _Labelled(
                    label: '参数',
                    child: Text(
                      _prettyArguments(call),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                  if (result != null) ...[
                    const SizedBox(height: 10),
                    _Labelled(
                      label: failed ? '错误' : '输出',
                      child: result.output.trim().isEmpty
                          ? Text(
                              '（无输出）',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            )
                          : ConstrainedBox(
                              constraints: const BoxConstraints(maxHeight: 320),
                              child: SingleChildScrollView(
                                child: failed
                                    ? Text(
                                        result.output,
                                        style: TextStyle(
                                          fontFamily: 'monospace',
                                          fontSize: 12,
                                          height: 1.4,
                                          color: theme.colorScheme.error,
                                        ),
                                      )
                                    : MarkdownBody(result.output, compact: true),
                              ),
                            ),
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '执行中…',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Prefer the human `description` the model wrote, then the raw JSON.
  String _prettyArguments(ToolCallBlock call) {
    final decoded = call.decodeArguments();
    if (decoded.isEmpty) return call.arguments.isEmpty ? '{}' : call.arguments;
    final description = decoded['description'];
    final buffer = StringBuffer();
    if (description is String && description.isNotEmpty) {
      buffer.writeln(description);
      buffer.writeln();
    }
    for (final entry in decoded.entries) {
      if (entry.key == 'description') continue;
      final value = entry.value;
      final text = value is String ? value : '$value';
      buffer.writeln('${entry.key}: $text');
    }
    return buffer.toString().trimRight();
  }
}

class _StatusDot extends StatelessWidget {
  const _StatusDot({required this.color, required this.spinning});

  final Color color;
  final bool spinning;

  @override
  Widget build(BuildContext context) {
    if (!spinning) {
      return Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      );
    }
    return SizedBox(
      width: 10,
      height: 10,
      child: CircularProgressIndicator(strokeWidth: 1.6, color: color),
    );
  }
}

class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 2),
        child,
      ],
    );
  }
}

/// A plain notice: a failed attempt, a turn error, or something unsupported.
class NoticeCard extends StatelessWidget {
  const NoticeCard({super.key, required this.notice});

  final NoticeEntry notice;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final failed = notice.isError;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: failed
              ? theme.colorScheme.errorContainer
              : theme.colorScheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              failed ? Icons.error_outline : Icons.info_outline,
              size: 16,
              color: failed
                  ? theme.colorScheme.onErrorContainer
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                notice.text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: failed
                      ? theme.colorScheme.onErrorContainer
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
