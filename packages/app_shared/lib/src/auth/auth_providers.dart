import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_repository.dart';
import 'session.dart';

/// The initialised Supabase client. Only touched once the backend started.
final Provider<SupabaseClient> supabaseProvider = Provider<SupabaseClient>(
  (Ref ref) => Supabase.instance.client,
);

final Provider<AuthRepository> authRepositoryProvider =
    Provider<AuthRepository>(
      (Ref ref) => AuthRepository(ref.watch(supabaseProvider)),
    );

/// Signed out is `null`. Emits the restored session first, so a returning
/// employee goes straight to the dashboard.
final StreamProvider<Account?> accountProvider = StreamProvider<Account?>(
  (Ref ref) => ref.watch(authRepositoryProvider).accounts,
);

/// `null` while signed in but not yet a member of any shop.
final FutureProvider<Membership?> membershipProvider =
    FutureProvider<Membership?>((Ref ref) async {
      final Account? account = await ref.watch(accountProvider.future);
      if (account == null) return null;
      return ref.watch(authRepositoryProvider).membership();
    });
