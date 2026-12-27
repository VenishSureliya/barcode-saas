import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../feedback.dart';
import 'auth_providers.dart';
import 'session_storage.dart';

/// One account this device can switch to without typing a password again.
///
/// Supabase holds one session at a time, so a link is the SDK's own session
/// JSON - access token, refresh token and user. Keeping several means the
/// switcher can hand the SDK a session it already owns instead of asking for
/// credentials whenever the person changes account.
@immutable
class LinkedAccount {
  const LinkedAccount({
    required this.userId,
    required this.email,
    required this.sessionJson,
  });

  final String userId;
  final String? email;

  /// `jsonEncode(session.toJson())`, the shape `recoverSession` reads.
  final String sessionJson;

  String get label => email ?? 'This account';

  /// `DS` for "dev@stockly.shop": the same two letters the sidebar avatar
  /// shows for a person, derived from the only identity the switcher holds.
  String get initials {
    final String source = email ?? '';
    final String name = source.contains('@') ? source.split('@').first : source;
    final List<String> parts = name
        .split(RegExp(r'[._+\-]'))
        .where((String part) => part.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '?';
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return (parts.first.substring(0, 1) + parts[1].substring(0, 1))
        .toUpperCase();
  }

  Map<String, Object?> toJson() => <String, Object?>{
    'userId': userId,
    'email': email,
    'session': sessionJson,
  };

  /// Null instead of an exception: a vault written by an older build, or a
  /// half-written entry, must not stop the app from starting.
  static LinkedAccount? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final Object? id = raw['userId'];
    final Object? session = raw['session'];
    if (id is! String || id.isEmpty) return null;
    if (session is! String || session.isEmpty) return null;
    final Object? email = raw['email'];
    return LinkedAccount(
      userId: id,
      email: email is String && email.isNotEmpty ? email : null,
      sessionJson: session,
    );
  }
}

/// The linked accounts, as one record on the device.
class LinkedAccountsStore {
  LinkedAccountsStore(this._secrets);

  static const String storageKey = 'gstock.accounts.v1';

  final SecretStore _secrets;

  Future<List<LinkedAccount>> read() async {
    try {
      final String? raw = await _secrets.read(storageKey);
      if (raw == null || raw.isEmpty) return const <LinkedAccount>[];
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List) return const <LinkedAccount>[];
      return <LinkedAccount>[
        for (final Object? entry in decoded)
          if (LinkedAccount.fromJson(entry) case final LinkedAccount account)
            account,
      ];
    } on Object {
      // A keystore that will not open is the same as no linked accounts: the
      // person signs in again rather than the app refusing to start.
      return const <LinkedAccount>[];
    }
  }

  Future<void> write(List<LinkedAccount> accounts) => _secrets.write(
    storageKey,
    jsonEncode(<Object?>[for (final LinkedAccount a in accounts) a.toJson()]),
  );
}

/// Browser storage. A page can read its own `localStorage`, so this is no less
/// safe than the session token the SDK already keeps there; a phone keeps both
/// in the Keystore instead.
class PreferencesStore implements SecretStore {
  Future<SharedPreferences> get _prefs => SharedPreferences.getInstance();

  @override
  Future<bool> contains(String key) async => (await _prefs).containsKey(key);

  @override
  Future<String?> read(String key) async => (await _prefs).getString(key);

  @override
  Future<void> write(String key, String value) async =>
      (await _prefs).setString(key, value);

  @override
  Future<void> delete(String key) async => (await _prefs).remove(key);
}

/// Where links are written: the Keystore on a phone, `localStorage` on web.
final Provider<SecretStore> accountSecretStoreProvider = Provider<SecretStore>(
  (Ref ref) => kIsWeb ? PreferencesStore() : KeychainStore(),
);

final Provider<LinkedAccountsStore> linkedAccountsStoreProvider =
    Provider<LinkedAccountsStore>(
      (Ref ref) => LinkedAccountsStore(ref.watch(accountSecretStoreProvider)),
    );

/// The three things the switcher needs from Supabase Auth, behind one seam so a
/// widget test can switch accounts without a network.
abstract interface class AccountSessions {
  /// Sign-ins, sign-outs and rotated refresh tokens.
  Stream<AuthState> get changes;

  /// The account the SDK is using right now.
  String? get currentUserId;

  /// Ends the current session, server-side as well as on this device.
  Future<void> signOut();

  /// Hands the SDK a session this device already holds.
  Future<void> recover(String sessionJson);
}

class SupabaseAccountSessions implements AccountSessions {
  SupabaseAccountSessions(this._client);

  final SupabaseClient _client;

  @override
  Stream<AuthState> get changes => _client.auth.onAuthStateChange;

  @override
  String? get currentUserId => _client.auth.currentUser?.id;

  @override
  Future<void> signOut() => _client.auth.signOut();

  @override
  Future<void> recover(String sessionJson) =>
      _client.auth.recoverSession(sessionJson);
}

final Provider<AccountSessions> accountSessionsProvider =
    Provider<AccountSessions>(
      (Ref ref) => SupabaseAccountSessions(ref.watch(supabaseProvider)),
    );

/// Which accounts this device has signed into, newest first.
///
/// Every auth event is also a chance to refresh the stored token: the SDK
/// rotates its refresh token, and a stale copy in the vault is the difference
/// between switching back silently and being asked for the password again.
class LinkedAccounts extends AsyncNotifier<List<LinkedAccount>> {
  late LinkedAccountsStore _store;
  late AccountSessions _sessions;
  late Future<List<LinkedAccount>> _ready;
  Future<void> _tail = Future<void>.value();
  bool _disposed = false;

