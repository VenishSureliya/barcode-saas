import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

const String _devId = '00000000-0000-0000-0000-0000000000d1';
const String _devEmail = 'dev@stockly.test';

final LinkedAccount _dev = demoLinkedAccount(_devId, _devEmail);

List<LinkedAccount> _twoAccounts() => <LinkedAccount>[
  demoLinkedAccount(demoAccount.id, 'venish@shop.test'),
  _dev,
];

void main() {
  test('the vault keeps its order and drops a broken entry', () async {
    final MemorySecrets secrets = MemorySecrets();
    final LinkedAccountsStore store = LinkedAccountsStore(secrets);

    expect(await store.read(), isEmpty);

    final LinkedAccount first = demoLinkedAccount('a', 'a@shop.test');
    final LinkedAccount second = demoLinkedAccount('b', 'b@shop.test');
    await store.write(<LinkedAccount>[first, second]);

    final List<LinkedAccount> read = await store.read();
    expect(read.map((LinkedAccount account) => account.userId), <String>[
      'a',
      'b',
    ]);
    expect(read.first.label, 'a@shop.test');

    // A half-written entry, or one from an older build, must not hide the rest.
    await secrets.write(
      LinkedAccountsStore.storageKey,
      '[{"userId":"c"}, 42, {"userId":"d","session":"{}"}]',
    );
    expect(
      (await store.read()).map((LinkedAccount account) => account.userId),
      <String>['d'],
    );
  });

  test('a linked account is labelled from its own email', () {
    expect(demoLinkedAccount('a', 'dev@stockly.in').initials, 'D');
    expect(demoLinkedAccount('a', 'venish.s@stockly.in').initials, 'VS');
    expect(
      const LinkedAccount(userId: 'a', email: null, sessionJson: '{}').label,
      'This account',
    );
  });

  testWidgets('the switcher lists every account and switches to one', (
    WidgetTester tester,
  ) async {
    final FakeAccountSessions sessions = FakeAccountSessions(
      currentUserId: demoAccount.id,
    );
    await tester.pumpWidget(
      signedInApp(_app(), linked: _twoAccounts(), sessions: sessions),
    );
    await tester.pumpAndSettle();

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel(RegExp('^Account, ')).first);
    await tester.pumpAndSettle();

    expect(find.text('Accounts'), findsOneWidget);
    expect(find.text('venish@shop.test'), findsOneWidget);
    expect(find.text(_devEmail), findsOneWidget);
    expect(find.text('Signed in on this device.'), findsNothing);

    await tester.tap(find.bySemanticsLabel('Switch to $_devEmail'));
    await tester.pumpAndSettle();
    handle.dispose();

    expect(sessions.recovered, hasLength(1));
    expect(sessions.currentUserId, _devId);
    expect(find.text('Accounts'), findsNothing);
  });

  testWidgets('adding an account keeps the live session and can be cancelled', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel(RegExp('^Account, ')).first);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add another account'));
    await tester.pumpAndSettle();

    expect(find.text('Add an account'), findsOneWidget);
    expect(find.textContaining('stays signed in'), findsOneWidget);

    await tester.tap(find.text('Back to venish@shop.test'));
    await tester.pumpAndSettle();
    handle.dispose();

    expect(find.text('Add an account'), findsNothing);
    expect(find.text('Needs restocking'), findsOneWidget);
  });

  testWidgets('the account page hosts appearance and app updates', (
    WidgetTester tester,
  ) async {
    const UpdateManifest manifest = UpdateManifest(
      versionName: '0.5.0',
      versionCode: 30,
      apkUrl: 'https://example.com/stockly.apk',
      sha256:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      notes: 'Manage is one page',
      sizeBytes: 17720902,
    );
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      signedInApp(
        _app(),
        updateStatus: const UpdateStatus(
          phase: UpdatePhase.available,
          current: InstalledVersion(name: '0.4.9', code: 27),
          manifest: manifest,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel(RegExp('^Account, ')).first);
    await tester.pumpAndSettle();
    handle.dispose();

    expect(find.text('Appearance'), findsOneWidget);
    expect(find.text('App update'), findsOneWidget);
    expect(find.textContaining('Version 0.5.0+30'), findsOneWidget);
    expect(find.text('Download and install'), findsOneWidget);

    final BuildContext page = tester.element(find.text('Appearance'));
    expect(ProviderScope.containerOf(page).read(darkModeProvider), isFalse);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(
      ProviderScope.containerOf(tester.element(find.text('Appearance')))
          .read(darkModeProvider),
      isTrue,
    );
    // The top bar no longer has the theme shortcut.
    expect(find.byIcon(LucideIcons.moon), findsNothing);
    expect(find.byIcon(LucideIcons.sun), findsNothing);
  });

  testWidgets('a non-developer has no way into the console', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.tap(find.bySemanticsLabel(RegExp('^Account, ')).first);
    await tester.pumpAndSettle();
    handle.dispose();

    expect(find.text('Accounts'), findsOneWidget);
    expect(find.text('Developer console'), findsNothing);
  });

  testWidgets('a console address does not open for a non-developer', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(signedInApp(_app(), consoleRequested: true));
    await tester.pumpAndSettle();

    expect(find.text('Directory'), findsNothing);
    expect(find.text('Needs restocking'), findsOneWidget);
  });

  testWidgets('a developer opens the console and every rail row is full width', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      signedInApp(_app(), developer: true, consoleRequested: true),
    );
    await tester.pumpAndSettle();

    expect(find.text('No businesses yet'), findsOneWidget);

    final SemanticsHandle handle = tester.ensureSemantics();
    final Size businesses = tester.getSize(
      find.bySemanticsLabel('Businesses').first,
    );
    final Size leave = tester.getSize(find.bySemanticsLabel('Leave requests'));
    handle.dispose();

    // The row spans the whole 248 px rail, inset by 12 px on each side for the
    // painted surface. Both rows match, so navigation reads as rows rather than
    // as chips sized to their own labels.
    expect(businesses.width, 248);
    expect(leave.width, businesses.width);
    expect(businesses.height, greaterThanOrEqualTo(48));
  });
}
