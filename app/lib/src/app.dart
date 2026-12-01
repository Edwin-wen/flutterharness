import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:direct_llm/direct_llm.dart';

import 'pages/direct_conversations_page.dart';
import 'pages/direct_setup_page.dart';
import 'pages/mode_picker_page.dart';
import 'pages/pairing_page.dart';
import 'pages/sessions_page.dart';
import 'platform/repositories.dart';
import 'state/direct_conversations.dart';
import 'state/app_state.dart';

/// Provides [AppState] to the widget tree.
///
/// A single notifier is enough here: the app has one Host connection, and every
/// screen either reads that connection or a conversation bound to it. Splitting
/// it into finer providers would add ceremony without removing coupling.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child})
      : super(notifier: state);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this widget');
    return scope!.notifier!;
  }
}

class HarnessApp extends StatefulWidget {
  const HarnessApp({
    super.key,
    this.pairings,
    this.directConfigs,
    this.conversations,
  });

  /// Overrides where a pairing is remembered. Tests inject a fake so a launch
  /// does not touch real platform storage.
  final PairingRepository? pairings;

  /// Overrides where the direct-endpoint configuration is remembered.
  final DirectConfigRepository? directConfigs;

  /// Overrides where direct-mode conversations are stored.
  final DirectConversationsRepository? conversations;

  @override
  State<HarnessApp> createState() => _HarnessAppState();
}

class _HarnessAppState extends State<HarnessApp> {
  late final AppState _state = AppState(pairings: widget.pairings);

  @override
  void dispose() {
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      child: MaterialApp(
        title: 'Harness',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          colorScheme: ColorScheme.fromSeed(
            seedColor: const Color(0xFF4D6BFE),
            brightness: Brightness.dark,
          ),
          useMaterial3: true,
        ),
        home: _Root(
          directConfigs: widget.directConfigs,
          conversations: widget.conversations,
        ),
      ),
    );
  }
}

/// Routes between pairing and the session list.
///
/// Kept as a single widget rather than named routes so the "connected" state
/// cannot be navigated around: the list is only reachable while paired.
class _Root extends StatefulWidget {
  const _Root({required this.directConfigs, required this.conversations});

  /// Forwarded to the direct-mode screens; null uses the real storage.
  final DirectConfigRepository? directConfigs;
  final DirectConversationsRepository? conversations;

  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> with WidgetsBindingObserver {
  /// Development affordance: pair automatically from a build-time define.
  ///
  /// On a device without a working keyboard this is the only way to drive the
  /// app, and it makes scripted smoke runs possible. It bakes a launch token
  /// into the APK, so it is honoured only in debug builds and never in a
  /// release binary. Set with:
  ///
  /// ```
  /// flutter run --dart-define=DSH_LAUNCH_URL="http://192.168.1.23:3080/?token=…"
  /// ```
  static const String _debugLaunchUrl = String.fromEnvironment('DSH_LAUNCH_URL');

  bool _bootAttempted = false;
  String? _bootError;
  DirectConfig? _direct;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    // Android suspends sockets in the background without a close frame, so the
    // client usually learns the connection is gone only here.
    final app = AppScope.of(context);
    app.onResumed();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bootAttempted) return;
    _bootAttempted = true;
    final app = AppScope.of(context);
    if (app.isConnected) return;
    // Deferred: pairing mutates notifiers that this build is currently reading.
    WidgetsBinding.instance.addPostFrameCallback((_) => _boot(app));
  }

  /// Try the saved pairing first, then the development override.
  ///
  /// Order matters: a saved pairing is the user's real intent, while the define
  /// is a convenience for driving a fresh build from a script.
  Future<void> _boot(AppState app) async {
    if (await app.restoreSavedPairing()) return;
    // A stored pairing the Host rejected is authoritative: falling back to a
    // stale build-time token would only produce a second, less useful error and
    // hide the explanation the pairing screen is about to show.
    if (app.restoreMessage != null) {
      if (mounted) setState(() {});
      return;
    }

    // No Host reached: a configured direct endpoint takes over, so a user who
    // only ever set one never sees the Host screens.
    final direct = await (widget.directConfigs ?? DirectConfigRepository()).read();
    if (direct != null) {
      if (mounted) setState(() => _direct = direct);
      return;
    }

    if (!kDebugMode || _debugLaunchUrl.isEmpty) return;
    try {
      await app.pair(_debugLaunchUrl);
    } on Object catch (error) {
      if (mounted) setState(() => _bootError = describeFailure(error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.isConnected) return _ConnectedHome(app: app);
    if (app.restoring) {
      return const Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 16),
              Text('正在恢复上次的配对…'),
            ],
          ),
        ),
      );
    }
    final direct = _direct;
    if (direct != null) {
      return DirectConversationsPage(
        config: direct,
        configs: widget.directConfigs,
        conversations: widget.conversations,
        // The root owns the mode, so forgetting the endpoint returns here.
        onForgotten: () => setState(() => _direct = null),
      );
    }
    // A pairing this app already had keeps the user in the Harness flow, with the
    // reason on screen, instead of offering a mode choice they did not ask for.
    if (app.hadSavedPairing && _bootError == null) return const PairingPage();
    if (_bootError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_bootError!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    return ModePickerPage(
      onHarness: () => Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => const PairingPage()),
      ),
      onDirect: () => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DirectSetupPage(
            configs: widget.directConfigs,
            onReady: (config) => setState(() => _direct = config),
          ),
        ),
      ),
    );
  }
}

class _ConnectedHome extends StatelessWidget {
  const _ConnectedHome({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) => SessionsPage(app: app);
}
