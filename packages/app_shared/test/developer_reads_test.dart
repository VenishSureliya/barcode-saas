import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A repository that only counts the developer reads it was asked for.
///
/// Switching account changes the token before the console has unmounted, so a
/// read that starts with the new token but an old "this is a developer" answer
/// is a request the database will refuse.
class _CountingRepository extends TenancyRepository {
  _CountingRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  int directoryReads = 0;
  int leaveReads = 0;

  @override
  Future<List<BusinessDirectoryEntry>> developerDirectory() async {
    directoryReads++;
    return const <BusinessDirectoryEntry>[];
  }

  @override
  Future<List<LeaveRequest>> developerLeaveQueue() async {
    leaveReads++;
    return const <LeaveRequest>[];
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _CountingRepository repository;
  late bool developer;

  ProviderContainer container() => ProviderContainer(
    overrides: [
      tenancyRepositoryProvider.overrideWithValue(repository),
      amIPlatformAdminProvider.overrideWith((Ref ref) async => developer),
    ],
  );

  setUp(() {
    repository = _CountingRepository();
    developer = true;
  });

  test('a switch checks the account before reading the directory', () async {
    final ProviderContainer c = container();
    addTearDown(c.dispose);
    final ProviderSubscription<AsyncValue<List<BusinessDirectoryEntry>>> sub = c
        .listen(developerDirectoryProvider, (_, _) {});
    addTearDown(sub.close);

    await c.read(developerDirectoryProvider.future);
    expect(repository.directoryReads, 1);

    // What a switch does: the session changes, so both the answer and the read
    // it gates are refreshed. The answer arrives after this read starts.
    developer = false;
    c.invalidate(amIPlatformAdminProvider);
    c.invalidate(developerDirectoryProvider);

    expect(await c.read(developerDirectoryProvider.future), isEmpty);
    expect(
      repository.directoryReads,
      1,
      reason: 'the directory must not be read with the next account\'s token',
    );
  });

  test('a switch checks the account before reading the leave queue', () async {
    final ProviderContainer c = container();
    addTearDown(c.dispose);
    final ProviderSubscription<AsyncValue<List<LeaveRequest>>> sub = c.listen(
      developerLeaveQueueProvider,
      (_, _) {},
    );
    addTearDown(sub.close);

    await c.read(developerLeaveQueueProvider.future);
    expect(repository.leaveReads, 1);

    developer = false;
    c.invalidate(amIPlatformAdminProvider);
    c.invalidate(developerLeaveQueueProvider);

    expect(await c.read(developerLeaveQueueProvider.future), isEmpty);
    expect(repository.leaveReads, 1);
  });
}
