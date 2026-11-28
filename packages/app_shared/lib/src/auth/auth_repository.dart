import 'package:supabase_flutter/supabase_flutter.dart';

import 'session.dart';

/// Something the person can fix, in words they can act on.
class AuthFailure implements Exception {
  const AuthFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// The only place in the app that speaks Supabase.
///
/// Screens call these methods and show [AuthFailure.message]; no widget ever
/// handles a [PostgrestException] or an [AuthException].
class AuthRepository {
  AuthRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  /// Signed out is `null`. Replays the session restored from disk, so a cold
  /// start does not flash the sign-in screen for a returning employee.
  Stream<Account?> get accounts => _auth.onAuthStateChange.map(
    (AuthState state) => switch (state.session?.user.email) {
      null => null,
      final String email => Account(email: email),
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

  /// Null means the person is signed in but has not joined a shop yet.
  Future<Membership?> membership() async {
    final User? user = _auth.currentUser;
    if (user == null) return null;

    return _guard(() async {
      final Map<String, dynamic>? profile = await _client
          .from('profiles')
          .select('org_id, full_name, role')
          .eq('id', user.id)
          .maybeSingle();
      if (profile == null) return null;

      final Map<String, dynamic>? org = await _client
          .from('orgs')
          .select('name')
          .eq('id', profile['org_id'] as String)
          .maybeSingle();

      return Membership(
        orgId: profile['org_id'] as String,
        orgName: org?['name'] as String? ?? 'Your shop',
        fullName: profile['full_name'] as String,
        role: MemberRole.parse(profile['role']),
      );
    });
  }

  /// First run: creates the shop and makes the caller its owner. The function
  /// refuses if the caller already has a membership, so it cannot be replayed.
  Future<void> createOrg({
    required String shopName,
    required String ownerName,
  }) => _guard(
    () => _client.rpc(
      'create_org',
      params: <String, Object?>{'org_name': shopName, 'owner_name': ownerName},
    ),
  );

  /// Joins an existing shop with a one-time code from its owner.
  Future<void> claimInvite({required String code, required String name}) =>
      _guard(
        () => _client.rpc(
          'claim_invite',
          params: <String, Object?>{'invite_code': code, 'member_name': name},
        ),
      );

  /// A code a teammate can redeem once, valid for 14 days.
  Future<String> createInvite({
    required String orgId,
    MemberRole role = MemberRole.staff,
    String? email,
  }) => _guard(() async {
    final Map<String, dynamic> row = await _client
        .from('invites')
        .insert(<String, Object?>{
          'org_id': orgId,
          'role': role.name,
          if (email != null && email.trim().isNotEmpty) 'email': email.trim(),
        })
        .select('code')
        .single();
    return row['code'] as String;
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
