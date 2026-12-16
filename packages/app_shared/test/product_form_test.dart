import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/inventory/product_form.dart';
import 'package:app_shared/src/widgets/inventory/product_prefs.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A receipt of what the form sent, so a test can read the catalogue it built.
class _FormRepository extends TenancyRepository {
  _FormRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  ProductDraft? created;
  ProductDraft? updated;
  final List<({double qty, String outlet, String note})> movements =
      <({double qty, String outlet, String note})>[];
  final List<ProductDraft?> proposals = <ProductDraft?>[];

  @override
  Future<String> createProduct({
    required String businessId,
    required ProductDraft draft,
  }) async {
    created = draft;
    return 'p-new';
  }

  @override
  Future<void> updateProduct(String productId, ProductDraft draft) async {
    updated = draft;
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
    movements.add((qty: qty, outlet: outletId, note: note ?? ''));
  }

  @override
  Future<String> requestProductChange({
    required String businessId,
    required ChangeKind kind,
    String? productId,
    ProductDraft? draft,
    OpeningStock? openingStock,
  }) async {
    proposals.add(draft);
    return 'cr-1';
  }
}

const Key _name = Key('product-name');
const Key _category = Key('product-category');
const Key _sellingPrice = Key('product-selling-price');
const Key _purchaseCost = Key('product-purchase-cost');
const Key _unit = Key('product-unit');
final Key _openingStock = productOpeningStockKey(demoOutletId);
const Key _reorderPoint = Key('product-reorder-point');

Widget _app({
  required _FormRepository repo,
  String at = AppPath.newProduct,
  List<Product>? products,
  BusinessRole role = BusinessRole.owner,
}) => ProviderScope(
  overrides: [
    tenancyRepositoryProvider.overrideWithValue(repo),
    businessIdProvider.overrideWithValue(demoBusinessId),
    roleProvider.overrideWithValue(role),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    productsProvider.overrideWith((Ref ref) async => products ?? demoProducts),
    stockLevelsProvider.overrideWith((Ref ref) async => demoStock),
  ],
  child: ShadApp.router(
    theme: AppTheme.light(),
    routerConfig: buildAppRouter(
      session: demoSession,
      member: demoSession.memberships.first,
      initialLocation: at,
      chrome: (BuildContext context, Widget child) => child,
    ),
  ),
);

