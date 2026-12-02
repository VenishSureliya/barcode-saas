import 'package:app_shared/app_shared.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeGateway implements PermissionGateway {
  _FakeGateway([this.grants = const <String, PermissionGrant>{}]);

  final Map<String, PermissionGrant> grants;
  final List<String> requested = <String>[];

  @override
  Future<PermissionGrant> status(String id) async =>
      grants[id] ?? PermissionGrant.denied;

  @override
  Future<void> request(String id) async => requested.add(id);
}

const AppPermission _old = AppPermission(
  id: 'oldPermission',
  title: 'Allow something old',
  reason: 'An older permission.',
);

const AppPermission _new = AppPermission(
  id: 'newPermission',
  title: 'Allow something new',
  reason: 'A permission this update adds.',
);

Future<void> _pump(
  WidgetTester tester, {
  PermissionGateway? gateway,
  List<AppPermission> permissions = AppPermission.required,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [permissionGatewayProvider.overrideWithValue(gateway)],
      child: ShadApp(
        theme: AppTheme.light(),
        home: PermissionGate(
          permissions: permissions,
          child: const Text('signed in'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  testWidgets('a fresh install is asked once and "Not now" is remembered', (
    WidgetTester tester,
  ) async {
    final _FakeGateway gateway = _FakeGateway();
    await _pump(tester, gateway: gateway);

    expect(find.text(AppPermission.installUpdates.title), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();

    expect(gateway.requested, isEmpty);
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        PermissionStore.storageKey,
      ),
      <String>[AppPermission.installUpdates.id],
    );

    // A new launch in the same state does not ask again.
    await _pump(tester, gateway: gateway);
    expect(find.text(AppPermission.installUpdates.title), findsNothing);
  });

  testWidgets('Allow opens the system screen for the permission', (
    WidgetTester tester,
  ) async {
    final _FakeGateway gateway = _FakeGateway();
    await _pump(tester, gateway: gateway);

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(gateway.requested, <String>[AppPermission.installUpdates.id]);
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        PermissionStore.storageKey,
      ),
      contains(AppPermission.installUpdates.id),
    );
  });

  testWidgets('a permission that is already allowed is not offered', (
    WidgetTester tester,
  ) async {
    final _FakeGateway gateway = _FakeGateway(<String, PermissionGrant>{
      AppPermission.installUpdates.id: PermissionGrant.granted,
    });
    await _pump(tester, gateway: gateway);

    expect(find.text(AppPermission.installUpdates.title), findsNothing);
    expect(gateway.requested, isEmpty);
  });

  testWidgets('a permission added by an update is asked for on its own', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      PermissionStore.storageKey: <String>[_old.id],
    });
    final _FakeGateway gateway = _FakeGateway();
    await _pump(
      tester,
      gateway: gateway,
      permissions: const <AppPermission>[_old, _new],
    );

    expect(find.text(_old.title), findsNothing);
    expect(find.text(_new.title), findsOneWidget);

    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();

    expect(gateway.requested, <String>[_new.id]);
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        PermissionStore.storageKey,
      ),
      <String>[_new.id, _old.id],
    );
  });

  testWidgets('a permission the native side does not know is skipped', (
    WidgetTester tester,
  ) async {
    final _FakeGateway gateway = _FakeGateway(<String, PermissionGrant>{
      AppPermission.installUpdates.id: PermissionGrant.unsupported,
    });
    await _pump(tester, gateway: gateway);

    expect(find.text(AppPermission.installUpdates.title), findsNothing);
  });

  testWidgets('there is no ask where there is no Android manifest', (
    WidgetTester tester,
  ) async {
    await _pump(tester, gateway: null);

    expect(find.text(AppPermission.installUpdates.title), findsNothing);
    expect(find.text('signed in'), findsOneWidget);
  });
}
