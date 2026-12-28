import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/sales/sale_quantity_stepper.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// One cart as the till sent it.
typedef _Sent = ({String outletId, List<SaleLineDraft> lines});

/// A till that can be told to refuse, so the screen's handling of the
/// database's refusal is under test rather than the database itself.
class _FakeRepository extends TenancyRepository {
  _FakeRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final List<_Sent> sent = <_Sent>[];

  /// When set, `record_sale` answers with this message, the way it does when
  /// the shelf moved between the screen loading and Record being pressed.
  String? refusal;

  @override
  Future<String> recordSale({
    required String businessId,
    required String outletId,
    required List<SaleLineDraft> lines,
    String? paymentMethod,
    String? customerId,
    String? customerName,
    int? amountPaidPaise,
    String? clientRequestId,
    String? depositMethod,
  }) async {
    final String? message = refusal;
    if (message != null) throw TenancyFailure(message);
    sent.add((outletId: outletId, lines: lines));
    return 'sale-0001';
  }
}

/// The single cart/checkout page, at its own address.
Widget _till(_FakeRepository repository) =>
    routedApp(AppPath.cart, repository: repository);

void _sized(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The till search box, which is the home page's product search.
Finder get _searchField => find.byType(ShadInput).first;

Future<void> _scanLamp(WidgetTester tester) async {
  _scanner(tester).reportGunScan('8901234567891');
  await tester.pumpAndSettle();
}

ShadButton _recordButton(WidgetTester tester) => tester.widget<ShadButton>(
  find.ancestor(
    of: find.text('Record sale'),
    matching: find.byType(ShadButton),
  ),
);

/// The one scan pipeline the till listens to, which is what a camera or a gun
/// reports to in the running app.
ScanServiceController _scanner(WidgetTester tester) =>
    ProviderScope.containerOf(tester.element(find.text('Basket')))
        .read(scanServiceProvider);

/// Past the pipeline's duplicate window, so the next scan of the same code is a
/// second scan rather than a double-fire from one trigger.
Future<void> _betweenScans(WidgetTester tester) => tester.runAsync(
  () => Future<void>.delayed(const Duration(milliseconds: 400)),
);

void main() {
  testWidgets('the cart page has the home search bar above the basket', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    expect(find.text('Add items'), findsNothing);
    expect(find.text('Search products to sell'), findsOneWidget);
    expect(find.text('Selling from'), findsOneWidget);
    expect(find.text('Basket'), findsOneWidget);
    expect(find.text('Your recent sales'), findsNothing);
    // The Cart page no longer opens with a back-button row, and the basket
    // sits directly on the paper instead of inside a surface card.
    expect(find.text('Back'), findsNothing);
    expect(
      find.ancestor(of: find.text('Basket'), matching: find.byType(AppSurface)),
      findsNothing,
    );
    expect(tester.getSize(_searchField).height, AppTheme.controlHeight);
    final Rect search = tester.getRect(_searchField);
    final Rect basket = tester.getRect(find.text('Selling from'));
    expect(basket.top, greaterThan(search.bottom));
  });

  testWidgets(
    'searching in the cart adds another product with breathing room',
    (WidgetTester tester) async {
      _sized(tester);
      await tester.pumpWidget(_till(_FakeRepository()));
      await tester.pumpAndSettle();

      await tester.enterText(_searchField, 'lamp');
      await tester.pumpAndSettle();
      expect(find.text('Solstice Desk Lamp'), findsOneWidget);
      expect(find.text('Basket'), findsNothing);
      final Rect search = tester.getRect(_searchField);
      final Rect row = tester.getRect(find.text('Solstice Desk Lamp'));
      expect(row.top - search.bottom, greaterThanOrEqualTo(12));

      await tester.tap(find.widgetWithText(ShadButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.byType(SaleQuantityStepper), findsOneWidget);

      await tester.enterText(_searchField, '');
      await tester.pumpAndSettle();
      expect(find.text('Basket'), findsOneWidget);
      expect(find.text('Selling from'), findsOneWidget);
      expect(find.text('Solstice Desk Lamp'), findsOneWidget);
    },
  );

  testWidgets('a product opened from the cart search comes back to the cart', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    await tester.enterText(_searchField, 'lamp');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Solstice Desk Lamp'));
    await tester.pumpAndSettle();

    expect(find.text('Add to cart'), findsOneWidget);
    await tester.tap(find.text('Cart'));
    await tester.pumpAndSettle();

    expect(find.text('Basket'), findsOneWidget);
    expect(find.text('Search products to sell'), findsOneWidget);
  });

  testWidgets('an item with none at this outlet cannot go in the basket', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    // The keyboard has nothing at Main Road in the demo shelf.
    await tester.enterText(_searchField, 'keyboard');
    await tester.pumpAndSettle();

    expect(find.text('None at Main Road'), findsOneWidget);
    final ShadButton add = tester.widget<ShadButton>(
      find.widgetWithText(ShadButton, 'Add'),
    );
    expect(add.enabled, isFalse);
    expect(add.onPressed, isNull);
  });

  testWidgets(
    'the basket says how many are on the shelf and uses the stepper',
    (WidgetTester tester) async {
      _sized(tester);
      await tester.pumpWidget(_till(_FakeRepository()));
      await tester.pumpAndSettle();

      await _scanLamp(tester);

      // Three at Main Road, said on the line itself so the limit is visible
      // before Record is pressed.
      expect(find.textContaining('· 3 at this outlet'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel('Decrease quantity of Solstice Desk Lamp'),
        findsOneWidget,
      );
      expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);

      await tester.tap(
        find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('2 in basket'), findsOneWidget);

      await tester.tap(
        find.bySemanticsLabel('Decrease quantity of Solstice Desk Lamp'),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);
    },
  );

  testWidgets('the cart basket survives 200% text on a small phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    await _scanLamp(tester);

    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel('Increase quantity of Solstice Desk Lamp'),
      findsOneWidget,
    );
    expect(find.text('Record sale'), findsOneWidget);
  });

  testWidgets('the stepper stops at the shelf limit before recording', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _FakeRepository repository = _FakeRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();

    await _scanLamp(tester);
    expect(_recordButton(tester).onPressed, isNotNull);

    final Finder plus = find.bySemanticsLabel(
      'Increase quantity of Solstice Desk Lamp',
    );
    await tester.tap(plus);
    await tester.pumpAndSettle();
    await tester.tap(plus);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('3 in basket'), findsOneWidget);
    expect(find.textContaining('3 at this outlet'), findsOneWidget);

    // Another tap cannot go past the shelf; it stays at three.
    await tester.tap(plus);
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('3 in basket'), findsOneWidget);
    expect(find.textContaining('Only 3 at this outlet'), findsNothing);
    expect(_recordButton(tester).onPressed, isNotNull);
    expect(_recordButton(tester).enabled, isTrue);

    await tester.tap(
      find.bySemanticsLabel('Decrease quantity of Solstice Desk Lamp'),
    );
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('2 in basket'), findsOneWidget);

    await tester.tap(find.text('Record sale'));
    await tester.pumpAndSettle();

    expect(repository.sent, hasLength(1));
    expect(repository.sent.single.lines.single.qty, 2);
  });

  testWidgets('recording a sale opens its bill ready for the receipt', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final DemoStore store = DemoStore();
    await tester.pumpWidget(
      routedApp(AppPath.cart, repository: store, store: store),
    );
    await tester.pumpAndSettle();

    await _scanLamp(tester);
    await tester.tap(find.text('Record sale'));
    await tester.pumpAndSettle();

    // The till clears into the sale's own page, where Share receipt makes the
    // PDF.
    expect(find.text('Share receipt'), findsOneWidget);
    expect(find.text('Items'), findsOneWidget);
    expect(find.textContaining('Scan this code with GStock'), findsWidgets);
    expect(find.text('Solstice Desk Lamp'), findsWidgets);
    expect(find.text('Record sale'), findsNothing);
  });

  testWidgets('a refusal from the database is shown, not swallowed', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _FakeRepository repository = _FakeRepository()
      ..refusal =
          'Solstice Desk Lamp has 0 pc at Main Road, so this sale cannot take 1.';
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();

    await _scanLamp(tester);
    await tester.tap(find.text('Record sale'));
    await tester.pumpAndSettle();

    // The reader is told what the database said, in its own words, and the
    // basket is still there to correct.
    expect(find.textContaining('cannot take 1'), findsOneWidget);
    expect(find.textContaining('at this outlet'), findsWidgets);
  });

  testWidgets('a scanned barcode puts the item in the basket', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    // The lamp's own label. No tap, no search: the counter shoots and it lands.
    _scanner(tester).reportGunScan('8901234567891');
    await tester.pumpAndSettle();

    expect(find.textContaining('· 3 at this outlet'), findsOneWidget);
    expect(find.bySemanticsLabel('1 in basket'), findsOneWidget);
  });

  testWidgets('scanning the same item again makes it two, not a refusal', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    _scanner(tester).reportGunScan('8901234567891');
    await tester.pumpAndSettle();
    await _betweenScans(tester);
    _scanner(tester).reportGunScan('8901234567891');
    await tester.pumpAndSettle();

    // One line, two of it: a scan is an increment. Tapping the row twice is a
    // different gesture and still says the item is already in the basket.
    expect(find.textContaining('· 3 at this outlet'), findsOneWidget);
    expect(find.bySemanticsLabel('2 in basket'), findsOneWidget);
  });

  testWidgets('a scan of something the outlet does not hold is refused', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    // The keyboard's label, with none of it at Main Road.
    _scanner(tester).reportGunScan('8901234567890');
    await tester.pumpAndSettle();

    expect(find.text('Nothing in the basket'), findsOneWidget);
    expect(find.textContaining('None at this outlet'), findsWidgets);
  });

  testWidgets('a typed barcode finds the product ready to add', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    // The scanner page offers "type it instead"; typing the code into the
    // search box finds the same product, ready to add.
    await tester.enterText(_searchField, '8901234567891');
    await tester.pumpAndSettle();
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);
    await tester.tap(find.widgetWithText(ShadButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.byType(SaleQuantityStepper), findsOneWidget);
  });

  testWidgets('Enter on a search is a search, not an unknown barcode', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    await tester.enterText(_searchField, 'desk lamp');
    await tester.pumpAndSettle();
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);

    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    // A word with a space in it is a filter, not a code: pressing Enter must
    // not tell the counter their search is "not in the catalogue".
    expect(find.textContaining('is not in the catalogue'), findsNothing);
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);
  });

  testWidgets('an unknown code offers the form that adds it', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    _scanner(tester).reportGunScan('0000000000000');
    await tester.pumpAndSettle();

    // The cart says which code it was and where it can be added, and the
    // basket is still empty until the product exists.
    expect(
      find.textContaining('0000000000000 is not in the catalogue'),
      findsOneWidget,
    );
    expect(find.text('Nothing matches'), findsNothing);
    expect(find.text('Nothing in the basket'), findsOneWidget);

    await tester.tap(find.text('Add it'));
    await tester.pumpAndSettle();

    expect(find.text('Save'), findsWidgets);
  });
}
