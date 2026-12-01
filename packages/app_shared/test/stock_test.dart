import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/widgets/inventory/stock_dialog.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One recorded movement, in the order the dialog sent it.
typedef _Movement = ({String kind, double qty, String outlet, String? note});

class _FakeRepository extends TenancyRepository {
  _FakeRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          // The dialog is what is under test; an auth refresh timer would
          // outlive the widget tree and fail the test binding.
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final List<_Movement> movements = <_Movement>[];
  final List<String> created = <String>[];
  bool failNextStock = false;

  @override
  Future<String> createProduct({
    required String businessId,
    required ProductDraft draft,
  }) async {
    created.add(draft.name);
    return 'new-product';
  }

  @override
  Future<void> recordStock({
    required String businessId,
    required String outletId,
    required String productId,
    required String kind,
    required double qty,
    int? costPaise,
    String? note,
  }) async {
    if (failNextStock) {
      failNextStock = false;
      throw const TenancyFailure('The server said no.');
    }
    movements.add((kind: kind, qty: qty, outlet: outletId, note: note));
  }
}

Widget _stockApp(_FakeRepository repo, Product product) => ProviderScope(
  overrides: [
    tenancyRepositoryProvider.overrideWithValue(repo),
    businessIdProvider.overrideWithValue(demoBusinessId),
    roleProvider.overrideWithValue(BusinessRole.owner),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    stockLevelsProvider.overrideWith((Ref ref) async => demoStock),
  ],
  child: ShadApp(
    theme: AppTheme.light(),
    home: Builder(
      builder: (BuildContext context) => ShadButton(
        onPressed: () => showShadDialog<void>(
          context: context,
          builder: (BuildContext context) => StockDialog(product: product),
        ),
        child: const ButtonLabel('Open stock'),
      ),
    ),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open stock'));
  await tester.pumpAndSettle();
}

Widget _inventoryApp(_FakeRepository repo) => ProviderScope(
  overrides: [
    tenancyRepositoryProvider.overrideWithValue(repo),
    accountProvider.overrideWith(
      (Ref ref) => Stream<Account?>.value(demoAccount),
    ),
    sessionProvider.overrideWith((Ref ref) async => demoSession),
    myJoinRequestsProvider.overrideWith(
      (Ref ref) async => const <JoinRequest>[],
    ),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    teamProvider.overrideWith((Ref ref) async => demoTeam),
    productsProvider.overrideWith((Ref ref) async => demoProducts),
    stockLevelsProvider.overrideWith((Ref ref) async => demoStock),
    joinRequestsProvider.overrideWith((Ref ref) async => const <JoinRequest>[]),
    changeRequestsProvider.overrideWith(
      (Ref ref) async => const <ChangeRequest>[],
    ),
    myChangeRequestsProvider.overrideWith(
      (Ref ref) async => const <ChangeRequest>[],
    ),
    businessKeysProvider.overrideWith((Ref ref) async => const <BusinessKey>[]),
    dashboardProvider.overrideWith((Ref ref) async => demoDashboard),
  ],
  child: ShadApp(theme: AppTheme.light(), home: const InventoryScreen()),
);

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('a movement needs an outlet before it can be saved', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    // Two outlets, so neither is assumed.
    expect(find.text('Main Road'), findsOneWidget);
    expect(find.text('Station Road'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Pick the outlet the stock is at.'), findsOneWidget);
    expect(repo.movements, isEmpty);
  });

  testWidgets('received stock is a purchase in the chosen outlet', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    await tester.tap(find.text('Main Road'));
    await tester.pumpAndSettle();
    expect(find.text('3 pc on hand here now'), findsOneWidget);

    await tester.enterText(find.byType(ShadInput).first, '7');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.kind, 'purchase');
    expect(repo.movements.single.qty, 7);
    expect(repo.movements.single.outlet, demoOutletId);
  });

  testWidgets('damage leaves as a negative waste movement', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    await tester.tap(find.text('Main Road'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Damaged or lost'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, '2');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.kind, 'waste');
    expect(repo.movements.single.qty, -2);
  });

  testWidgets('more cannot leave than is on the shelf', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    await tester.tap(find.text('Main Road'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Damaged or lost'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, '9');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(
      find.text('There are only 3 here, so that much cannot leave.'),
      findsOneWidget,
    );
    expect(repo.movements, isEmpty);
  });

  testWidgets('a new product can carry its opening stock', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_inventoryApp(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(ShadInput, 'Product name'),
      'Paper Cups',
    );
    await tester.enterText(find.widgetWithText(ShadInput, 'SKU'), 'CU-1');
    await tester.enterText(find.widgetWithText(ShadInput, 'Price ₹'), '120');
    await tester.enterText(find.widgetWithText(ShadInput, 'Cost ₹'), '70');
    await tester.enterText(
      find.widgetWithText(ShadInput, 'Opening stock'),
      '4',
    );

    // Two outlets: the opening count has to say where the goods are.
    await tester.tap(find.text('Station Road'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repo.created, <String>['Paper Cups']);
    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.kind, 'purchase');
    expect(repo.movements.single.qty, 4);
    expect(repo.movements.single.outlet, demoSecondOutletId);
    expect(repo.movements.single.note, 'Opening stock');
  });

  testWidgets('a stock failure keeps the product and retries the stock', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final _FakeRepository repo = _FakeRepository()..failNextStock = true;

    await tester.pumpWidget(_inventoryApp(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(ShadInput, 'Product name'),
      'Paper Cups',
    );
    await tester.enterText(find.widgetWithText(ShadInput, 'SKU'), 'CU-1');
    await tester.enterText(find.widgetWithText(ShadInput, 'Price ₹'), '120');
    await tester.enterText(find.widgetWithText(ShadInput, 'Cost ₹'), '70');
    await tester.enterText(
      find.widgetWithText(ShadInput, 'Opening stock'),
      '4',
    );
    await tester.tap(find.text('Station Road'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    // The product exists; saying so and saving again must not add it twice.
    expect(
      find.textContaining('The product is saved, but its stock was not'),
      findsOneWidget,
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(repo.created, <String>['Paper Cups']);
    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.qty, 4);
  });
}
