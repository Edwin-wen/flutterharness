import 'dart:async';

import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../state/conversation_state.dart';
import '../widgets/interaction_cards.dart';
import '../widgets/markdown_body.dart';
import '../platform/image_source.dart';
import '../widgets/tool_card.dart';

/// The conversation: transcript, pending interactions, composer.
class ConversationPage extends StatefulWidget {
  const ConversationPage({
    super.key,
    required this.app,
    required this.sessionId,
  });

  final AppState app;
  final String sessionId;

  @override
  State<ConversationPage> createState() => _ConversationPageState();
}

class _ConversationPageState extends State<ConversationPage> {
  late final ConversationState _conversation;
  final _scrollController = ScrollController();
  final _composer = TextEditingController();
  final _composerFocus = FocusNode();
  final _imageSource = ImageSourceFacade();

  /// Images staged for the next prompt.
  final List<PickedImage> _attachments = <PickedImage>[];

  /// Whether the view is pinned to the newest content.
  ///
  /// Streaming appends on every token; scrolling unconditionally would fight a
  /// user who scrolled up to read earlier output, which is exactly what they do
  /// when the agent runs a long task.
  bool _pinnedToBottom = true;

  /// Tracks reconnects so a stream bound to a dead socket is reopened.
  ///
  /// A conversation's follow stream belongs to one socket generation; after a
  /// reconnect the old handle is inert and the page would render stale state.
  bool _wasConnected = false;

  @override
  void initState() {
    super.initState();
    _wasConnected = widget.app.isConnected;
    _conversation = ConversationState(app: widget.app, sessionId: widget.sessionId);
    _conversation.addListener(_onConversationChanged);
    widget.app.addListener(_onAppChanged);
    _scrollController.addListener(_onScroll);
    _conversation.open();
  }

  @override
  void dispose() {
    _conversation.removeListener(_onConversationChanged);
    widget.app.removeListener(_onAppChanged);
    _conversation.dispose();
    _scrollController.dispose();
    _composer.dispose();
    _composerFocus.dispose();
    super.dispose();
  }

  void _onAppChanged() {
    final connected = widget.app.isConnected;
    if (connected && !_wasConnected) {
      // Fresh socket: reopen rather than wait for the dead stream to fail.
      unawaited(_conversation.open());
    }
    _wasConnected = connected;
    setState(() {});
  }

  void _onConversationChanged() {
    setState(() {});
    if (_pinnedToBottom) _scheduleScrollToBottom();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    _pinnedToBottom = position.maxScrollExtent - position.pixels < 120;
  }

  void _scheduleScrollToBottom() {
    // Post-frame: the list has not laid out the new entry yet when the listener
    // fires, so scrolling now would land short.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
    });
  }

  Future<void> _send() async {
    final text = _composer.text;
    if (text.trim().isEmpty && _attachments.isEmpty) return;
    final images = List<PickedImage>.of(_attachments);
    _composer.clear();
    setState(_attachments.clear);
    _pinnedToBottom = true;
    await _conversation.send(text, images: images);
    _composerFocus.requestFocus();
  }

  /// Ask the platform for an image and stage it.
  Future<void> _attach({required bool fromCamera}) async {
    final result = await _imageSource.pick(fromCamera: fromCamera);
    if (!mounted) return;
    switch (result) {
      case PickSuccess(:final image):
        setState(() => _attachments.add(image));
      case PickCancelled():
        break;
      case PickUnsupported(:final reason):
        _toast('$reason，可以先发文字。');
      case PickFailure(:final message):
        _toast(message);
    }
  }

  void _toast(String message) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _pickSource() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选择'),
              onTap: () => Navigator.of(context).pop('gallery'),
            ),
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照'),
              onTap: () => Navigator.of(context).pop('camera'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    await _attach(fromCamera: choice == 'camera');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final conversation = _conversation;
    // Snapshot the queue once: the closures below must act on the card that was
    // on screen when the user tapped, not on whatever is first after the queue
    // shifts underneath them.
    final approvals = conversation.approvals;
    final head = approvals.isEmpty ? null : approvals.first;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _title(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleMedium,
            ),
            Text(
              conversation.running ? '运行中' : '空闲',
              style: theme.textTheme.labelSmall?.copyWith(
                color: conversation.running
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: [
          if (conversation.running)
            IconButton(
              tooltip: '停止',
              icon: const Icon(Icons.stop_circle_outlined),
              onPressed: () => conversation.cancel(),
            ),
          IconButton(
            tooltip: '重新加载',
            icon: const Icon(Icons.refresh),
            onPressed: conversation.reload,
          ),
        ],
      ),
      body: Column(
        children: [
          if (conversation.error != null)
            _Banner(message: conversation.error!, isError: true)
          else if (widget.app.error != null)
            _Banner(message: widget.app.error!, isError: true),
          Expanded(child: _buildTranscript(context, conversation)),
          // Approvals sit above the composer because they block the turn: the
          // agent cannot continue until one is answered.
          if (head != null)
            ApprovalCard(
              approval: head,
              position: 1,
              total: approvals.length,
              onDecide: (outcome) => conversation.answerApproval(head, outcome),
              onDecline: () => widget.app.declineInteraction(head.eventId),
            ),
          for (final question in conversation.questions)
            QuestionCard(
              pending: question,
              onAnswer: (answers) => conversation.answerQuestion(question, answers),
              onDecline: () => widget.app.declineInteraction(question.eventId),
            ),
          _Composer(
            controller: _composer,
            focusNode: _composerFocus,
            enabled: widget.app.isConnected,
            sending: conversation.sending || conversation.running,
            onSend: _send,
            onAttach: _pickSource,
            attachments: _attachments,
            onRemoveAttachment: (index) => setState(() => _attachments.removeAt(index)),
          ),
        ],
      ),
    );
  }

  String _title() {
    final title = _conversation.title;
    if (title != null && title.isNotEmpty) return title;
    final cwd = _conversation.cwd;
    if (cwd != null && cwd.isNotEmpty) {
      final trimmed = cwd.endsWith('/') ? cwd.substring(0, cwd.length - 1) : cwd;
      final index = trimmed.lastIndexOf('/');
      return index >= 0 ? trimmed.substring(index + 1) : trimmed;
    }
    final id = widget.sessionId;
    final bare = id.startsWith('session-') ? id.substring(8) : id;
    return bare.length <= 8 ? bare : bare.substring(0, 8);
  }

  Widget _buildTranscript(BuildContext context, ConversationState conversation) {
    final theme = Theme.of(context);
    if (conversation.loading && conversation.transcript.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final entries = conversation.transcript.entries;
    final live = conversation.transcript.live;
    final hasLive = live != null && (live.text.isNotEmpty || live.reasoning.isNotEmpty);

    if (entries.isEmpty && !hasLive && !conversation.running) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            '说点什么开始吧',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      itemCount: entries.length + (hasLive ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= entries.length) {
          return _LiveBubble(live: live!);
        }
        return _entryWidget(context, entries[index]);
      },
    );
  }

  Widget _entryWidget(BuildContext context, TranscriptEntry entry) {
    return switch (entry) {
      UserEntry() => _UserBubble(entry: entry),
      AssistantEntry() => _AssistantBody(entry: entry),
      NoticeEntry() => NoticeCard(notice: entry),
      ContextEntry() => _ContextRow(entry: entry),
    };
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.entry});

  final UserEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final images = entry.blocks.whereType<ImageBlock>().length;
    final files = entry.blocks.whereType<FileBlock>().length;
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
              if (entry.text.trim().isNotEmpty)
                SelectableText(
                  entry.text,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onPrimaryContainer,
                    height: 1.45,
                  ),
                ),
              if (images > 0 || files > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    [
                      if (images > 0) '$images 张图片',
                      if (files > 0) '$files 个文件',
                    ].join(' · '),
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
}

