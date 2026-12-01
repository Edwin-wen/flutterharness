// GENERATED — do not edit by hand.
// Source: Host Typert descriptors. Regenerate with tool/gen_api.
// ignore_for_file: unused_element

import '../../transport/unary_rpc.dart';

/// Remote namespace `pluginManager`.
class PluginManagerApi {
  PluginManagerApi(this._rpc);

  final UnaryRpc _rpc;

  /// Stop an installation this manager owns and wait until its files are back.
  Future<Object?> cancelInstall(Map<String, Object?> requestId) {
    return _rpc.call('pluginManager/cancelInstall', {'requestId': requestId});
  }

  /// Read what a spec names before installing it.
  Future<Object?> inspect(Map<String, Object?> spec) {
    return _rpc.call('pluginManager/inspect', {'spec': spec});
  }

  /// Install a package using the same pnpm implementation as dsh plugin. GitHub repositories get a connection check bounded by githubConnectionTimeoutMs before pnpm starts; only network failures or timeouts stop installation, and a stop streams the check\
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> installBundle(Map<String, Object?> spec) {
    return _rpc.call('pluginManager/installBundle', {'spec': spec});
  }

  /// Read installed, installation-provided, and offline Official catalog bundles, plus selected non-bundle names. A dependency without a bundle patch is listed, as a `not-bundle` problem, only while it is selected.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> listBundles() {
    return _rpc.call('pluginManager/listBundles', const <String, Object?>{});
  }

  /// Read current plugins, including why a row cannot be changed through the profile patch.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> listPlugins() {
    return _rpc.call('pluginManager/listPlugins', const <String, Object?>{});
  }

  /// Read exact plugin-version exemptions saved in this profile.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> listVersionExemptions() {
    return _rpc.call('pluginManager/listVersionExemptions', const <String, Object?>{});
  }

  /// Read the published versions newer than an installed registry package\
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> listVersions(Map<String, Object?> name) {
    return _rpc.call('pluginManager/listVersions', {'name': name});
  }

  /// Read a bundle\
  Future<Object?> readBundleDetail(Map<String, Object?> name) {
    return _rpc.call('pluginManager/readBundleDetail', {'name': name});
  }

  /// Read the registries this manager asks: the configured first one, its fallbacks in order, and what pnpm\
  Future<Object?> registries() {
    return _rpc.call('pluginManager/registries', const <String, Object?>{});
  }

  /// Unload and remove a profile-owned bundle dependency through dsh plugin\
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> removeBundle(Map<String, Object?> name) {
    return _rpc.call('pluginManager/removeBundle', {'name': name});
  }

  /// Select or remove a bundle layer while retaining installed dependencies.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> setBundleEnabled(Map<String, Object?> name) {
    return _rpc.call('pluginManager/setBundleEnabled', {'name': name});
  }

  /// Persist a plugin entry\
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> setPluginEnabled(Map<String, Object?> id) {
    return _rpc.call('pluginManager/setPluginEnabled', {'id': id});
  }

  /// Grant or revoke one exact plugin/runtime exemption and reevaluate live plugins.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> setVersionExemption(Map<String, Object?> packageVersion) {
    return _rpc.call('pluginManager/setVersionExemption', {'packageVersion': packageVersion});
  }

  /// Replace an installed bundle with a newer version. A registry copy updates to `name@version`, checked on the registry first: it must exist, declare a bundle, and accept the running DSH version, or nothing changes. A Git copy updates to the Git spec `options.spec` names, which must pin a full commit of the repository directory the copy came from; with HMR, a network failure or timeout reaching its repository stops the update before anything changes. pnpm reads a Git package only while installing it, so its bundle and compatibility are checked then. Either target installation is undone, profile files and modules included, before its bundle loads unless it installs `name` at `version`. With HMR the installed version is removed, so its plugins stop, and the target is installed with the same selection; when that installation fails or is cancelled, the removed version is installed again: a registry copy from the registry it came from, a Git copy from its saved spec. Without HMR the target is installed over the running version and the result reports the restart.
  ///
  /// Weakly typed: typert tool schema: selected dictionaries require string keys and unconstrained JSON values
  Future<Object?> updateBundle(Map<String, Object?> name) {
    return _rpc.call('pluginManager/updateBundle', {'name': name});
  }

  /// Recover the result of an active installation without cancelling it.
  Future<Object?> waitForInstall(Map<String, Object?> requestId) {
    return _rpc.call('pluginManager/waitForInstall', {'requestId': requestId});
  }

}
