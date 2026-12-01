import 'dart:async';

import 'package:direct_llm/direct_llm.dart';
import 'package:flutter/material.dart';

import '../platform/image_source.dart';
import '../platform/repositories.dart';
import '../state/direct_chat_state.dart';
import '../state/direct_conversations.dart';
import '../widgets/markdown_body.dart';
import 'direct_setup_page.dart';

/// A plain conversation with a model endpoint.
class DirectChatPage extends StatefulWidget {
  const DirectChatPage({
    super.key,
    required this.config,
    required this.conversation,
    this.conversations,
    this.configs,
    this.onForgotten,
    this.onDeleted,
    this.chatForTest,
  });

  final DirectConfig config;

  /// The conversation this page edits; it is saved as the turn settles.
  final DirectConversation conversation;

  final DirectConversationsRepository? conversations;
  final DirectConfigRepository? configs;

  /// Called after this conversation is deleted, so the caller can pop.
  final VoidCallback? onDeleted;

  /// Called after the endpoint is forgotten, so the root can fall back to the
  /// mode picker instead of rendering a chat that no longer has a target.
  final VoidCallback? onForgotten;

  /// Injects a transport so widget tests can drive streaming without a network.
  final ChatSource? chatForTest;

  @override
  State<DirectChatPage> createState() => _DirectChatPageState();
}

class _DirectChatPageState extends State<DirectChatPage> {
  late final DirectChatState _chat;
  late final DirectConversationsRepository _conversations;
  final _composer = TextEditingController();
  final _scroll = ScrollController();
  final _imageSource = ImageSourceFacade();
  final List<PickedImage> _attachments = <PickedImage>[];
  bool _pinned = true;

