import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import 'conversation_page.dart';

/// The session list: the app's home once paired.
class SessionsPage extends StatelessWidget {
  const SessionsPage({super.key, required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: app,
      builder: (context, _) {
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(
            title: const Text('Harness'),
            actions: [
              _ConnectionDot(state: app.connection),
              IconButton(
                tooltip: '刷新',
                icon: const Icon(Icons.refresh),
                onPressed: app.loadingSessions ? null : app.refreshSessions,
              ),
              PopupMenuButton<String>(
                tooltip: '更多',
                onSelected: (value) {
                  if (value == 'forget') _confirmForget(context);
                },
                itemBuilder: (context) => [
                  PopupMenuItem(
                    enabled: false,
                    child: Text(
                      '凭据存储：${app.storageProtection}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                  const PopupMenuDivider(),
                  const PopupMenuItem(
                    value: 'forget',
                    child: Text('忘记此 Host'),
                  ),
                ],
              ),
              const SizedBox(width: 4),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: app.isConnected ? () => _newConversation(context) : null,
            icon: const Icon(Icons.add_comment_outlined),
            label: const Text('新会话'),
          ),
          body: Column(
            children: [
              if (app.error != null) _ErrorBanner(message: app.error!),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: app.refreshSessions,
                  child: _buildList(context, theme),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildList(BuildContext context, ThemeData theme) {
    if (app.loadingSessions && app.sessions.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (app.sessions.isEmpty) {
      return ListView(
        // Keeps pull-to-refresh working on an empty list.
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          const SizedBox(height: 96),
          Icon(Icons.forum_outlined,
              size: 48, color: theme.colorScheme.outlineVariant),
          const SizedBox(height: 12),
          Center(
            child: Text(
              app.isConnected ? '还没有会话' : '尚未连接 Host',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          if (!app.isConnected) ...[
            const SizedBox(height: 12),
            Center(
              child: OutlinedButton(
                onPressed: () => _showPairing(context),
                child: const Text('重新配对'),
              ),
            ),
          ],
        ],
      );
    }

    final conversations = app.sessions.where((s) => !s.isSubagent).toList();
    final subagents = app.sessions.where((s) => s.isSubagent).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 96),
      children: [
        for (final session in conversations) _SessionTile(app: app, session: session),
        if (subagents.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text(
              '子 Agent',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          for (final session in subagents) _SessionTile(app: app, session: session),
        ],
      ],
    );
  }

  /// Forget the saved token.
  ///
  /// Harness has no logout, so this is the only way a user can make the phone
  /// forget an owner-privileged credential. Confirmed first because it forces a
  /// re-paste of a token that is printed only once.
  Future<void> _confirmForget(BuildContext context) async {
    final app = this.app;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('忘记此 Host？'),
        content: const Text(
          '将删除本机保存的启动 token，下次连接需要重新粘贴 Host 打印的地址。\n'
          'Host 端不受影响。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('忘记'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await app.forgetHost();
  }

  Future<void> _newConversation(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final id = await app.createSession();
      if (!context.mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => ConversationPage(app: app, sessionId: id),
        ),
      );
      await app.refreshSessions();
    } on Object catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(describeFailure(error))));
    }
  }

  void _showPairing(BuildContext context) {
    Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => const _RePairScaffold()),
    );
  }
}

/// Placeholder that sends the user back to pairing.
class _RePairScaffold extends StatelessWidget {
  const _RePairScaffold();

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: Text('请在配对页重新输入 Host 地址')));
}

class _SessionTile extends StatelessWidget {
  const _SessionTile({required this.app, required this.session});

  final AppState app;
  final SessionSummary session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final label = _cwdLabel(session.cwd);
    return ListTile(
      leading: Icon(
        session.isSubagent ? Icons.account_tree_outlined : Icons.chat_bubble_outline,
        color: session.running
            ? theme.colorScheme.primary
            : theme.colorScheme.onSurfaceVariant,
      ),
      title: Text(
        label.isEmpty ? _shortId(session.sessionId) : label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Row(
        children: [
          if (session.running) ...[
            SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(
                strokeWidth: 1.6,
                color: theme.colorScheme.primary,
              ),
            ),
            const SizedBox(width: 6),
            Text('运行中', style: theme.textTheme.labelSmall),
            Text(' · ', style: theme.textTheme.labelSmall),
          ],
          Text(
            _relativeTime(session.updatedAt),
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (session.blank) ...[
            Text(' · ', style: theme.textTheme.labelSmall),
            Text('空白', style: theme.textTheme.labelSmall),
          ],
        ],
      ),
      trailing: const Icon(Icons.chevron_right, size: 18),
      onTap: () async {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => ConversationPage(app: app, sessionId: session.sessionId),
          ),
        );
        await app.refreshSessions();
      },
    );
  }

  /// Sessions are identified by their working directory, not a title — the
  /// summary carries no title, and a UUID is not something a human scans for.
  String _cwdLabel(String? cwd) {
    if (cwd == null || cwd.isEmpty) return '';
    final trimmed = cwd.endsWith('/') ? cwd.substring(0, cwd.length - 1) : cwd;
    final index = trimmed.lastIndexOf('/');
    return index >= 0 ? trimmed.substring(index + 1) : trimmed;
  }

  String _shortId(String id) {
    final bare = id.startsWith('session-') ? id.substring(8) : id;
    return bare.length <= 8 ? bare : bare.substring(0, 8);
  }

  String _relativeTime(int epochMillis) {
    final then = DateTime.fromMillisecondsSinceEpoch(epochMillis);
    final delta = DateTime.now().difference(then);
    if (delta.inMinutes < 1) return '刚刚';
    if (delta.inHours < 1) return '${delta.inMinutes} 分钟前';
    if (delta.inDays < 1) return '${delta.inHours} 小时前';
    if (delta.inDays < 30) return '${delta.inDays} 天前';
    return '${then.year}-${then.month.toString().padLeft(2, '0')}-'
        '${then.day.toString().padLeft(2, '0')}';
  }
}

class _ConnectionDot extends StatelessWidget {
  const _ConnectionDot({required this.state});

  final HostConnectionState state;

  @override
  Widget build(BuildContext context) {
    final (color, tooltip) = switch (state) {
      HostConnectionState.connected => (Colors.green, '已连接'),
      HostConnectionState.disconnected => (Colors.grey, '未连接'),
      HostConnectionState.interrupted => (Colors.redAccent, '连接断开，需要重新配对'),
      HostConnectionState.pairing => (Colors.amber, '配对中'),
      HostConnectionState.connecting => (Colors.amber, '连接中'),
    };
    return Tooltip(
      message: tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Center(
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: theme.colorScheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline,
              size: 16, color: theme.colorScheme.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
