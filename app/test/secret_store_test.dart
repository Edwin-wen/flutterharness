import 'dart:convert';
import 'dart:io';

import 'package:direct_llm/direct_llm.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/platform/credential_store.dart';
import 'package:harness_mobile/src/platform/repositories.dart';

import 'support/fake_secret_store.dart';

void main() {
  group('PairingRepository', () {
    test('round-trips the whole launch line', () async {
      final store = FakeSecretStore();
      final repo = PairingRepository(store: store);
      await repo.save('http://10.0.0.5:3080/?token=abc');
      // The URL is stored whole so a restore cannot rebuild a combination that
      // never existed.
      expect((await repo.read())!.launchUrl, 'http://10.0.0.5:3080/?token=abc');
      expect(store.values.keys, [SecretKeys.pairing]);
    });

    test('a corrupted record is dropped instead of crashing the launch',
        () async {
      final store = FakeSecretStore()..values[SecretKeys.pairing] = '{not json';
      final repo = PairingRepository(store: store);
      expect(await repo.read(), isNull);
      // Leaving it behind would fail the same way on every launch.
      expect(store.values.containsKey(SecretKeys.pairing), isFalse);
    });

    test('a record without a launchUrl is rejected', () async {
      final store = FakeSecretStore()..values[SecretKeys.pairing] = '{}';
      expect(await PairingRepository(store: store).read(), isNull);
    });

    test('never prints the token', () {
      const record = PairingRecord(launchUrl: 'http://h/?token=SECRET');
      expect(record.toString(), isNot(contains('SECRET')));
    });
  });

  group('DirectConfigRepository', () {
    test('round-trips url, key, model and options', () async {
      final store = FakeSecretStore();
      final repo = DirectConfigRepository(store: store);
      await repo.save(const DirectConfig(
        baseUrl: 'https://api.deepseek.com',
        apiKey: 'sk-secret',
        model: 'deepseek-flash',
        reasoningEffort: 'low',
        systemPrompt: 'be terse',
      ));

      final read = await repo.read();
      expect(read!.baseUrl, 'https://api.deepseek.com');
      expect(read.apiKey, 'sk-secret');
      expect(read.model, 'deepseek-flash');
      expect(read.reasoningEffort, 'low');
      expect(read.systemPrompt, 'be terse');
    });

    test('a config without a model is incomplete', () async {
      final store = FakeSecretStore()
        ..values[SecretKeys.direct] = jsonEncode({'baseUrl': 'https://x'});
      // Without a model the first request would fail with a provider error;
      // treating this as "not configured" is friendlier.
      expect(await DirectConfigRepository(store: store).read(), isNull);
    });

    test('the key never appears in toString', () {
      const config = DirectConfig(
        baseUrl: 'https://x',
        apiKey: 'sk-secret',
        model: 'm',
      );
      expect(config.toString(), isNot(contains('sk-secret')));
    });
  });

  group('FileSecretStore', () {
    late Directory dir;
    late FileSecretStore store;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('dsh_secret_');
      store = FileSecretStore(directory: dir);
    });

    tearDown(() => dir.deleteSync(recursive: true));

    test('keeps separate keys in separate files', () async {
      await store.write('a', '{"x":1}');
      await store.write('b', '{"y":2}');
      expect(await store.read('a'), '{"x":1}');
      expect(await store.read('b'), '{"y":2}');
      expect(dir.listSync().whereType<File>(), hasLength(2));
    });

    test('returns null when absent', () async {
      expect(await store.read('missing'), isNull);
    });

    test('a corrupted file is dropped', () async {
      File('${dir.path}/a.json').writeAsStringSync('not json');
      expect(await store.read('a'), isNull);
      expect(File('${dir.path}/a.json').existsSync(), isFalse);
    });

    test('delete removes only that key', () async {
      await store.write('a', '1');
      await store.write('b', '2');
      await store.delete('a');
      expect(await store.read('a'), isNull);
      expect(await store.read('b'), '2');
    });

    test('states plainly that it is not hardware protected', () {
      expect(store.protectionLabel, contains('私有文件'));
    });
  });

  group('TieredSecretStore', () {
    test('uses the secure tier when it works', () async {
      final secure = FakeSecretStore(label: 'secure');
      final fallback = FakeSecretStore(label: 'file');
      final store = TieredSecretStore(secure: secure, fallback: fallback);

      await store.write('k', 'v');
      expect(secure.writes, 1);
      expect(store.protectionLabel, 'secure');
    });

    test('falls back when the secure channel is missing', () async {
      final secure = FakeSecretStore(failure: MissingPluginException('no impl'));
      final fallback = FakeSecretStore(label: 'file');
      final store = TieredSecretStore(secure: secure, fallback: fallback);

      // OpenHarmony has no flutter_secure_storage, so this is the real path there.
      await store.write('k', 'v');
      expect(await store.read('k'), 'v');
      expect(store.protectionLabel, 'file');
    });

    test('falls back on a platform exception too', () async {
      final secure = FakeSecretStore(failure: PlatformException(code: 'boom'));
      final store = TieredSecretStore(secure: secure, fallback: FakeSecretStore(label: 'file'));
      expect(await store.read('k'), isNull);
      expect(store.protectionLabel, 'file');
    });

    test('delete clears both tiers so an upgrade cannot resurrect a secret',
        () async {
      final secure = FakeSecretStore(label: 'secure');
      final fallback = FakeSecretStore(label: 'file')
        ..values['k'] = 'old';
      final store = TieredSecretStore(secure: secure, fallback: fallback);

      await store.delete('k');
      // A previous install may have written to the other tier.
      expect(await fallback.read('k'), isNull);
    });

    test('resolves once and reuses the tier', () async {
      final secure = FakeSecretStore(label: 'secure');
      final store = TieredSecretStore(secure: secure, fallback: FakeSecretStore());
      await store.resolve();
      await store.resolve();
      expect(store.active, same(secure));
    });
  });
}