  @override
  void initState() {
    super.initState();
    _conversations = widget.conversations ?? DirectConversationsRepository();
    _chat = DirectChatState(
      conversation: widget.conversation,
      conversations: _conversations,
      config: widget.config,
      configs: widget.configs,
      client: widget.chatForTest,
    );
    _chat.addListener(_onChanged);
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      _pinned = _scroll.position.maxScrollExtent - _scroll.position.pixels < 120;
    });
  }

  @override
  void dispose() {
    _chat.removeListener(_onChanged);
    _chat.dispose();
    _composer.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onChanged() {
    setState(() {});
    if (_pinned) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
  }

  Future<void> _send() async {
    if (_chat.sending) return;
    final text = _composer.text;
    if (text.trim().isEmpty && _attachments.isEmpty) return;
    final images = List<PickedImage>.of(_attachments);
    _composer.clear();
    setState(_attachments.clear);
    _pinned = true;
    await _chat.send(text, images: images);
  }

  /// Send one of the suggested prompts.
  Future<void> _useSuggestion(String prompt) async {
    _pinned = true;
    await _chat.send(prompt);
  }

  Future<void> _attach() async {
    final result = await _imageSource.pick();
    if (!mounted) return;
    switch (result) {
      case PickSuccess(:final image):
        setState(() => _attachments.add(image));
      case PickCancelled():
        break;
      case PickUnsupported(:final reason):
        _toast(reason);
      case PickFailure(:final message):
        _toast(message);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清空对话？'),
        content: const Text('会删除本机保存的聊天记录，端点配置保留。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('清空')),
        ],
      ),
    );
    if (confirmed == true) await _chat.clearMessages();
  }

  Future<void> _deleteConversation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除这个对话？'),
        content: const Text('会从本机永久删除消息记录。'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('取消')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('删除')),
        ],
      ),
    );
    if (confirmed != true) return;
    await _chat.stop();
    await _conversations.delete(widget.conversation.id);
    if (!mounted) return;
    widget.onDeleted?.call();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(_chat.title, style: theme.textTheme.titleMedium),
            Text(
              '直连 · 无工具',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (_chat.sending)
            IconButton(
              tooltip: '停止',
              icon: const Icon(Icons.stop_circle_outlined),
              onPressed: _chat.stop,
            ),
          IconButton(
            tooltip: '清空',
            icon: const Icon(Icons.delete_outline),
            onPressed: _chat.isEmpty ? null : _confirmClear,
          ),
          PopupMenuButton<String>(
            tooltip: '更多',
            onSelected: (value) async {
              if (value == 'delete') {
                await _deleteConversation();
                return;
              }
              if (value == 'edit') {
                await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => DirectSetupPage(
                    initial: widget.config,
                    configs: widget.configs,
                  ),
                ));
              } else if (value == 'forget') {
                await _chat.forgetEndpoint();
                if (!mounted) return;
                setState(() {}); // ignore: unnecessary_statements
                widget.onForgotten?.call();
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('修改端点配置')),
              PopupMenuItem(value: 'delete', child: Text('删除这个对话')),
              PopupMenuItem(value: 'forget', child: Text('忘记此端点')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          if (_chat.error != null) _Banner(message: _chat.error!),
          Expanded(child: _buildTranscript(theme)),
          _Composer(
            controller: _composer,
            enabled: !_chat.sending,
            sending: _chat.sending,
            onSend: _send,
            onAttach: _attach,
            attachments: _attachments,
            onRemove: (index) => setState(() => _attachments.removeAt(index)),
          ),
        ],
      ),
    );
  }

  Widget _buildTranscript(ThemeData theme) {
    final messages = _chat.messages;
    final streaming = _chat.streamingText;
    final reasoning = _chat.streamingReasoning;
    final liveActive = _chat.sending && (streaming.isNotEmpty || reasoning.isNotEmpty);

    if (messages.isEmpty && !liveActive && !_chat.sending) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '和 ${widget.config.model} 开始对话',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 6),
              Text(
                '此模式没有工具，也不能访问文件',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
              // A blank composer is a dead end; these also make the mode's limits
              // concrete the moment they are used.
              for (final prompt in const [
                '用三句话解释什么是流式输出',
                '写一个 Python 的快速排序',
                '这段话有什么逻辑问题：所有鸟都会飞，企鹅是鸟',
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: OutlinedButton(
                    onPressed: _chat.sending ? null : () => _useSuggestion(prompt),
                    child: Text(prompt, textAlign: TextAlign.center),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      itemCount: messages.length + (_chat.sending ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= messages.length) {
          return _StreamingBubble(
            text: streaming,
            reasoning: reasoning,
            waiting: streaming.isEmpty && reasoning.isEmpty,
          );
        }
        return _MessageBubble(message: messages[index]);
      },
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isUser = message.role == ChatRole.user;

    if (isUser) {
      final images = message.parts.whereType<ImagePart>().length;
      return Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Align(
          alignment: Alignment.centerRight,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.sizeOf(context).width * 0.82,
            ),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.text.isNotEmpty)
                  SelectableText(
                    message.text,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                      height: 1.45,
                    ),
                  ),
                if (images > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '$images 张图片',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onPrimaryContainer,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (message.reasoning != null && message.reasoning!.isNotEmpty)
            _Reasoning(text: message.reasoning!),
          if (message.text.isNotEmpty)
            MarkdownBody(message.text)
          else
            Text(
              '（无文本输出）',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

class _StreamingBubble extends StatelessWidget {
  const _StreamingBubble({
    required this.text,
    required this.reasoning,
    required this.waiting,
  });

  final String text;
  final String reasoning;
  final bool waiting;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (reasoning.isNotEmpty) _Reasoning(text: reasoning),
          if (text.isNotEmpty) MarkdownBody(text),
          if (waiting)
            Row(
              children: [
                SizedBox(
                  width: 12,
                  height: 12,
                  child: CircularProgressIndicator(
                    strokeWidth: 1.6,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '正在生成…',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Reasoning extends StatelessWidget {
  const _Reasoning({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 8),
          dense: true,
          leading: Icon(Icons.psychology_outlined,
              size: 16, color: theme.colorScheme.onSurfaceVariant),
          title: Text(
            '思考过程',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.enabled,
    required this.sending,
    required this.onSend,
    required this.onAttach,
    required this.attachments,
    required this.onRemove,
  });

  final TextEditingController controller;
  final bool enabled;
  final bool sending;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final List<PickedImage> attachments;
  final void Function(int index) onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (attachments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var index = 0; index < attachments.length; index++)
                      _AttachmentChip(
                        image: attachments[index],
                        onRemove: () => onRemove(index),
                      ),
                  ],
                ),
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  onPressed: enabled ? onAttach : null,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                  tooltip: '添加图片',
                ),
                Expanded(
                  child: TextField(
                    controller: controller,
                    enabled: enabled,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    style: const TextStyle(fontSize: 14.5),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: sending ? '正在生成…' : '发消息…',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: enabled ? onSend : null,
                  icon: const Icon(Icons.arrow_upward),
                  tooltip: '发送',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AttachmentChip extends StatelessWidget {
  const _AttachmentChip({required this.image, required this.onRemove});

  final PickedImage image;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.memory(
            image.bytes,
            width: 64,
            height: 64,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stack) => Container(
              width: 64,
              height: 64,
              color: theme.colorScheme.surfaceContainerHighest,
              child: const Icon(Icons.broken_image_outlined, size: 20),
            ),
          ),
        ),
        Positioned(
          top: -6,
          right: -6,
          child: Material(
            color: theme.colorScheme.surfaceContainerHighest,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onRemove,
              child: const Padding(
                padding: EdgeInsets.all(2),
                child: Icon(Icons.close, size: 14),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      color: theme.colorScheme.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        message,
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onErrorContainer,
        ),
      ),
    );
  }
}
