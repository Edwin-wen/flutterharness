import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harness_mobile/src/platform/credential_store.dart';

/// A store whose availability the test controls.
final class FakeStore implements CredentialStore {
  FakeStore({this.failure, this.label = 'fake'});

  /// Thrown by every operation when set, to simulate a missing platform channel.
  final Object? failure;
  final String label;

  PairingRecord? record;
  int writes = 0;
  int clears = 0;

  @override
  String get protectionLabel => label;

  @override
  Future<PairingRecord?> read() async {
    final error = failure;
    if (error != null) throw error;
    return record;
  }

  @override
  Future<void> write(PairingRecord value) async {
    final error = failure;
    if (error != null) throw error;
    writes++;
    record = value;
  }

  @override
  Future<void> clear() async {
    clears++;
    record = null;
  }
}

void main() {
  group('PairingRecord', () {
    test('round-trips the whole launch line', () {
      const record = PairingRecord(launchUrl: 'http://10.0.0.5:3080/?token=abc');
      final decoded = PairingRecord.fromJson(jsonDecode(jsonEncode(record.toJson())));
      // The URL is stored whole so a restore cannot rebuild a combination that
      // never existed.
      expect(decoded!.launchUrl, 'http://10.0.0.5:3080/?token=abc');
    });

    test('rejects a malformed record instead of returning a bad one', () {
      expect(PairingRecord.fromJson(null), isNull);
      expect(PairingRecord.fromJson(<String, Object?>{}), isNull);
      expect(PairingRecord.fromJson({'launchUrl': ''}), isNull);
      expect(PairingRecord.fromJson({'launchUrl': 42}), isNull);
    });

    test('never prints the token', () {
      const record = PairingRecord(launchUrl: 'http://h/?token=SECRET');
      // A log line with an owner credential in it is a real disclosure.
      expect(record.toString(), isNot(contains('SECRET')));
      expect(record.toString(), isNot(contains('http')));
    });
  });

  group('FileCredentialStore', () {
    late Directory dir;
    late FileCredentialStore store;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('dsh_cred_');
      store = FileCredentialStore(directory: dir);
    });

    tearDown(() => dir.deleteSync(recursive: true));

    test('writes and reads back', () async {
      await store.write(const PairingRecord(launchUrl: 'http://h:1/?token=t'));
      final read = await store.read();
      expect(read!.launchUrl, 'http://h:1/?token=t');
    });

    test('returns null when nothing was stored', () async {
      expect(await store.read(), isNull);
    });

    test('a corrupted record is dropped rather than crashing the launch',
        () async {
      File('${dir.path}/dsh_pairing.json').writeAsStringSync('{not json');
      // Decoding failures must not brick startup: the user can simply pair again.
      expect(await store.read(), isNull);
      expect(File('${dir.path}/dsh_pairing.json').existsSync(), isFalse);
    });

    test('clear removes the file', () async {
      await store.write(const PairingRecord(launchUrl: 'http://h/?token=t'));
      await store.clear();
      expect(await store.read(), isNull);
    });

    test('states plainly that it is not hardware protected', () {
      // The UI shows this; claiming Keychain-grade protection here would mislead.
      expect(store.protectionLabel, contains('私有文件'));
    });
  });

  group('TieredCredentialStore', () {
    test('uses the secure tier when it works', () async {
      final secure = FakeStore(label: 'secure');
      final fallback = FakeStore(label: 'file');
      final store = TieredCredentialStore(secure: secure, fallback: fallback);

      await store.write(const PairingRecord(launchUrl: 'http://h/?token=t'));
      expect(secure.writes, 1);
      expect(fallback.writes, 0);
      expect(store.protectionLabel, 'secure');
    });

    test('falls back when the secure channel is missing', () async {
      final secure = FakeStore(failure: MissingPluginException('no impl'));
      final fallback = FakeStore(label: 'file');
      final store = TieredCredentialStore(secure: secure, fallback: fallback);

      // OpenHarmony has no flutter_secure_storage, so this is the real path there.
      await store.write(const PairingRecord(launchUrl: 'http://h/?token=t'));
      expect(fallback.writes, 1);
      expect(store.protectionLabel, 'file');
    });

    test('falls back when the platform throws a PlatformException', () async {
      final secure = FakeStore(failure: PlatformException(code: 'boom'));
      final fallback = FakeStore(label: 'file');
      final store = TieredCredentialStore(secure: secure, fallback: fallback);

      final read = await store.read();
      expect(read, isNull);
      expect(store.protectionLabel, 'file');
    });

    test('clear empties both tiers so an upgrade cannot resurrect a token',
        () async {
      final secure = FakeStore(label: 'secure');
      final fallback = FakeStore(label: 'file');
      final store = TieredCredentialStore(secure: secure, fallback: fallback);

      await store.clear();
      expect(secure.clears, 1);
      // The fallback is cleared even when the secure tier answered, because a
      // previous install may have written there.
      expect(fallback.clears, 1);
    });

    test('resolves once and reuses the tier', () async {
      final secure = FakeStore(label: 'secure');
      final store = TieredCredentialStore(secure: secure, fallback: FakeStore());
      await store.resolve();
      await store.resolve();
      expect(store.active, same(secure));
    });
  });
}
