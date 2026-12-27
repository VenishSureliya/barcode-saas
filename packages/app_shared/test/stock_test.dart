import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/screens/manage_screen.dart';
import 'package:app_shared/src/widgets/inventory/product_form.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One recorded movement, in the order the form sent it.
typedef _Movement = ({String kind, double qty, String outlet, String? note});

/// One proposed product, as an employee sends it.
typedef _Proposal = ({
  ChangeKind kind,
  String? productId,
  ProductDraft? draft,
  OpeningStock? openingStock,
});

class _FakeRepository extends TenancyRepository {
  _FakeRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          // The form is what is under test; an auth refresh timer would outlive
          // the widget tree and fail the test binding.
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final List<_Movement> movements = <_Movement>[];
  final List<({String from, String to, double qty})> transfers =
      <({String from, String to, double qty})>[];
  final List<String> created = <String>[];
  final List<_Proposal> proposals = <_Proposal>[];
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
  Future<String> requestProductChange({
    required String businessId,
    required ChangeKind kind,
    String? productId,
    ProductDraft? draft,
    OpeningStock? openingStock,
  }) async {
    proposals.add((
      kind: kind,
      productId: productId,
      draft: draft,
      openingStock: openingStock,
    ));
    return 'request-1';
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

  @override
  Future<void> transferStock({
    required String productId,
    required String fromOutlet,
    required String toOutlet,
    required double qty,
    String? note,
  }) async {
    transfers.add((from: fromOutlet, to: toOutlet, qty: qty));
  }
}

/// The stock form at its own address, inside the app's router: after a save it
/// goes to the product page, so the page needs a router to go anywhere.
///
/// The product is resolved from the catalogue the same way it is in the app,
/// which also proves `/inventory/product/<id>/stock` is a real address.
Widget _stockApp(
  _FakeRepository repo,
  Product product, {
  BusinessRole role = BusinessRole.owner,
}) => ProviderScope(
  overrides: [
    tenancyRepositoryProvider.overrideWithValue(repo),
    businessIdProvider.overrideWithValue(demoBusinessId),
    roleProvider.overrideWithValue(role),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    stockLevelsProvider.overrideWith((Ref ref) async => demoStock),
    productsProvider.overrideWith((Ref ref) async => demoProducts),
    stockMovementsProvider.overrideWith(
      (Ref ref, String productId) async => const <StockMovement>[],
    ),
  ],
  child: ShadApp.router(
    theme: AppTheme.light(),
    routerConfig: buildAppRouter(
      session: demoSession,
      member: demoSession.memberships.first,
      initialLocation: AppPath.productStock(product.id),
      chrome: (BuildContext context, Widget child) => child,
    ),
  ),
);

Future<void> _open(WidgetTester tester) async {
  await tester.pumpAndSettle();
}

Widget _inventoryApp(
  _FakeRepository repo, {
  BusinessRole role = BusinessRole.owner,
  Widget home = const InventoryScreen(),
  List<ChangeRequest> changes = const <ChangeRequest>[],

  /// Set to the address of the page under test to mount it inside the app's
  /// router. A test that taps "Add product" needs somewhere for that to go.
  String? at,
}) => ProviderScope(
  overrides: [
    tenancyRepositoryProvider.overrideWithValue(repo),
    accountProvider.overrideWith(
      (Ref ref) => Stream<Account?>.value(demoAccount),
    ),
    sessionProvider.overrideWith((Ref ref) async => demoSession),
    roleProvider.overrideWithValue(role),
    businessIdProvider.overrideWithValue(demoBusinessId),
    myJoinRequestsProvider.overrideWith(
      (Ref ref) async => const <JoinRequest>[],
    ),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    teamProvider.overrideWith((Ref ref) async => demoTeam),
    productsProvider.overrideWith((Ref ref) async => demoProducts),
    stockLevelsProvider.overrideWith((Ref ref) async => demoStock),
    stockMovementsProvider.overrideWith(
      (Ref ref, String productId) async => const <StockMovement>[],
    ),
    joinRequestsProvider.overrideWith((Ref ref) async => const <JoinRequest>[]),
    changeRequestsProvider.overrideWith((Ref ref) async => changes),
    myChangeRequestsProvider.overrideWith(
      (Ref ref) async => const <ChangeRequest>[],
    ),
    businessKeysProvider.overrideWith((Ref ref) async => const <BusinessKey>[]),
    dashboardProvider.overrideWith((Ref ref) async => demoDashboard),
  ],
  child: at == null
      ? ShadApp(theme: AppTheme.light(), home: home)
      : ShadApp.router(
          theme: AppTheme.light(),
          routerConfig: buildAppRouter(
            session: demoSession,
            member: demoSession.memberships.first,
            initialLocation: at,
            chrome: (BuildContext context, Widget child) => child,
          ),
        ),
);

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _addProduct(WidgetTester tester) async {
  await tester.tap(find.text('Add product'));
  await tester.pumpAndSettle();

  await tester.enterText(find.byKey(productNameKey), 'Paper Cups');
  await tester.enterText(find.byKey(productMrpKey), '120');
  await tester.enterText(find.byKey(productPurchaseCostKey), '70');
  // One line per shop: the count goes beside the shop it belongs to.
  await tester.enterText(
    find.byKey(productOpeningStockKey(demoSecondOutletId)),
    '4',
  );
}

/// Saves a product, settling the barcode question the form now asks.
Future<void> _saveProduct(WidgetTester tester) async {
  final Finder save = find.text('Save');
  await tester.ensureVisible(save);
  await tester.pumpAndSettle();
  await tester.tap(save);
  await tester.pumpAndSettle();
  if (find.text('Create a barcode').evaluate().isNotEmpty) {
    await tester.tap(find.text('Create a barcode'));
    await tester.pumpAndSettle();
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('a movement needs an outlet before it can be saved', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    // The errand comes first: add, remove or transfer.
    expect(find.text('Add stock'), findsWidgets);
    expect(find.text('Remove stock'), findsWidgets);
    expect(find.text('Transfer stock'), findsWidgets);

    // Two outlets, so neither is assumed. Both are named in the balance panel
    // as well, so the choice is the one that is checked.
    expect(
      find.descendant(
        of: find.byKey(const Key('stock-at')),
        matching: find.text('Main Road'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(const Key('stock-at')),
        matching: find.text('Station Road'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const Key('stock-save')));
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

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('stock-at')),
        matching: find.text('Main Road'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('3 pc on hand here now'), findsOneWidget);
    // The button names the outcome, not "Save".
    expect(find.text('Add to Main Road'), findsOneWidget);

    await tester.enterText(find.byType(ShadInput).first, '7');
    await tester.tap(find.byKey(const Key('stock-save')));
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

    // Removing is its own errand, so the reason appears under it.
    await tester.tap(find.text('Remove stock'));
    await tester.pumpAndSettle();
    expect(find.text('Why'), findsOneWidget);
    expect(find.text('Customer return'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('stock-at')),
        matching: find.text('Main Road'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Damaged or lost'), findsOneWidget);
    await tester.tap(find.text('Damaged or lost'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, '2');
    await tester.tap(find.byKey(const Key('stock-save')));
    await tester.pumpAndSettle();

    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.kind, 'waste');
    expect(repo.movements.single.qty, -2);
  });

  testWidgets('a count that was too low goes up as an adjustment', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('stock-at')),
        matching: find.text('Main Road'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Count was too low'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, '1');
    await tester.tap(find.byKey(const Key('stock-save')));
    await tester.pumpAndSettle();

    expect(repo.movements.single.kind, 'adjustment');
    expect(repo.movements.single.qty, 1);
  });

  testWidgets('more cannot leave than is on the shelf', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    await tester.tap(find.text('Remove stock'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('stock-at')),
        matching: find.text('Main Road'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Damaged or lost'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(ShadInput).first, '9');
    await tester.tap(find.byKey(const Key('stock-save')));
    await tester.pumpAndSettle();

    expect(
      find.text('There are only 3 here, so that much cannot leave.'),
      findsOneWidget,
    );
    expect(repo.movements, isEmpty);
  });

  testWidgets('moving stock writes a transfer, not a loss', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    await tester.tap(find.byKey(const Key('stock-intent-transfer')));
    await tester.pumpAndSettle();

    // Two questions, in the order a transfer is thought through: the shop it
    // leaves, then the shop it arrives at. The second only exists once the
    // first is known, so the same name never appears twice.
    expect(find.text('From'), findsOneWidget);
    expect(find.text('To'), findsNothing);
    expect(find.text('Why'), findsNothing);

    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('stock-from')),
        matching: find.text('Main Road'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('To'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('stock-to')),
        matching: find.text('Station Road'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Transfer to Station Road'), findsOneWidget);

    await tester.enterText(find.byType(ShadInput).first, '2');
    await tester.tap(find.byKey(const Key('stock-save')));
    await tester.pumpAndSettle();

    expect(repo.transfers, hasLength(1));
    expect(repo.transfers.single.from, demoOutletId);
    expect(repo.transfers.single.to, demoSecondOutletId);
    expect(repo.transfers.single.qty, 2);
    expect(repo.movements, isEmpty);
  });

  testWidgets('an employee adds and removes stock but cannot move it', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(
      _stockApp(repo, demoProducts[1], role: BusinessRole.employee),
    );
    await _open(tester);

    expect(find.text('Add stock'), findsWidgets);
    expect(find.text('Remove stock'), findsWidgets);
    expect(find.text('Transfer stock'), findsNothing);
    expect(
      find.textContaining('Moving stock between shops is an owner'),
      findsOneWidget,
    );
  });

  testWidgets('a new product can carry its opening stock', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_inventoryApp(repo, at: AppPath.inventory));
    await tester.pumpAndSettle();

    await _addProduct(tester);

    // SKU is the database's business now, not the shopkeeper's.
    expect(find.widgetWithText(ShadInput, 'SKU'), findsNothing);

    await _saveProduct(tester);

    expect(repo.created, <String>['Paper Cups']);
    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.kind, 'purchase');
    expect(repo.movements.single.qty, 4);
    expect(repo.movements.single.outlet, demoSecondOutletId);
    expect(repo.movements.single.note, 'Opening stock');
  });

