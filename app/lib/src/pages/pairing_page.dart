import 'package:dsh_client/dsh_client.dart';
import 'package:dsh_client/generated.dart';
import 'package:flutter/material.dart';

/// Pairing and connection verification.
///
/// This screen exists to answer one question on a real device: can we reach the
/// Host, authenticate, list Sessions, and open a live stream? Everything it
/// prints is the raw outcome, so a failure names its own cause.
///
/// Deliberate choices:
///
///  * The whole `dsh web:` line is pasted, not two separate fields. The printed
///    URL already carries the authority and the one-time token, and splitting
///    them invites a typo that surfaces as an opaque 401.
///  * Failures are shown verbatim rather than softened. A 403 and a 401 have
///    completely different remedies, and only the Host's own words make that
///    clear.
class PairingPage extends StatefulWidget {
  const PairingPage({super.key});

  @override
  State<PairingPage> createState() => _PairingPageState();
}

class _PairingPageState extends State<PairingPage> {
  final _urlController = TextEditingController();
  final _log = <String>[];

  DshClient? _client;
  HostConnectionState _state = HostConnectionState.disconnected;
  bool _busy = false;

  @override
  void dispose() {
    _urlController.dispose();
    _client?.dispose();
    super.dispose();
  }

  void _append(String line) {
    if (!mounted) return;
    setState(() => _log.add(line));
  }

  Future<void> _connect() async {
    final input = _urlController.text.trim();
    if (input.isEmpty) {
      _append('Paste the whole line the Host printed at startup.');
      return;
    }
    final parsed = parseLaunchUrl(input);
    if (parsed == null) {
      _append(
        'That is not a launch URL. It should look like '
        'http://192.168.1.23:3080/?token=...',
      );
      return;
    }

    setState(() {
      _busy = true;
      _log.clear();
    });

    await _client?.dispose();
    final client = DshClient(
      authority: parsed.authority,
      launchToken: () async => parsed.token,
    );
    _client = client;
    final sub = client.states.listen((state) {
      if (mounted) setState(() => _state = state);
    });

    try {
      _append('pairing with ${parsed.authority.origin}');
      await client.connect();
      _append('paired, mux open');

      final api = SessionApi(client.rpc!, client.mux!);
      final sessions = decodeSessionList(
        await api.list(const <String, Object?>{}),
      );
      _append('session/list -> ${sessions.length} session(s)');
      for (final summary in sessions.take(5)) {
        _append('  ${_shortId(summary.sessionId)} running=${summary.running}');
      }

      if (sessions.isNotEmpty) {
        final id = sessions.first.sessionId;
        _append('opening session/follow on $id');
        final stream = api.follow(
          buildFollowRequest(SessionAddress.session(id)),
        );
        await for (final item in stream.items.timeout(
          const Duration(seconds: 15),
          onTimeout: (sink) => sink.close(),
        )) {
          final frame = SessionFollowFrame.fromJson(item);
          if (frame is SessionSnapshotFrame) {
            _append(
              'snapshot cursor=${frame.snapshot.cursor} '
              'records=${frame.snapshot.records.length}',
            );
            break;
          }
        }
        stream.cancel();
      }
      _append('PROBE PASSED');
    } on DshTrustError catch (error) {
      _append('TRUST FENCE: ${error.message}');
    } on DshAuthError catch (error) {
      _append('AUTH: ${error.message}');
    } on DshRemoteError catch (error) {
      _append('HOST ERROR ${error.code}: ${error.message}');
    } on DshException catch (error) {
      // `error.toString()` now appends the cause, which is where the Host's own
      // reason (status code, handshake refusal) actually appears.
      _append('FAILED: $error');
    } finally {
      await sub.cancel();
      if (mounted) setState(() => _busy = false);
    }
  }

  /// A Session id is `session-<uuid>`; the useful part is the first hex group.
  String _shortId(String id) {
    final withoutPrefix = id.startsWith('session-') ? id.substring(8) : id;
    return withoutPrefix.length <= 8 ? withoutPrefix : withoutPrefix.substring(0, 8);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Connect to Host'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Center(
              child: _StateChip(state: _state, busy: _busy),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _urlController,
                enabled: !_busy,
                maxLines: 3,
                minLines: 1,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(
                  labelText: 'Launch URL',
                  hintText: 'http://192.168.1.23:3080/?token=...',
                  helperText: 'Printed once when the Host starts. Paste the whole line.',
                  helperMaxLines: 2,
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : _connect,
                icon: _busy
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.link),
                label: Text(_busy ? 'Connecting…' : 'Connect'),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: _log.isEmpty
                      ? Center(
                          child: Text(
                            'Nothing yet.',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: _log.length,
                          itemBuilder: (context, index) => Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: SelectableText(
                              _log[index],
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                height: 1.4,
                              ),
                            ),
                          ),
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

/// Compact connection indicator.
///
/// [HostConnectionState.interrupted] is called out separately from
/// [HostConnectionState.disconnected] because it means the Host spent the cookie:
/// reconnecting needs the launch token again, not a retry.
class _StateChip extends StatelessWidget {
  const _StateChip({required this.state, required this.busy});

  final HostConnectionState state;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (state) {
      HostConnectionState.disconnected => ('offline', Colors.grey),
      HostConnectionState.pairing => ('pairing', Colors.amber),
      HostConnectionState.connecting => ('connecting', Colors.amber),
      HostConnectionState.connected => ('connected', Colors.green),
      HostConnectionState.interrupted => ('interrupted', Colors.redAccent),
    };
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}
