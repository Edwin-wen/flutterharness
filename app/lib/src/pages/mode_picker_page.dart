import 'package:flutter/material.dart';

/// Choose how to talk to a model.
///
/// The two modes are not equivalent, so the choice is stated in terms of what the
/// user gets rather than as two endpoints: one runs an agent, the other is a chat.
class ModePickerPage extends StatelessWidget {
  const ModePickerPage({
    super.key,
    required this.onHarness,
    required this.onDirect,
  });

  final VoidCallback onHarness;
  final VoidCallback onDirect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const SizedBox(height: 32),
            Icon(Icons.terminal_rounded, size: 44, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text('Harness', textAlign: TextAlign.center, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 6),
            Text(
              '选择怎么连',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 32),
            _ModeCard(
              title: '连接 Harness Host',
              subtitle: '完整 agent：工具执行、沙箱审批、会话日志、子 agent',
              icon: Icons.dns_outlined,
              highlight: true,
              onTap: onHarness,
            ),
            const SizedBox(height: 12),
            _ModeCard(
              title: '直连模型 API',
              subtitle: '只有对话：填 URL 和 key，没有工具与文件访问',
              icon: Icons.cloud_outlined,
              onTap: onDirect,
            ),
          ],
        ),
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.onTap,
    this.highlight = false,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: highlight
          ? theme.colorScheme.primaryContainer
          : theme.colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(
                icon,
                color: highlight
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: highlight ? theme.colorScheme.onPrimaryContainer : null,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: highlight
                            ? theme.colorScheme.onPrimaryContainer
                            : theme.colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: highlight
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
