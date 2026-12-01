/// Reads Harness Remote method descriptors and emits Dart.
///
/// ## Why not execute the descriptor
///
/// `lib/typert.host.js` is an ES module full of Zod calls. Running it would need
/// the Host's exact dependency graph, and would break whenever its internals
/// change. We only need the `jsonSchema` literals, so we scan the text instead.
///
/// ## The gaps are the interesting part
///
/// 776 of ~846 descriptor sites carry a `jsonSchema`; the rest carry
/// `jsonSchemaError` explaining why the generator could not express the type
/// (dictionaries with unconstrained values, `void` results). Those are not bugs
/// to work around silently: each becomes a weakly-typed stub that still compiles
/// and still documents the Host's own explanation.
library;

import 'dart:convert';
import 'dart:io';

/// One Remote endpoint as the generator sees it.
final class Endpoint {
  Endpoint({
    required this.namespace,
    required this.method,
    required this.description,
    required this.isStream,
    required this.parameters,
    required this.resultSchema,
    required this.resultError,
  });

  final String namespace;
  final String method;
  final String description;

  /// True when the Host returns a stream rather than a single value.
  final bool isStream;

  /// Named parameters, in declaration order.
  final List<EndpointParameter> parameters;

  /// Result JSON Schema, or null when the generator could not express it.
  final Map<String, Object?>? resultSchema;

  /// The Host's own reason for an inexpressible result, when present.
  final String? resultError;

  String get endpoint => '$namespace/$method';

  /// A Dart method name: lowerCamel, unique within the namespace.
  String get dartMethod {
    final parts = method.split(RegExp(r'[^A-Za-z0-9]+'));
    if (parts.length == 1) return method;
    return parts.first + parts.skip(1).map(_capitalise).join();
  }

  static String _capitalise(String value) =>
      value.isEmpty ? value : value[0].toUpperCase() + value.substring(1);
}

/// One named parameter of an endpoint.
final class EndpointParameter {
  EndpointParameter({
    required this.name,
    required this.description,
    required this.schema,
  });

  final String name;
  final String description;
  final Map<String, Object?>? schema;

  /// Dart parameter name, camelCased and safe as an identifier.
  String get dartName {
    if (name == '_request') return 'request';
    return name;
  }
}

/// Result of scanning one package.
final class PackageScan {
  PackageScan(this.packageName, this.endpoints, this.skipped);

  final String packageName;
  final List<Endpoint> endpoints;

  /// Endpoint names skipped because they could not be parsed at all.
  final List<String> skipped;
}

/// Scan every installed package's `lib/typert.host.js`.
///
/// Returns packages in the order found; callers sort for stable output.
List<PackageScan> scanHostPackages(String installDir) {
  final root = Directory(installDir);
  if (!root.existsSync()) {
    throw ArgumentError.value(installDir, 'installDir', 'not a directory');
  }
  final scans = <PackageScan>[];
  for (final entity in root.listSync()) {
    if (entity is! Directory) continue;
    final descriptor = File('${entity.path}/lib/typert.host.js');
    if (!descriptor.existsSync()) continue;
    final scan = scanDescriptorFile(
      descriptor.readAsStringSync(),
      packageName: entity.uri.pathSegments.where((s) => s.isNotEmpty).last,
    );
    if (scan.endpoints.isNotEmpty) scans.add(scan);
  }
  scans.sort((a, b) => a.packageName.compareTo(b.packageName));
  return scans;
}

/// Scan one descriptor file's text.
PackageScan scanDescriptorFile(String source, {required String packageName}) {
  final endpoints = <Endpoint>[];
  final skipped = <String>[];

  // Endpoints are object keys of the form `'ns/method': {`. A key without a
  // slash is not an endpoint (the descriptor has a few such metadata keys).
  final keyPattern = RegExp(r"""'([A-Za-z_$][\w$.-]*/[A-Za-z_$][\w$.-]*)':\s*\{""");
  final matches = keyPattern.allMatches(source).toList();

  for (var i = 0; i < matches.length; i++) {
    final match = matches[i];
    final key = match.group(1)!;
    // The body runs to the next endpoint key, or to the end of the file.
    final bodyStart = match.end;
    final bodyEnd = i + 1 < matches.length ? matches[i + 1].start : source.length;
    final body = source.substring(bodyStart, bodyEnd);

    final slash = key.indexOf('/');
    final namespace = key.substring(0, slash);
    final method = key.substring(slash + 1);

    final endpoint = _parseEndpointBody(
      body,
      namespace: namespace,
      method: method,
    );
    if (endpoint == null) {
      skipped.add(key);
    } else {
      endpoints.add(endpoint);
    }
  }
  return PackageScan(packageName, endpoints, skipped);
}

