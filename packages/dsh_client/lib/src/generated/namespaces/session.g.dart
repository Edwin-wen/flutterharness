// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';
import '../../transport/mux_connection.dart';

/// Remote namespace `session`.
class SessionApi {
  SessionApi(this._rpc, this._mux);

  final UnaryRpc _rpc;

  final MuxConnection _mux;

  /// Read one image from the attachment store after gateway authorization.
  Future<Object?> attachment(Map<String, Object?> request) {
    return _rpc.call('session/attachment', {'request': request});
  }

  /// Cancel one active Agent turn without dropping its pending inbox.
  Future<Object?> cancel(Map<String, Object?> request) {
    return _rpc.call('session/cancel', {'request': request});
  }

  /// Report whether this deployment can hand a Session workspace path to a native desktop.
  Future<Object?> canOpenWorkspacePath() {
    return _rpc.call('session/canOpenWorkspacePath', const <String, Object?>{});
  }

  /// Stream a complete live-control baseline followed by replacement frames.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Stream<Object?> control() {
    final stream = _mux.open('session/control', const <String, Object?>{});
    return stream.items;
  }

  /// Create one ordinary Session for a new conversation, reusing the named blank Session while it is reusable.
  Future<Object?> create(Map<String, Object?> request) {
    return _rpc.call('session/create', {'request': request});
  }

  /// Read one cold-safe, message-aligned Session history page.
  Future<Object?> events(Map<String, Object?> request) {
    return _rpc.call('session/events', {'request': request});
  }

  /// Follow one Session log from its opening or resume cursor.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Stream<Object?> follow(Map<String, Object?> request) {
    final stream = _mux.open('session/follow', {'request': request});
    return stream.items;
  }

  /// Fork one cold-readable exact event prefix into a new Session. An omitted boundary selects the latest completed-turn prefix; an open cut receives synthetic fork closers.
  Future<Object?> fork(Map<String, Object?> request) {
    return _rpc.call('session/fork', {'request': request});
  }

  /// Select the first available account model after login when no provider API key is configured.
  ///
  /// Weakly typed: typert tool schema: unsupported void value
  Future<Object?> initializeDefaultModel() {
    return _rpc.call('session/initializeDefaultModel', const <String, Object?>{});
  }

  /// Read all visible Session rows without resuming an Agent.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> list(Map<String, Object?> request) {
    return _rpc.call('session/list', {'_request': request});
  }

  /// Describe every currently routable model for Host-generation selectors.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> modelCatalog() {
    return _rpc.call('session/modelCatalog', const <String, Object?>{});
  }

  /// Subscribe to Session events without reading a snapshot.
  Stream<Object?> observeEvent(Map<String, Object?> request) {
    final stream = _mux.open('session/observeEvent', {'request': request});
    return stream.items;
  }

  /// Subscribe to Session projection changes.
  Stream<Object?> observeProjections(Map<String, Object?> request) {
    final stream = _mux.open('session/observeProjections', {'request': request});
    return stream.items;
  }

  /// Subscribe to complete Session state replacements.
  Stream<Object?> observeState(Map<String, Object?> request) {
    final stream = _mux.open('session/observeState', {'request': request});
    return stream.items;
  }

  /// Verify one path through the composed filesystem and open it on the Host desktop.
  Future<Object?> openWorkspacePath(Map<String, Object?> request) {
    return _rpc.call('session/openWorkspacePath', {'request': request});
  }

  /// Read one cold-safe, message-aligned Session history page.
  Future<Object?> page(Map<String, Object?> request) {
    return _rpc.call('session/page', {'request': request});
  }

  /// Read exact projections, returning cached hints only when migration is required.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> projections(Map<String, Object?> request) {
    return _rpc.call('session/projections', {'request': request});
  }

  /// Admit one prompt after explicitly resuming its Session.
  Future<Object?> prompt(Map<String, Object?> request) {
    return _rpc.call('session/prompt', {'request': request});
  }

  /// Rename one Session after explicitly resuming it.
  Future<Object?> rename(Map<String, Object?> request) {
    return _rpc.call('session/rename', {'request': request});
  }

  /// Search visible Session content without resuming an Agent. A non-owner receives only the hits whose Session `allows()` admits; `hasMore` describes the bounded result before that filtering.
  Future<Object?> search(Map<String, Object?> request) {
    return _rpc.call('session/search', {'request': request});
  }

  /// Select one Session-local model after explicitly resuming the Session; save the default in the background.
  Future<Object?> selectModel(Map<String, Object?> request) {
    return _rpc.call('session/selectModel', {'request': request});
  }

  /// Read passive Session state.
  Future<Object?> state(Map<String, Object?> request) {
    return _rpc.call('session/state', {'request': request});
  }

  /// Mutate one still-pending queue occurrence, resuming a cold Agent first.
  Future<Object?> updateQueue(Map<String, Object?> request) {
    return _rpc.call('session/updateQueue', {'request': request});
  }

  /// Wait for Session quiescence or pending input with bounded assistant output.
  Future<Object?> wait(Map<String, Object?> request) {
    return _rpc.call('session/wait', {'request': request});
  }

  /// Query current file handlers on the serving desktop without activating an Agent.
  Future<Object?> workspacePathApplications(Map<String, Object?> request) {
    return _rpc.call('session/workspacePathApplications', {'request': request});
  }

}
