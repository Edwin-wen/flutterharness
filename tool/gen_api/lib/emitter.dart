/// Emits Dart source from scanned endpoints.
///
/// Output policy: one thin, mechanical class per Remote namespace. No
/// convenience wrappers live in generated code — those belong in a hand-written
/// facade — so regenerating always produces a clean diff and never discards
/// human edits.
library;

import 'descriptor_reader.dart';

/// Dart type for a JSON Schema node, plus whether it needs a helper model.
final class DartType {
  const DartType(this.name, {this.needsModel = false, this.modelName});

  final String name;
  final bool needsModel;
  final String? modelName;
}

/// Emit one namespace client class.
///
/// Weak endpoints (no schema) are emitted with `Map<String, Object?>` and the
/// Host's own `jsonSchemaError` text in the doc comment, so a caller can see why
/// the type is loose without opening the descriptor.
String emitNamespace(String namespace, List<Endpoint> endpoints) {
  final buffer = StringBuffer();
  final className = '${_pascalCase(namespace)}Api';

  buffer.writeln('// GENERATED — do not edit by hand.');
  buffer.writeln('// Source: Host Typert descriptors. Regenerate with tool/gen_api.');
  buffer.writeln('// ignore_for_file: unused_element');
  buffer.writeln();
  final needsUnary = endpoints.any((endpoint) => !endpoint.isStream);
  final needsMux = endpoints.any((endpoint) => endpoint.isStream);
  if (needsUnary) buffer.writeln("import '../../transport/unary_rpc.dart';");
  if (needsMux) {
    // `MuxConnection` lives in mux_connection.dart, `RemoteStream` in mux.dart.
    buffer.writeln("import '../../transport/mux.dart';");
    buffer.writeln("import '../../transport/mux_connection.dart';");
  }
  buffer.writeln();
  buffer.writeln('/// Remote namespace `$namespace`.');
  buffer.writeln('class $className {');
  final hasStream = endpoints.any((endpoint) => endpoint.isStream);
  final hasUnary = endpoints.any((endpoint) => !endpoint.isStream);
  final positional = <String>[
    if (hasUnary) 'this._rpc',
    if (hasStream) 'this._mux',
  ].join(', ');
  buffer.writeln('  $className($positional);');
  if (hasUnary) {
    buffer.writeln();
    buffer.writeln('  final UnaryRpc _rpc;');
  }
  if (hasStream) {
    buffer.writeln();
    buffer.writeln('  final MuxConnection _mux;');
  }
  buffer.writeln();

  for (final endpoint in endpoints) {
    _emitEndpoint(buffer, namespace, endpoint);
  }

  buffer.writeln('}');
  return buffer.toString();
}

void _emitEndpoint(StringBuffer buffer, String namespace, Endpoint endpoint) {
  final returnType = endpoint.isStream
      ? 'RemoteStream'
      : _resultTypeName(endpoint);

  // Doc comment: the Host's description, then any type caveat.
  if (endpoint.description.isNotEmpty) {
    buffer.writeln('  /// ${endpoint.description}');
  }
  if (endpoint.resultSchema == null && endpoint.resultError != null) {
    buffer.writeln('  ///');
    buffer.writeln('  /// Weakly typed: ${endpoint.resultError}');
  }

  final params = endpoint.parameters
      .map((parameter) => 'Map<String, Object?> ${parameter.dartName}')
      .join(', ');

  buffer.writeln('  $returnType ${endpoint.dartMethod}($params) {');

  if (endpoint.isStream) {
    final args = endpoint.parameters.isEmpty
        ? 'const <String, Object?>{}'
        : '{${endpoint.parameters.map((p) => "'${p.name}': ${p.dartName}").join(', ')}}';
    buffer.writeln("    return _mux.open('${endpoint.endpoint}', $args);");
  } else {
    final args = endpoint.parameters.isEmpty
        ? 'const <String, Object?>{}'
        : '{${endpoint.parameters.map((p) => "'${p.name}': ${p.dartName}").join(', ')}}';
    buffer.writeln("    return _rpc.call('${endpoint.endpoint}', $args);");
  }
  buffer.writeln('  }');
  buffer.writeln();
}

String _resultTypeName(Endpoint endpoint) => 'Future<Object?>';

String _pascalCase(String value) {
  final parts = value.split(RegExp(r'[^A-Za-z0-9]+')).where((p) => p.isNotEmpty);
  return parts.map((part) => part[0].toUpperCase() + part.substring(1)).join();
}
