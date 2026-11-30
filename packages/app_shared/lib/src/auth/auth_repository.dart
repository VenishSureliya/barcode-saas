import 'package:app_core/app_core.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide Session;

import 'session.dart';

/// Something the person can fix, in words they can act on.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The only place in the app that speaks Supabase Auth.
///
/// Screens call these methods and show [AuthFailure.message]; no widget ever
/// handles a [PostgrestException] or an [AuthException].
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  /// Signed out is `null`. Replays the session restored from disk, so a cold
  /// start does not flash the sign-in screen for a returning person.
  Stream<Account?> get accounts => _auth.onAuthStateChange.map(
    (AuthState state) => switch (state.session?.user) {
      null => null,
      final User user => Account(id: user.id, email: user.email),
    },
  );

  Future<void> signIn({required String email, required String password}) =>
      _guard(
        () => _auth.signInWithPassword(email: email.trim(), password: password),
      );

  /// True when a session came back, false when the project still wants the
  /// confirmation email clicked first.
  Future<bool> signUp({required String email, required String password}) async {
    final AuthResponse response = await _guard(
      () => _auth.signUp(email: email.trim(), password: password),
    );
    return response.session != null;
  }

  Future<void> signOut() => _guard(() => _auth.signOut());

  /// The person and every business they can act in.
  ///
  /// A signed-in account that has never joined anything still returns a
  /// [Session] with an empty list: that is the onboarding case, not an error.
  Future<Session?> session() async {
    final User? user = _auth.currentUser;
    if (user == null) return null;

    return _guard(() async {
      final Map<String, dynamic>? profile = await _client
          .from('profiles')
          .select('full_name')
          .eq('id', user.id)
          .maybeSingle();

      final List<Map<String, dynamic>> rows = await _client
          .from('memberships')
          .select('business_id, role')
          .eq('user_id', user.id)
          .eq('active', true);

      final List<Membership> memberships = <Membership>[];
      if (rows.isNotEmpty) {
        final List<String> ids = rows
            .map((Map<String, dynamic> row) => row['business_id'] as String)
            .toList();

        final List<Map<String, dynamic>> businesses = await _client
            .from('businesses')
            .select('id, name')
            .inFilter('id', ids)
            .order('name');

        for (final Map<String, dynamic> business in businesses) {
          final String id = business['id'] as String;
          final Map<String, dynamic> row = rows.firstWhere(
            (Map<String, dynamic> candidate) => candidate['business_id'] == id,
          );
          memberships.add(
            Membership(
              businessId: id,
              businessName: business['name'] as String,
              role: BusinessRole.parse(row['role']),
            ),
          );
        }
      }

      return Session(
        account: Account(id: user.id, email: user.email),
        fullName:
            profile?['full_name'] as String? ?? _nameFromEmail(user.email),
        memberships: memberships,
      );
    });
  }

  /// First business: the caller becomes its owner, and it starts with one
  /// outlet so they can sell before opening a second shop.
  Future<String> createBusiness({
    required String businessName,
    required String ownerName,
    String? firstOutlet,
  }) => _guard(() async {
    final Object? result = await _client.rpc(
      'create_business',
      params: <String, Object?>{
        'business_name': businessName,
        'owner_name': ownerName,
        'first_outlet': firstOutlet,
      },
    );
    final Map<String, dynamic> row = _asMap(result);
    return row['business_id'] as String;
  });

  /// Redeems a one-time key. The result is a request, not a membership: an
  /// owner of that business still has to approve it.
  Future<JoinOutcome> redeemKey({required String code, required String name}) =>
      _guard(() async {
        final Object? result = await _client.rpc(
          'redeem_business_key',
          params: <String, Object?>{'key_code': code, 'member_name': name},
        );
        final Map<String, dynamic> row = _asMap(result);
        return JoinOutcome(
          requestId: row['request_id'] as String,
          businessId: row['business_id'] as String,
          businessName: row['business_name'] as String,
          role: BusinessRole.parse(row['role']),
        );
      });

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on AuthFailure {
      rethrow;
    } on AuthException catch (error) {
      throw AuthFailure(_readable(error.message));
    } on PostgrestException catch (error) {
      // `raise exception` text from the bootstrap functions arrives here.
      throw AuthFailure(error.message);
    } on Exception {
      throw const AuthFailure(
        'Cannot reach the server. Check your connection and try again.',
      );
    }
  }

  static Map<String, dynamic> _asMap(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map<Object?, Object?>) {
      return raw.map(
        (Object? key, Object? value) =>
            MapEntry<String, dynamic>('$key', value),
      );
    }
    throw const AuthFailure('The server answered in an unexpected shape.');
  }

  static String _nameFromEmail(String? email) {
    if (email == null || !email.contains('@')) return 'You';
    return email.split('@').first;
  }

  static String _readable(String raw) {
    final String message = raw.toLowerCase();
    if (message.contains('invalid login credentials')) {
      return 'Wrong email or password.';
    }
    if (message.contains('email not confirmed')) {
      return 'Confirm your email first - the link is in your inbox.';
    }
    if (message.contains('already registered')) {
      return 'That email already has an account. Sign in instead.';
    }
    if (message.contains('password should be at least')) {
      return 'Use at least 6 characters for the password.';
    }
    if (message.contains('unable to validate email') ||
        message.contains('invalid email')) {
      return 'That email address is not valid.';
    }
    if (message.contains('rate limit') || message.contains('too many')) {
      return 'Too many attempts. Wait a minute and try again.';
    }
    return raw;
  }
}

/// What a redeemed key produced.
class JoinOutcome {
  const JoinOutcome({
    required this.requestId,
    required this.businessId,
    required this.businessName,
    required this.role,
  });

  final String requestId;
  final String businessId;
  final String businessName;
  final BusinessRole role;
}
