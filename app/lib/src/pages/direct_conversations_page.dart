import 'package:direct_llm/direct_llm.dart';
import 'package:flutter/material.dart';

import '../platform/repositories.dart';
import '../state/direct_conversations.dart';
import 'direct_chat_page.dart';
import 'direct_setup_page.dart';

/// Local conversations for the direct-endpoint mode.
///
/// A direct endpoint keeps no server-side session, so this list *is* the history:
/// everything the user can return to lives on the device.
class DirectConversationsPage extends StatefulWidget {
  const DirectConversationsPage({
    super.key,
    required this.config,
    this.configs,
    this.conversations,
    this.onForgotten,
  });

  final DirectConfig config;
  final DirectConfigRepository? configs;
  final DirectConversationsRepository? conversations;

  /// Called after the endpoint is forgotten, so the root can fall back to the
  /// mode picker.
  final VoidCallback? onForgotten;

  @override
  State<DirectConversationsPage> createState() => _DirectConversationsPageState();
}

class _DirectConversationsPageState extends State<DirectConversationsPage> {
  late final DirectConversationsRepository _repo;
  List<DirectConversation> _items = const <DirectConversation>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _repo = widget.conversations ?? DirectConversationsRepository();
    _reload();
  }

  Future<void> _reload() async {
    final items = await _repo.list();
    if (!mounted) return;
    setState(() {
      _items = items;
      _loading = false;
    });
  }

  Future<void> _open(DirectConversation conversation) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => DirectChatPage(
          config: widget.config,
          conversation: conversation,
          conversations: _repo,
          configs: widget.configs,
          onDeleted: () => Navigator.of(context).maybePop(),
        ),
      ),
    );
    await _reload();
  }

  Future<void> _create() async {
    final now = DateTime.now();
    final conversation = DirectConversation(
      id: 'conv-${now.microsecondsSinceEpoch}',
      createdAt: now,
      updatedAt: now,
      model: widget.config.model,
    );
    // Saved before opening: a conversation the user typed into but never sent
    // should still appear in the list after a restart.
    await _repo.save(conversation);
    if (!mounted) return;
    await _open(conversation);
  }

  Future<void> _delete(DirectConversation conversation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这个对话？'),
        content: Text('「${conversation.displayTitle}」会从本机永久删除。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _repo.delete(conversation.id);
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('直连对话'),
            Text(
              widget.config.model,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: '更多',
            onSelected: (value) async {
              if (value == 'edit') {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => DirectSetupPage(
                    initial: widget.config,
                    configs: widget.configs,
                    onReady: (_) => widget.onForgotten?.call(),
                  ),
                ));
                // The root rebuilds with the new endpoint; this page is replaced.
              } else if (value == 'forget') {
                await (widget.configs ?? DirectConfigRepository()).clear();
                if (!mounted) return;
                widget.onForgotten?.call();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('修改端点配置')),
              PopupMenuItem(value: 'forget', child: Text('忘记此端点')),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _create,
        icon: const Icon(Icons.add_comment_outlined),
        label: const Text('新对话'),
      ),
      // A local read is fast; an animated spinner would flash and, worse, keep
      // a frame pipeline alive for a state that resolves in milliseconds.
      body: _loading
          ? Center(
              child: Text(
                '加载中…',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            )
          : _items.isEmpty
              ? _EmptyState(onCreate: _create)
              : RefreshIndicator(
                  onRefresh: _reload,
                  child: ListView.separated(
                    itemCount: _items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final conversation = _items[index];
                      return ListTile(
                        title: Text(
                          conversation.displayTitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          conversation.preview.isEmpty
                              ? '还没有消息'
                              : conversation.preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        trailing: Text(
                          _relativeTime(conversation.updatedAt),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        onLongPress: () => _delete(conversation),
                        onTap: () => _open(conversation),
                      );
                    },
                  ),
                ),
    );
  }

  String _relativeTime(DateTime time) {
    final delta = DateTime.now().difference(time);
    if (delta.inMinutes < 1) return '刚刚';
    if (delta.inHours < 1) return '${delta.inMinutes} 分钟前';
    if (delta.inDays < 1) return '${delta.inHours} 小时前';
    if (delta.inDays < 30) return '${delta.inDays} 天前';
    return '${time.year}-${time.month.toString().padLeft(2, '0')}-'
        '${time.day.toString().padLeft(2, '0')}';
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onCreate});

  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.cloud_outlined, size: 44, color: theme.colorScheme.outlineVariant),
            const SizedBox(height: 12),
            Text(
              '还没有对话',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '直连模式没有服务端会话，记录只保存在本机',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.outline,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add_comment_outlined),
              label: const Text('开始一个对话'),
            ),
          ],
        ),
      ),
    );
  }
}
