import 'package:app_shared/app_shared.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Stands in for the platform keystore, with the one failure mode that matters:
/// an entry that cannot be read yet.
class _FakeSecretStore implements SecretStore {
  _FakeSecretStore({this.failing = false});

  final Map<String, String> entries = <String, String>{};
  bool failing;

  @override
  Future<bool> contains(String key) async => entries.containsKey(key);

  @override
  Future<String?> read(String key) async {
    if (failing) throw Exception('keystore unavailable');
    return entries[key];
  }

  @override
  Future<void> write(String key, String value) async => entries[key] = value;

  @override
  Future<void> delete(String key) async => entries.remove(key);
}

/// The plaintext store the SDK used before this change.
class _FakeLocalStorage extends LocalStorage {
  _FakeLocalStorage([this.value]);

  String? value;
  bool removed = false;

  @override
  Future<void> initialize() async {}

  @override
  Future<bool> hasAccessToken() async => value != null;

  @override
  Future<String?> accessToken() async => value;

  @override
  Future<void> removePersistedSession() async {
    removed = true;
    value = null;
  }

  @override
  Future<void> persistSession(String persistSessionString) async =>
      value = persistSessionString;
}

void main() {
  const String key = 'sb-vvudnoln-auth-token';

  test('the storage key matches the one the Supabase SDK uses', () {
    expect(
      sessionStorageKey('https://vvudnolnlddzeiybcjbq.supabase.co'),
      'sb-vvudnolnlddzeiybcjbq-auth-token',
    );
  });

  test('a session is written to and read from the keystore', () async {
    final _FakeSecretStore store = _FakeSecretStore();

    await SecureSessionStorage(
      store: store,
      legacy: _FakeLocalStorage(),
      key: key,
    ).initialize();

    final SecureSessionStorage storage = SecureSessionStorage(
      store: store,
      legacy: _FakeLocalStorage(),
      key: key,
    );
    await storage.persistSession('{"access_token":"a"}');

    expect(store.entries[key], '{"access_token":"a"}');
    expect(await storage.hasAccessToken(), isTrue);
    expect(await storage.accessToken(), '{"access_token":"a"}');
  });

  test('signing out empties the keystore and the old plaintext copy', () async {
    final _FakeSecretStore store = _FakeSecretStore();
    final _FakeLocalStorage legacy = _FakeLocalStorage('old');
    final SecureSessionStorage storage = SecureSessionStorage(
      store: store,
      legacy: legacy,
      key: key,
    );
    await storage.initialize();

    await storage.removePersistedSession();

    expect(store.entries, isEmpty);
    expect(legacy.value, isNull);
    expect(await storage.hasAccessToken(), isFalse);
  });

  test(
    'an upgrade moves the plaintext token and deletes the original',
    () async {
      final _FakeSecretStore store = _FakeSecretStore();
      final _FakeLocalStorage legacy = _FakeLocalStorage(
        '{"refresh_token":"r"}',
      );

      await SecureSessionStorage(
        store: store,
        legacy: legacy,
        key: key,
      ).initialize();

      expect(store.entries[key], '{"refresh_token":"r"}');
      expect(legacy.value, isNull);
      expect(legacy.removed, isTrue);
    },
  );

  test(
    'a token already in the keystore wins over a stale plaintext one',
    () async {
      final _FakeSecretStore store = _FakeSecretStore()
        ..entries[key] = 'current';
      final _FakeLocalStorage legacy = _FakeLocalStorage('stale');

      await SecureSessionStorage(
        store: store,
        legacy: legacy,
        key: key,
      ).initialize();

      expect(store.entries[key], 'current');
      expect(legacy.value, isNull);
    },
  );

  test('an unreadable keystore means "signed out", not a crash', () async {
    final _FakeSecretStore store = _FakeSecretStore(failing: true);
    final SecureSessionStorage storage = SecureSessionStorage(
      store: store,
      legacy: _FakeLocalStorage(),
      key: key,
    );

    await storage.initialize();

    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);
  });
}
