import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../state/app_state.dart';

/// First screen: paste the line the Host printed at startup.
///
/// ## Why one field
///
/// The printed URL already carries both the authority and the one-time token.
/// Splitting them into two inputs invites a transcription error that surfaces
/// as an opaque 401, and the Host offers no way to look the token up again — a
/// typo means restarting the Host.
///
/// ## Why the error text is verbatim
///
/// A trust-fence rejection (403), a spent token (401) and an unreachable Host
/// have three different remedies. Softening them into "连接失败" would cost the
/// user the only clue they have.
class PairingPage extends StatefulWidget {
  const PairingPage({super.key});

  @override
  State<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends State<PairingPage> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _pair() async {
    final text = _controller.text.trim();
    if (text.isEmpty) {
      setState(() => _error = '请输入 Host 启动时打印的完整地址。');
      return;
    }
    // A link-local address only works inside one link, via a zone id (`%en0`)
    // that means nothing on the phone. Attempting it produces a timeout that
    // looks like "wrong network", so say what it actually is.
    final parsed = parseLaunchUrl(text);
    if (parsed != null && parsed.authority.isLinkLocalIpv6) {
      setState(() => _error =
          '这是链路本地 IPv6 地址（fe80::/10），只有同一链路上、且带着作用域 id 的设备能用它，'
          '手机拨不通。请改用 Host 的全局地址或 ULA（如 fd00::、2001:…）。');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final app = AppScope.of(context);
    try {
      await app.pair(text);
    } on Object catch (error) {
      if (mounted) setState(() => _error = describeFailure(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Local wording for an app-level failure.
  ///
  /// `AppState` already stringifies its error; this indirection keeps the page
  /// from depending on the failure type.
  String _describe(String message) => message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final app = AppScope.of(context);
    final restoreMessage = app.restoreMessage;
    // A failed automatic restore leaves no local error (the user never pressed
    // the button), so surface the app-level reason too: otherwise an unreachable
    // Host looks like a blank form.
    // With a restore explanation on screen the app-level error repeats it; only
    // a manual attempt or an unexplained failure needs the red line.
    final error = _error ??
        (restoreMessage != null || app.error == null ? null : _describe(app.error!));
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(Icons.terminal_rounded,
                      size: 44, color: theme.colorScheme.primary),
                  const SizedBox(height: 16),
                  Text(
                    '连接 Harness',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '在电脑上启动 Host，把打印出的整行地址粘贴到这里。\n'
                    'token 只显示一次，Host 每次重启都会换新的。',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  if (restoreMessage != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.surfaceContainerHigh,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(Icons.info_outline,
                              size: 16, color: theme.colorScheme.onSurfaceVariant),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              restoreMessage,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                          IconButton(
                            iconSize: 16,
                            visualDensity: VisualDensity.compact,
                            tooltip: '知道了',
                            icon: const Icon(Icons.close),
                            onPressed: app.clearRestoreMessage,
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  TextField(
                    controller: _controller,
                    enabled: !_busy,
                    minLines: 1,
                    maxLines: 3,
                    autocorrect: false,
                    enableSuggestions: false,
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Host 地址',
                      hintText: 'http://192.168.1.23:3080/?token=…',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => _busy ? null : _pair(),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        error,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy ? null : _pair,
                    icon: _busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.link),
                    label: Text(_busy ? '连接中…' : '连接'),
                  ),
                  const SizedBox(height: 24),
                  _Hint(
                    title: '连不上？',
                    lines: const [
                      'Host 默认只监听本机，需要用 --host 指定局域网 IP。',
                      '还要加 --trusted-host，否则会以 403 被拒绝。',
                      '两者不同网段时，先用浏览器确认能打开那个地址。',
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint({required this.title, required this.lines});

  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.labelMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        for (final line in lines)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('· ', style: theme.textTheme.bodySmall),
                Expanded(
                  child: Text(
                    line,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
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
