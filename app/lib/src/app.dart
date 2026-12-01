import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'pages/pairing_page.dart';
import 'pages/sessions_page.dart';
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
  const HarnessApp({super.key});

  @override
  State<HarnessApp> createState() => _HarnessAppState();
}

class _HarnessAppState extends State<HarnessApp> {
  final AppState _state = AppState();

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
        home: const _Root(),
      ),
    );
  }
}

/// Routes between pairing and the session list.
///
/// Kept as a single widget rather than named routes so the "connected" state
/// cannot be navigated around: the list is only reachable while paired.
class _Root extends StatefulWidget {
  const _Root();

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

  bool _autoPairAttempted = false;
  String? _autoPairError;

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
    if (_autoPairAttempted) return;
    if (_debugLaunchUrl.isEmpty || !kDebugMode) return;
    _autoPairAttempted = true;
    final app = AppScope.of(context);
    if (app.isConnected) return;
    // Deferred: pairing mutates notifiers that this build is currently reading.
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      try {
        await app.pair(_debugLaunchUrl);
      } on Object catch (error) {
        if (mounted) setState(() => _autoPairError = describeFailure(error));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (app.isConnected) return _ConnectedHome(app: app);
    if (_autoPairError != null) {
      return Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(_autoPairError!, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    return const PairingPage();
  }
}

class _ConnectedHome extends StatelessWidget {
  const _ConnectedHome({required this.app});

  final AppState app;

  @override
  Widget build(BuildContext context) => SessionsPage(app: app);
}
