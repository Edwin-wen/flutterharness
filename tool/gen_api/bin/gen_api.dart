import 'dart:io';

import 'package:gen_api/descriptor_reader.dart';
import 'package:gen_api/emitter.dart';

/// Generate Dart APIs from an installed Harness Host.
///
/// Usage:
///   dart run tool/gen_api/bin/gen_api.dart --install-dir <dsh node_modules/@deepseek-ai>
///   dart run tool/gen_api/bin/gen_api.dart --stats
Future<void> main(List<String> argv) async {
  final options = _parse(argv);
  final installDir = options['install-dir'];
  if (installDir == null) {
    stderr.writeln('usage: gen_api --install-dir <path> [--stats] [--out <dir>]');
    exit(64);
  }

  final scans = scanHostPackages(installDir);
  var endpointCount = 0;
  var withSchema = 0;
  var withoutSchema = 0;

  for (final scan in scans) {
    endpointCount += scan.endpoints.length;
    for (final endpoint in scan.endpoints) {
      if (endpoint.resultSchema != null) {
        withSchema++;
      } else {
        withoutSchema++;
      }
    }
    if (options.containsKey('stats')) {
      stdout.writeln(
        '${scan.packageName}: ${scan.endpoints.length} endpoints'
        '${scan.skipped.isEmpty ? '' : ' (${scan.skipped.length} unparsed)'}',
      );
    }
  }

  final outDir = options['out'];
  if (outDir != null) {
    final target = Directory('$outDir/namespaces')..createSync(recursive: true);
    var files = 0;
    for (final scan in scans) {
      // Group by namespace: one class per Remote namespace, not per package.
      final byNamespace = <String, List<Endpoint>>{};
      for (final endpoint in scan.endpoints) {
        byNamespace.putIfAbsent(endpoint.namespace, () => <Endpoint>[]).add(endpoint);
      }
      for (final entry in byNamespace.entries) {
        final file = File('${target.path}/${entry.key}.g.dart');
        // Namespaces can be split across packages; merge rather than overwrite.
        final existing = file.existsSync() ? file.readAsStringSync() : '';
        if (existing.isEmpty) {
          file.writeAsStringSync(emitNamespace(entry.key, entry.value));
          files++;
        }
      }
    }
    // The app imports one public entry point, never lib/src paths, so the
    // internal layout can change on regeneration without touching callers.
    final stems = <String>[];
    for (final scan in scans) {
      for (final endpoint in scan.endpoints) {
        if (!stems.contains(endpoint.namespace)) stems.add(endpoint.namespace);
      }
    }
    stems.sort();
    final index = StringBuffer()
      ..writeln('// GENERATED — do not edit by hand.')
      ..writeln('/// Generated Remote namespace clients.')
      ..writeln('///')
      ..writeln('/// Public entry point: import this, never `src/generated/...`.')
      ..writeln('library;')
      ..writeln();
    for (final stem in stems) {
      index.writeln("export 'src/generated/namespaces/$stem.g.dart';");
    }
    File('$outDir/generated.dart').writeAsStringSync(index.toString());
    stdout.writeln('wrote $files namespace files + generated.dart to $outDir');
  }

  stdout.writeln('');
  stdout.writeln('packages : ${scans.length}');
  stdout.writeln('endpoints: $endpointCount');
  stdout.writeln('typed    : $withSchema');
  stdout.writeln('weak     : $withoutSchema  (jsonSchemaError / void results)');
}

Map<String, String> _parse(List<String> argv) {
  final options = <String, String>{};
  for (var i = 0; i < argv.length; i++) {
    final arg = argv[i];
    if (!arg.startsWith('--')) continue;
    final key = arg.substring(2);
    final next = i + 1 < argv.length ? argv[i + 1] : null;
    if (next == null || next.startsWith('--')) {
      options[key] = 'true';
    } else {
      options[key] = next;
      i++;
    }
  }
  return options;
}