void _sized(WidgetTester tester) {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _type(WidgetTester tester, Key key, String text) async {
  await tester.enterText(find.byKey(key), text);
  await tester.pump();
}

Future<void> _fillTheBasics(WidgetTester tester) async {
  await _type(tester, _name, 'Paper Cups');
  await _type(tester, _sellingPrice, '120');
  await _type(tester, _purchaseCost, '70');
}

Future<void> _save(WidgetTester tester) async {
  // The button sits at the end of the form; a phone-sized test window has to
  // scroll to it the way a person would.
  await tester.ensureVisible(find.text('Save'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Save'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  testWidgets('the labels say what to type, in a shopkeeper\'s words', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_app(repo: _FormRepository()));
    await tester.pumpAndSettle();

    for (final String label in <String>[
      'Product name',
      'Category',
      'Unit',
      'Selling price',
      'Purchase cost',
      'Opening stock',
      'Reorder point',
      'Barcode',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }

    // The old shorthand is gone.
    expect(find.text('Cost ₹'), findsNothing);
    expect(find.text('Price ₹'), findsNothing);
  });

  testWidgets('a product is saved with the words and numbers typed', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final _FormRepository repo = _FormRepository();
    await tester.pumpWidget(_app(repo: repo));
    await tester.pumpAndSettle();

    await _fillTheBasics(tester);

    // A category the list does not have yet is added from the menu.
    await tester.tap(find.byKey(_category));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add a category'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(
        of: find.byType(AppDialog),
        matching: find.byType(ShadInput),
      ),
      'Stationery',
    );
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();

    // The unit comes from the menu, not from memory.
    await tester.tap(find.byKey(_unit));
    await tester.pumpAndSettle();
    await tester.tap(find.text('kg').last);
    await tester.pumpAndSettle();

    await _type(tester, _openingStock, '4');
    await _type(tester, _reorderPoint, '5');

    await _save(tester);
    // No barcode typed: the form asks how it should get one.
    await tester.tap(find.text('Create a barcode'));
    await tester.pumpAndSettle();

    final ProductDraft? draft = repo.created;
    expect(draft, isNotNull);
    expect(draft!.name, 'Paper Cups');
    expect(draft.category, 'Stationery');
    expect(draft.unit, 'kg');
    expect(draft.pricePaise, 12000);
    expect(draft.costPaise, 7000);
    expect(draft.reorderPoint, 5);
    expect(draft.barcode, isNotNull);
    expect(draft.barcode, hasLength(13));
    expect(canPrintBarcode(draft.barcode), isTrue);

    // The count went into Main Road's row, so that is the shelf it lands on.
    expect(repo.movements.single.qty, 4);
    expect(repo.movements.single.outlet, demoOutletId);
    expect(repo.movements.single.note, 'Opening stock');
  });

  testWidgets('no barcode is not a silent save', (WidgetTester tester) async {
    _sized(tester);
    final _FormRepository repo = _FormRepository();
    await tester.pumpWidget(_app(repo: repo));
    await tester.pumpAndSettle();

    await _fillTheBasics(tester);
    await _save(tester);

    expect(find.text('This product has no barcode'), findsOneWidget);
    expect(repo.created, isNull, reason: 'nothing is written until it answers');

    await tester.tap(find.text('Create a barcode'));
    await tester.pumpAndSettle();

    expect(repo.created?.barcode, isNotNull);
  });

  testWidgets('closing the barcode prompt leaves the product unsaved', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _FormRepository repo = _FormRepository();
    await tester.pumpWidget(_app(repo: repo));
    await tester.pumpAndSettle();

    await _fillTheBasics(tester);
    await _save(tester);
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pumpAndSettle();

    expect(repo.created, isNull);
    // The words typed are still there, so saving again is cheap.
    expect(find.text('Paper Cups'), findsOneWidget);
  });

  testWidgets('"always create one" stops the question', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    SharedPreferences.setMockInitialValues(<String, Object>{
      ProductPrefs.autoBarcodeKey: true,
    });
    final _FormRepository repo = _FormRepository();
    await tester.pumpWidget(_app(repo: repo));
    await tester.pumpAndSettle();

    await _fillTheBasics(tester);
    await _save(tester);

    expect(find.text('This product has no barcode'), findsNothing);
    expect(repo.created?.barcode, isNotNull);
    expect(await ProductPrefs().autoBarcode(), isTrue);
  });

  testWidgets('the tick on the prompt is remembered', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _FormRepository repo = _FormRepository();
    await tester.pumpWidget(_app(repo: repo));
    await tester.pumpAndSettle();

    await _fillTheBasics(tester);
    await _save(tester);
    await tester.tap(find.text('Always create a code for me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create a barcode'));
    await tester.pumpAndSettle();

    expect(await ProductPrefs().autoBarcode(), isTrue);
  });

  testWidgets('editing an old product without a code does not block it', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final Product old = Product(
      id: 'p-old',
      businessId: demoBusinessId,
      name: 'Loose Rice',
      unit: 'kg',
      costPaise: 4000,
      pricePaise: 6000,
      reorderPoint: 2,
      active: true,
    );
    final _FormRepository repo = _FormRepository();
    await tester.pumpWidget(
      _app(
        repo: repo,
        at: AppPath.editProduct('p-old'),
        products: <Product>[old],
      ),
    );
    await tester.pumpAndSettle();

    await _type(tester, _sellingPrice, '65');
    await _save(tester);

    // No prompt: the product exists, and its price is this person's business.
    expect(find.text('This product has no barcode'), findsNothing);
    expect(repo.updated?.pricePaise, 6500);
  });

  testWidgets('a missing name is refused before anything else', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _FormRepository repo = _FormRepository();
    await tester.pumpWidget(_app(repo: repo));
    await tester.pumpAndSettle();

    await _save(tester);

    expect(find.text('Give the product a name.'), findsOneWidget);
    expect(repo.created, isNull);
  });

  testWidgets('the opening count steps with its buttons', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_app(repo: _FormRepository()));
    await tester.pumpAndSettle();

    await tester.tap(
      find.descendant(
        of: find.byKey(_openingStock),
        matching: find.byIcon(LucideIcons.plus),
      ),
    );
    await tester.pump();
    await tester.tap(
      find.descendant(
        of: find.byKey(_openingStock),
        matching: find.byIcon(LucideIcons.plus),
      ),
    );
    await tester.pump();

    final ShadInput field = tester.widget<ShadInput>(
      find.descendant(
        of: find.byKey(_openingStock),
        matching: find.byType(ShadInput),
      ),
    );
    expect(field.controller?.text, '2');
  });
}
