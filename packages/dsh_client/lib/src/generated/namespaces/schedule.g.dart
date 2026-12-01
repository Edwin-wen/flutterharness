// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `schedule`.
class ScheduleApi {
  ScheduleApi(this._rpc);

  final UnaryRpc _rpc;

  /// Read every Host task without a page bound or Session activation.
  Future<Object?> catalog() {
    return _rpc.call('schedule/catalog', const <String, Object?>{});
  }

  /// Create one task with a Host-generated identity for a human Remote caller.
  Future<Object?> create(Map<String, Object?> request) {
    return _rpc.call('schedule/create', {'request': request});
  }

  /// Delete every ended Host task, leaving active tasks armed. Ended tasks never schedule another delivery, so the removal changes no pending target and no timer is recomputed. Rows are enumerated and removed in one FIFO slot, so a delivery ordered behind this call ends its task after the enumeration rather than during it. The batch is one domain write: a normal failure rejects with every listed row still stored, while a backend `unknown-state` failure may have removed rows and quarantines the Host domain, so later schedule operations reject until the domain is reopened. A successful nonempty batch emits `schedule/changed` without Agent notices. A rejected batch announces `schedule/changed` because it does not establish which rows landed, and clients then re-read the catalog.
  Future<Object?> deleteInactive() {
    return _rpc.call('schedule/deleteInactive', const <String, Object?>{});
  }

  /// Read effective delivery limits without loading or activating a task.
  Future<Object?> deliveryLimits() {
    return _rpc.call('schedule/deliveryLimits', const <String, Object?>{});
  }

  /// Update or delete one task for a human Remote caller; an invalid patch rejects with `schedule/input-invalid`.
  ///
  /// Weakly typed: typert tool schema: selected union branches overlap or have no required discriminator
  Future<Object?> edit(Map<String, Object?> request) {
    return _rpc.call('schedule/edit', {'request': request});
  }

  /// Remote form of the target-based {@link ScheduleService.history}; an invalid limit rejects with `schedule/input-invalid`.
  ///
  /// Weakly typed: typert tool schema: selected union branches overlap or have no required discriminator
  Future<Object?> history(Map<String, Object?> request) {
    return _rpc.call('schedule/history', {'request': request});
  }

  /// Remote form of the shared Host-wide list.
  Future<Object?> list(Map<String, Object?> request) {
    return _rpc.call('schedule/list', {'request': request});
  }

  /// Deliver one task now without consuming or moving its scheduled occurrence; an archived destination Session rejects with `schedule/target-archived`.
  ///
  /// Weakly typed: typert tool schema: selected union branches overlap or have no required discriminator
  Future<Object?> run(Map<String, Object?> request) {
    return _rpc.call('schedule/run', {'request': request});
  }

  /// Read one task without activating its target Sessions.
  ///
  /// Weakly typed: typert tool schema: selected union branches overlap or have no required discriminator
  Future<Object?> view(Map<String, Object?> request) {
    return _rpc.call('schedule/view', {'request': request});
  }

}