  @override
  Future<List<LinkedAccount>> build() {
    _store = ref.watch(linkedAccountsStoreProvider);
    _sessions = ref.watch(accountSessionsProvider);
    _disposed = false;
    ref.onDispose(() => _disposed = true);

    _ready = _store.read();
    final StreamSubscription<AuthState> subscription = _sessions.changes.listen(
      (AuthState state) => _queue(() => _remember(state.session)),
    );
    ref.onDispose(subscription.cancel);

    return _ready;
  }

  /// Writes are serialised: two auth events close together would otherwise
  /// both read the same list and one would overwrite the other.
  void _queue(Future<void> Function() task) {
    _tail = _tail.then((_) => task()).catchError((Object _) {
      // A failed write must not poison every later one.
    });
  }

  Future<void> _remember(Session? session) async {
    if (session == null) return;
    final List<LinkedAccount> current = await _ready;
    final LinkedAccount entry = LinkedAccount(
      userId: session.user.id,
      email: session.user.email,
      sessionJson: jsonEncode(session.toJson()),
    );
    final List<LinkedAccount> next = <LinkedAccount>[
      entry,
      ...current.where((LinkedAccount a) => a.userId != entry.userId),
    ];
    await _store.write(next);
    _ready = Future<List<LinkedAccount>>.value(next);
    if (!_disposed) state = AsyncData<List<LinkedAccount>>(next);
  }

  /// Makes [account] the one the SDK is using.
  ///
  /// The account being left was kept current by its own auth events, including
  /// every rotated refresh token, so it does not need saving again here.
  Future<void> activate(LinkedAccount account) async {
    await _tail;

    try {
      await _sessions.recover(account.sessionJson);
    } on AuthException catch (error) {
      if (_isDeadToken(error)) {
        // The entry is unusable; drop it if the device lets us write.
        try {
          await forget(account.userId);
        } on Object {
          // Still report the switch failure, not the write failure.
        }
      }
      throw AccountSwitchFailure(_switchingMessage(error, account));
    } on Object {
      throw const AccountSwitchFailure(
        'Cannot reach the server. Check your connection and try again.',
      );
    }

    if (_sessions.currentUserId != account.userId) {
      throw AccountSwitchFailure(
        '${account.label} could not be restored. Sign in to it once more.',
      );
    }
  }

  Future<void> forget(String userId) async {
    final List<LinkedAccount> current = await _ready;
    final List<LinkedAccount> next = current
        .where((LinkedAccount a) => a.userId != userId)
        .toList(growable: false);
    await _store.write(next);
    _ready = Future<List<LinkedAccount>>.value(next);
    if (!_disposed) state = AsyncData<List<LinkedAccount>>(next);
  }

  /// Ends the current account. The other links stay signed in, and the most
  /// recent one takes over, so a person is never dropped on the sign-in form
  /// while another account is available.
  Future<void> signOutCurrent() async {
    final String? id = _sessions.currentUserId;
    final List<LinkedAccount> current = await _ready;
    final List<LinkedAccount> rest = current
        .where((LinkedAccount a) => a.userId != id)
        .toList(growable: false);
    await _store.write(rest);
    _ready = Future<List<LinkedAccount>>.value(rest);
    if (!_disposed) state = AsyncData<List<LinkedAccount>>(rest);

    // The SDK clears its session locally before the next account is recovered,
    // so the gate would otherwise flash the sign-in form in between.
    if (rest.isNotEmpty) ref.read(switchingAccountProvider.notifier).begin();
    try {
      try {
        await _sessions.signOut();
      } on Object {
        // The session is already gone locally; a server that cannot be
        // reached must not keep the person signed in on this device.
      }
      if (rest.isNotEmpty) await activate(rest.first);
    } finally {
      if (rest.isNotEmpty) ref.read(switchingAccountProvider.notifier).end();
    }
  }

  static bool _isDeadToken(AuthException error) {
    final String message = error.message.toLowerCase();
    return message.contains('refresh token') ||
        message.contains('session expired') ||
        message.contains('session missing');
  }

  static String _switchingMessage(AuthException error, LinkedAccount account) {
    if (_isDeadToken(error)) {
      return '${account.label} needs a fresh sign-in.';
    }
    if (error.message.toLowerCase().contains('fetch')) {
      return 'Cannot reach the server. Check your connection and try again.';
    }
    return readFailureMessage(
      error,
      fallback:
          'Could not switch accounts. Check your connection and try again.',
    );
  }
}

final AsyncNotifierProvider<LinkedAccounts, List<LinkedAccount>>
linkedAccountsProvider =
    AsyncNotifierProvider<LinkedAccounts, List<LinkedAccount>>(
      LinkedAccounts.new,
    );

/// Something the person can fix, in words they can act on.
class AccountSwitchFailure implements Exception {
  const AccountSwitchFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// True while the sign-in form is collecting a second account. The current
/// session stays alive underneath, so cancelling returns to it unchanged.
class AddAccount extends Notifier<bool> {
  @override
  bool build() => false;

  void start() => state = true;

  void cancel() => state = false;
}

final NotifierProvider<AddAccount, bool> addAccountProvider =
    NotifierProvider<AddAccount, bool>(AddAccount.new);

/// True while one account replaces another. The outgoing session is gone for a
/// moment; this keeps the gate on its splash instead of on the sign-in form.
class SwitchingAccount extends Notifier<bool> {
  @override
  bool build() => false;

  void begin() => state = true;

  void end() => state = false;
}

final NotifierProvider<SwitchingAccount, bool> switchingAccountProvider =
    NotifierProvider<SwitchingAccount, bool>(SwitchingAccount.new);