  testWidgets('opening stock can land in two shops at once', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_inventoryApp(repo, at: AppPath.inventory));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add product'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(productNameKey), 'Paper Cups');
    await tester.enterText(find.byKey(productMrpKey), '120');
    await tester.enterText(find.byKey(productPurchaseCostKey), '70');
    await tester.enterText(
      find.byKey(productOpeningStockKey(demoOutletId)),
      '6',
    );
    await tester.enterText(
      find.byKey(productOpeningStockKey(demoSecondOutletId)),
      '4',
    );

    await _saveProduct(tester);

    // Two shelves, two movements, no second trip to the stock screen.
    expect(repo.movements, hasLength(2));
    expect(
      repo.movements.map((_Movement m) => (m.outlet, m.qty)).toList(),
      <(String, double)>[(demoOutletId, 6), (demoSecondOutletId, 4)],
    );
  });

  testWidgets('an employee proposal carries the opening stock', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(
      _inventoryApp(repo, role: BusinessRole.employee, at: AppPath.inventory),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Propose product'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(productNameKey), 'Paper Cups');
    await tester.enterText(find.byKey(productMrpKey), '120');
    await tester.enterText(find.byKey(productPurchaseCostKey), '70');
    await tester.enterText(
      find.byKey(productOpeningStockKey(demoSecondOutletId)),
      '4',
    );
    await tester.ensureVisible(find.text('Send for approval'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send for approval'));
    await tester.pumpAndSettle();
    // The employee side asks the same barcode question before it sends.
    if (find.text('Create a barcode').evaluate().isNotEmpty) {
      await tester.tap(find.text('Create a barcode'));
      await tester.pumpAndSettle();
    }

    // Nothing is written before an owner decides; the stock rides in the
    // request so one approval applies both.
    expect(repo.created, isEmpty);
    expect(repo.movements, isEmpty);
    expect(repo.proposals, hasLength(1));
    expect(repo.proposals.single.kind, ChangeKind.add);
    expect(repo.proposals.single.draft?.name, 'Paper Cups');
    expect(repo.proposals.single.openingStock?.qty, 4);
    expect(repo.proposals.single.openingStock?.outletId, demoSecondOutletId);
  });

  testWidgets('a stock failure keeps the product and retries the stock', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final _FakeRepository repo = _FakeRepository()..failNextStock = true;

    await tester.pumpWidget(_inventoryApp(repo, at: AppPath.inventory));
    await tester.pumpAndSettle();

    await _addProduct(tester);

    await _saveProduct(tester);

    // The product exists; saying so and saving again must not add it twice.
    expect(
      find.textContaining('The product is saved, but its stock was not'),
      findsOneWidget,
    );
    await _saveProduct(tester);

    expect(repo.created, <String>['Paper Cups']);
    expect(repo.movements, hasLength(1));
    expect(repo.movements.single.qty, 4);
  });

  testWidgets('a product row opens its own page, stock split and history', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_inventoryApp(repo, at: AppPath.inventory));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Solstice Desk Lamp'));
    await tester.pumpAndSettle();

    // The row's total is the same figure the page splits by outlet.
    expect(find.text('On hand'), findsOneWidget);
    expect(find.text('12 pc'), findsOneWidget);
    expect(find.text('Main Road'), findsOneWidget);
    expect(find.text('Station Road'), findsOneWidget);
    expect(find.text('3 pc'), findsOneWidget);
    expect(find.text('9 pc'), findsOneWidget);
    // The split is a split: each shelf says how much of the total it holds.
    expect(find.text('Where it is'), findsOneWidget);
    expect(find.text('What it is'), findsOneWidget);
    expect(find.text('25% of the stock'), findsOneWidget);
    expect(find.text('75% of the stock'), findsOneWidget);
    // The heading names the product and the shelf it is filed under, and the
    // lead figure says what its own red means instead of leaving it to a legend.
    expect(find.text('Lighting'), findsOneWidget);
    expect(find.text('at or below the reorder point of 20 pc'), findsOneWidget);
    expect(
      find.text(
        'No stock has moved yet. Use Stock to record what is on the shelf.',
      ),
      findsOneWidget,
    );
    expect(find.byIcon(LucideIcons.plus), findsOneWidget);
    expect(find.byIcon(LucideIcons.pencil), findsOneWidget);
    expect(find.byIcon(LucideIcons.trash2), findsOneWidget);

    await tester.tap(find.byIcon(LucideIcons.plus));
    await tester.pumpAndSettle();

    expect(find.text('Solstice Desk Lamp'), findsOneWidget);
    // The page says what can be done here before it asks for a number.
    expect(find.text('Record a change'), findsOneWidget);
    expect(find.text('Add stock'), findsWidgets);
    expect(find.text('Transfer stock'), findsWidgets);
  });

  testWidgets('an approval row names the opening stock and its outlet', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1100, 1600));
    final _FakeRepository repo = _FakeRepository();
    final ChangeRequest proposal = ChangeRequest(
      id: 'r1',
      businessId: demoBusinessId,
      kind: ChangeKind.add,
      payload: const <String, Object?>{
        'name': 'Paper Cups',
        'unit': 'kg',
        'opening_qty': 4,
        'opening_outlet': demoSecondOutletId,
      },
      requestedBy: '00000000-0000-0000-0000-0000000000e1',
      requesterName: 'Esha',
      status: RequestStatus.pending,
      requestedAt: DateTime(2026, 12, 7),
    );

    await tester.pumpWidget(
      _inventoryApp(
        repo,
        home: const ManageScreen(role: BusinessRole.owner),
        changes: <ChangeRequest>[proposal],
      ),
    );
    await tester.pumpAndSettle();

    // One approval will create the product and this first movement together.
    expect(find.text('Opening stock 4 kg at Station Road'), findsOneWidget);
  });

  testWidgets('stock form labels stay visible and choice groups are named', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final SemanticsHandle handle = tester.ensureSemantics();
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    expect(find.text('Quantity'), findsOneWidget);
    expect(find.text('Note (optional)'), findsOneWidget);
    expect(find.bySemanticsLabel('Quantity in pc'), findsOneWidget);
    expect(find.bySemanticsLabel('Note (optional)'), findsOneWidget);
    expect(find.bySemanticsLabel('At'), findsOneWidget);
    expect(find.bySemanticsLabel('Why'), findsOneWidget);
    expect(find.bySemanticsLabel('Bought'), findsOneWidget);

    await tester.enterText(find.byType(ShadInput).first, '7');
    await tester.pump();
    expect(find.text('Quantity'), findsOneWidget);
    expect(find.text('e.g. 1'), findsNothing);
    expect(find.text('Note (optional)'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('Cancel asks before discarding a stock change', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);

    await tester.enterText(find.byType(ShadInput).first, '7');
    await tester.pump();
    await tester.ensureVisible(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Discard stock change?'), findsOneWidget);
    expect(find.text('Keep editing'), findsOneWidget);
    expect(find.text('Discard'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Discard stock change?'), findsNothing);
    expect(find.byKey(const Key('stock-save')), findsOneWidget);
    expect(
      tester.widget<ShadInput>(find.byType(ShadInput).first).controller?.text,
      '7',
    );

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();

    expect(find.text('Record a change'), findsNothing);
    expect(repo.movements, isEmpty);
    expect(repo.transfers, isEmpty);
  });

  testWidgets('system back on a stock change asks before discarding', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1000, 1400));
    final _FakeRepository repo = _FakeRepository();

    await tester.pumpWidget(_stockApp(repo, demoProducts[1]));
    await _open(tester);
    await tester.enterText(find.byType(ShadInput).first, '7');
    await tester.pump();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard stock change?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stock-save')), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard stock change?'), findsOneWidget);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('stock-save')), findsNothing);
    expect(repo.movements, isEmpty);
  });
}
