import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/dashboard/product_search.dart';
import 'package:app_shared/src/widgets/ui/async_content.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthException;

Widget _searchHost(List<Override> overrides) => signedInApp(
  ProviderScope(
    overrides: overrides,
    child: ShadApp(
      theme: AppTheme.light(),
      home: const ProductSearch(child: Text('dashboard child')),
    ),
  ),
);

bool _hasLiveRegion(WidgetTester tester, Finder child) {
  final Iterable<Semantics> ancestors = tester.widgetList<Semantics>(
    find.ancestor(of: child, matching: find.byType(Semantics)),
  );
  return ancestors.any((Semantics s) => s.properties.liveRegion ?? false);
}

class _ExplodingSessions extends FakeAccountSessions {
  _ExplodingSessions() : super(currentUserId: 'a');

  @override
  Future<void> recover(String sessionJson) async {
    throw AuthException('internal secret');
  }
}

void main() {
  testWidgets('AsyncContent hides raw read errors and keeps retry working', (
    WidgetTester tester,
  ) async {
    int retries = 0;
    final SemanticsHandle semantics = tester.ensureSemantics();

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: AsyncContent<String>(
          value: AsyncError<String>(
            StateError('internal secret'),
            StackTrace.current,
          ),
          builder: (String data) => Text(data),
          onRetry: () => retries++,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('internal secret'), findsNothing);
    expect(
      find.text(
        'Could not load this right now. Check your connection and try again.',
      ),
      findsOneWidget,
    );
    expect(
      _hasLiveRegion(tester, find.textContaining('Could not load')),
      isTrue,
    );

    await tester.tap(find.widgetWithText(ShadButton, 'Try again'));
    await tester.pump();
    expect(retries, 1);
    semantics.dispose();
  });

  testWidgets('a broken product route hides raw read errors', (
    WidgetTester tester,
  ) async {
    final GoRouter router = buildAppRouter(
      session: demoSession,
      member: demoMember,
      initialLocation: AppPath.product('p2'),
      chrome: (BuildContext context, Widget child) =>
          AppChrome(session: demoSession, member: demoMember, child: child),
    );

    await tester.pumpWidget(
      signedInApp(
        ProviderScope(
          overrides: [
            productsProvider.overrideWith(
              (Ref ref) async => throw StateError('internal secret'),
            ),
          ],
          child: ShadApp.router(theme: AppTheme.light(), routerConfig: router),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('That product could not be read'), findsOneWidget);
    expect(find.textContaining('internal secret'), findsNothing);
    expect(
      find.text(
        'Could not load this right now. Check your connection and try again.',
      ),
      findsOneWidget,
    );
  });

  test('a failed account switch hides the raw auth exception', () async {
    final LinkedAccount account = demoLinkedAccount('a', 'a@shop.test');
    final ProviderContainer container = ProviderContainer(
      overrides: fakeAccounts(
        linked: <LinkedAccount>[account],
        currentUserId: 'a',
        sessions: _ExplodingSessions(),
      ),
    );
    addTearDown(container.dispose);

    await container.read(linkedAccountsProvider.future);
    final LinkedAccounts accounts = container.read(
      linkedAccountsProvider.notifier,
    );

    try {
      await accounts.activate(account);
      fail('the switch should have failed');
    } on AccountSwitchFailure catch (error) {
      expect(error.message, isNot(contains('internal secret')));
      expect(
        error.message,
        'Could not switch accounts. Check your connection and try again.',
      );
    }
  });

  testWidgets('a failed catalogue read offers a web-safe retry', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final SemanticsHandle semantics = tester.ensureSemantics();
    int productReads = 0;
    int stockReads = 0;

    await tester.pumpWidget(
      _searchHost([
        productsProvider.overrideWith((Ref ref) async {
          productReads++;
          if (productReads == 1) throw StateError('internal secret');
          return demoProducts;
        }),
        stockLevelsProvider.overrideWith((Ref ref) async {
          stockReads++;
          return demoStock;
        }),
      ]),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pumpAndSettle();

    expect(find.textContaining('internal secret'), findsNothing);
    expect(find.textContaining('Pull down'), findsNothing);
    const String copy =
        'The catalogue could not be read. Check your connection and try again.';
    expect(find.text(copy), findsOneWidget);
    expect(_hasLiveRegion(tester, find.text(copy)), isTrue);

    final Finder retry = find.widgetWithText(ShadButton, 'Try again');
    expect(retry, findsOneWidget);
    expect(tester.getSize(retry).height, greaterThanOrEqualTo(48));

    final int stocksBefore = stockReads;
    await tester.tap(retry);
    await tester.pump();
    expect(find.text('Reading the catalogue…'), findsOneWidget);
    await tester.pumpAndSettle();

    expect(productReads, 2);
    expect(stockReads, greaterThan(stocksBefore));
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('loading and empty search states are live regions', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    final Completer<List<Product>> pending = Completer<List<Product>>();

    await tester.pumpWidget(
      _searchHost([productsProvider.overrideWith((Ref ref) => pending.future)]),
    );
    await tester.pump();
    await tester.enterText(find.byType(ShadInput).first, 'lamp');
    await tester.pump();

    expect(find.text('Reading the catalogue…'), findsOneWidget);
    expect(_hasLiveRegion(tester, find.text('Reading the catalogue…')), isTrue);

    pending.complete(demoProducts);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, 'zzz');
    await tester.pumpAndSettle();

    expect(find.text('No products match “zzz”.'), findsOneWidget);
    expect(
      _hasLiveRegion(tester, find.text('No products match “zzz”.')),
      isTrue,
    );
    semantics.dispose();
  });
}