Endpoint? _parseEndpointBody(
  String body, {
  required String namespace,
  required String method,
}) {
  // An endpoint body must declare `service:` near the start. Checking the whole
  // body would also accept forwarded-event entries, whose payloads mention
  // `service` in prose and whose keys look identical (`turn/start`).
  if (!_servicePattern.hasMatch(body)) return null;
  // Endpoints also carry an invocation descriptor; event entries never do.
  if (!body.contains('invocation:')) return null;

  final description = _firstStringAfter(body, 'description:') ?? '';
  final isStream = RegExp(r"""mode:\s*'stream'""").hasMatch(body);

  // Parameters are the `parameters: [...]` array; each entry has a name and a
  // strict codec schema.
  final parameters = <EndpointParameter>[];
  final parametersMatch = RegExp(r'parameters:\s*\[').firstMatch(body);
  if (parametersMatch != null) {
    final arrayText = _balancedSlice(body, parametersMatch.end - 1, '[', ']');
    if (arrayText != null) {
      for (final entry in _splitTopLevel(arrayText, ',')) {
        if (!entry.contains('name:')) continue;
        final name = _firstStringAfter(entry, 'name:');
        if (name == null) continue;
        final schema = _extractStrictJsonSchema(entry);
        parameters.add(EndpointParameter(
          name: name,
          description: _firstStringAfter(entry, 'description:') ?? '',
          schema: schema,
        ));
      }
    }
  }

  // The result block: prefer the strict schema, fall back to the error text.
  final resultIndex = body.lastIndexOf('result:');
  final resultBody = resultIndex >= 0 ? body.substring(resultIndex) : '';
  final resultSchema = _extractStrictJsonSchema(resultBody);
  final resultError = _firstStringAfter(resultBody, 'jsonSchemaError:');

  return Endpoint(
    namespace: namespace,
    method: method,
    description: description,
    isStream: isStream,
    parameters: parameters,
    resultSchema: resultSchema,
    resultError: resultError,
  );
}

/// Matches a `service:` key whose value is a quoted string.
final RegExp _servicePattern = RegExp("service:\\s*['\"]");

/// Find `jsonSchema: {...}` or a `strictCodec: { ... jsonSchema: {...} }` in
/// [text] and decode the first object literal.
Map<String, Object?>? _extractStrictJsonSchema(String text) {
  // A strict codec is preferred: it is the shape the Host actually validates.
  final strictIndex = text.indexOf('strictCodec:');
  final searchIn = strictIndex >= 0 ? text.substring(strictIndex) : text;
  final schemaIndex = searchIn.indexOf('jsonSchema:');
  if (schemaIndex < 0) return null;
  final braceAt = searchIn.indexOf('{', schemaIndex);
  if (braceAt < 0) return null;
  final literal = _balancedSlice(searchIn, braceAt, '{', '}');
  if (literal == null) return null;
  return _decodeSchemaLiteral(literal);
}

/// Decode a JSON object literal that may contain Zod `.describe('...')` calls.
Map<String, Object?>? _decodeSchemaLiteral(String literal) {
  var cleaned = literal.replaceAll(RegExp(r"""\.describe\(\s*'(?:[^'\\]|\\.)*'\s*\)"""), '');
  cleaned = cleaned.replaceAll(RegExp(r'''\.describe\(\s*"(?:[^"\\]|\\.)*"\s*\)'''), '');
  try {
    final decoded = jsonDecode(cleaned);
    return decoded is Map<String, Object?> ? decoded : null;
  } on FormatException {
    return null;
  }
}

/// Slice a balanced bracket region starting at [start].
String? _balancedSlice(String text, int start, String open, String close) {
  if (start < 0 || start >= text.length || text[start] != open) return null;
  var depth = 0;
  var inSingle = false;
  var inDouble = false;
  for (var i = start; i < text.length; i++) {
    final char = text[i];
    final previous = i > 0 ? text[i - 1] : '';
    if (char == "'" && !inDouble && previous != r'\') inSingle = !inSingle;
    if (char == '"' && !inSingle && previous != r'\') inDouble = !inDouble;
    if (inSingle || inDouble) continue;
    if (char == open) depth++;
    if (char == close) {
      depth--;
      if (depth == 0) return text.substring(start, i + 1);
    }
  }
  return null;
}

/// Split on [separator] at bracket depth zero.
List<String> _splitTopLevel(String text, String separator) {
  final parts = <String>[];
  var depth = 0;
  var start = 0;
  var inSingle = false;
  var inDouble = false;
  for (var i = 0; i < text.length; i++) {
    final char = text[i];
    final previous = i > 0 ? text[i - 1] : '';
    if (char == "'" && !inDouble && previous != r'\') inSingle = !inSingle;
    if (char == '"' && !inSingle && previous != r'\') inDouble = !inDouble;
    if (inSingle || inDouble) continue;
    if (char == '{' || char == '[' || char == '(') depth++;
    if (char == '}' || char == ']' || char == ')') depth--;
    if (char == separator && depth == 0) {
      parts.add(text.substring(start, i));
      start = i + 1;
    }
  }
  if (start < text.length) parts.add(text.substring(start));
  return parts;
}

/// Read the first quoted string following [marker].
String? _firstStringAfter(String text, String marker) {
  final index = text.indexOf(marker);
  if (index < 0) return null;
  final quoteAt = text.indexOf("'", index + marker.length);
  if (quoteAt < 0) return null;
  final end = text.indexOf("'", quoteAt + 1);
  if (end < 0) return null;
  return text.substring(quoteAt + 1, end);
}