/// A Host-injected reminder, collapsed to keep the conversation readable.
///
/// These are recorded as user messages but the user never wrote them; showing
/// them in full would bury every real exchange.
class _ContextRow extends StatelessWidget {
  const _ContextRow({required this.entry});

  final ContextEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(bottom: 6),
          dense: true,
          leading: Icon(Icons.data_object,
              size: 14, color: theme.colorScheme.outline),
          title: Text(
            '注入上下文 · ${entry.sourceKind}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                entry.text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFamily: 'monospace',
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

class _AssistantBody extends StatelessWidget {
  const _AssistantBody({required this.entry});

  final AssistantEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final block in entry.blocks) ..._buildBlock(context, theme, block),
        ],
      ),
    );
  }

  List<Widget> _buildBlock(BuildContext context, ThemeData theme, MessageBlock block) {
    return switch (block) {
      TextBlock(:final text) => text.trim().isEmpty
          ? const <Widget>[]
          : <Widget>[MarkdownBody(text)],
      ToolCallBlock() => <Widget>[ToolCard(call: block)],
      ReasoningBlock(:final text) => <Widget>[
          _Reasoning( text: text),
        ],
      ImageBlock(:final name) => <Widget>[
          _Chip(label: name == null ? '图片' : '图片：$name'),
        ],
      FileBlock(:final name) => <Widget>[
          _Chip(label: name == null ? '文件' : '文件：$name'),
        ],
      UnknownBlock(:final kind) => <Widget>[_Chip(label: '未支持的内容块：$kind')],
    };
  }
}

/// Reasoning is collapsed: useful when a turn went wrong, noise otherwise.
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

class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Chip(
        label: Text(label, style: theme.textTheme.labelSmall),
        visualDensity: VisualDensity.compact,
      ),
    );
  }
}

/// The in-progress assistant answer.
class _LiveBubble extends StatelessWidget {
  const _LiveBubble({required this.live});

  final LiveAssistant live;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (live.reasoning.isNotEmpty) _Reasoning(text: live.reasoning),
          if (live.text.isNotEmpty) MarkdownBody(live.text),
          if (live.text.isEmpty && live.reasoning.isEmpty)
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
                  '正在思考…',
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

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.enabled,
    required this.sending,
    required this.onSend,
    required this.onAttach,
    required this.attachments,
    required this.onRemoveAttachment,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool enabled;
  final bool sending;
  final VoidCallback onSend;
  final VoidCallback onAttach;
  final List<PickedImage> attachments;
  final void Function(int index) onRemoveAttachment;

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
                        onRemove: () => onRemoveAttachment(index),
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
                    focusNode: focusNode,
                    enabled: enabled,
                    minLines: 1,
                    maxLines: 5,
                    // Newline stays available: prompts are multi-line prose, and
                    // send is a separate button.
                    textInputAction: TextInputAction.newline,
                    style: const TextStyle(fontSize: 14.5),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: enabled ? '发消息给 Harness…' : '未连接',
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

/// One staged image, with a thumbnail so the user sees what they attached.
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
            // A corrupt or unsupported encode must not take the composer down.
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
  const _Banner({required this.message, required this.isError});

  final String message;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background =
        isError ? theme.colorScheme.errorContainer : theme.colorScheme.surfaceContainerHigh;
    final foreground =
        isError ? theme.colorScheme.onErrorContainer : theme.colorScheme.onSurfaceVariant;
    return Container(
      width: double.infinity,
      color: background,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Text(
        message,
        style: theme.textTheme.bodySmall?.copyWith(color: foreground),
      ),
    );
  }
}
