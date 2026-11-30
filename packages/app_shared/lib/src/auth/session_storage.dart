import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The key Supabase has always written its session to. Kept byte-identical to
/// the SDK's own default so an upgrade can find, move and delete the old copy.
String sessionStorageKey(String supabaseUrl) {
  final String project = Uri.parse(supabaseUrl).host.split('.').first;
  return 'sb-$project-auth-token';
}

/// The four calls the session needs from the platform. Small on purpose: the
/// real implementation is a plugin, and tests should not need one.
abstract interface class SecretStore {
  Future<bool> contains(String key);
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Android Keystore / iOS Keychain, through `flutter_secure_storage`.
///
/// On Android this is AES-256 with the key in the hardware-backed Keystore, so
/// the token is useless if the file is copied off the device. On iOS the entry
/// is `first_unlock_this_device`: readable after the first unlock, never
/// synced to another device through iCloud.
class KeychainStore implements SecretStore {
  KeychainStore([FlutterSecureStorage? storage])
    : _storage =
          storage ??
          const FlutterSecureStorage(
            iOptions: IOSOptions(
              accessibility: KeychainAccessibility.first_unlock_this_device,
            ),
          );

  final FlutterSecureStorage _storage;

  @override
  Future<bool> contains(String key) => _storage.containsKey(key: key);

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Supabase's session, kept in the platform keystore instead of
/// `SharedPreferences`.
///
/// The SDK default writes the refresh token to plain preferences, where a
/// rooted phone, a backup or a forensic tool can read it. A refresh token is a
/// long-lived key to the shop's data, so it belongs where the OS will not hand
/// it over.
class SecureSessionStorage extends LocalStorage {
  SecureSessionStorage({
    required this.store,
    required this.legacy,
    required this.key,
  });

  final SecretStore store;

  /// Where previous builds kept the token: plaintext `SharedPreferences`.
  final LocalStorage legacy;

  final String key;

  bool _migrated = false;

  @override
  Future<void> initialize() async {
    if (_migrated) return;
    _migrated = true;
    try {
      await legacy.initialize();
      if (await store.contains(key)) {
        // Already migrated; drop a second copy if one reappeared.
        await legacy.removePersistedSession();
        return;
      }
      final String? previous = await legacy.accessToken();
      if (previous != null && previous.isNotEmpty) {
        await store.write(key, previous);
      }
      await legacy.removePersistedSession();
    } on Exception {
      // A keystore that is temporarily unavailable must not brick startup:
      // the app falls back to asking for a sign-in, and the next persist
      // writes to the keystore once it answers.
    }
  }

  @override
  Future<bool> hasAccessToken() async {
    try {
      return await store.contains(key);
    } on Exception {
      return false;
    }
  }

  @override
  Future<String?> accessToken() async {
    try {
      return await store.read(key);
    } on Exception {
      return null;
    }
  }

  @override
  Future<void> removePersistedSession() async {
    await store.delete(key);
    await legacy.removePersistedSession();
  }

  @override
  Future<void> persistSession(String persistSessionString) =>
      store.write(key, persistSessionString);
}

/// Where Supabase keeps its session on this platform.
///
/// Browsers have no equivalent: anything the page can decrypt, the page's own
/// scripts can decrypt too, so a compile-time "secure" web store is theatre.
/// Web keeps the SDK default and is protected by the CSP in `web/_headers`
/// instead; `docs/SECURITY.md` records that trade.
LocalStorage platformSessionStorage(String supabaseUrl) {
  final String key = sessionStorageKey(supabaseUrl);
  final SharedPreferencesLocalStorage plain = SharedPreferencesLocalStorage(
    persistSessionKey: key,
  );
  if (kIsWeb) return plain;
  return SecureSessionStorage(store: KeychainStore(), legacy: plain, key: key);
}
