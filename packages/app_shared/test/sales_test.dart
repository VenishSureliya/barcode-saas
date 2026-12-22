import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/app_row_button.dart';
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
  }) async {
    final String? message = refusal;
    if (message != null) throw TenancyFailure(message);
    sent.add((outletId: outletId, lines: lines));
    return 'sale-0001';
  }
}

/// The till at its own address, in the app's router: the recent sales open
/// bills, so the page needs somewhere to go.
Widget _till(_FakeRepository repository) =>
    routedApp(AppPath.sales, repository: repository);

void _sized(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The picker row for [name]. The basket line is not a button, so this finds
/// the row a cashier taps.
Finder _pickerRow(String name) =>
    find.ancestor(of: find.text(name), matching: find.byType(AppRowButton));

Future<void> _add(WidgetTester tester, String name) async {
  await tester.tap(_pickerRow(name));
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
  testWidgets('the scan button is the same height as the scan field', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    final Finder field = find.byType(ShadInput).first;
    final Finder scan = find.widgetWithText(ShadButton, 'Scan');
    expect(scan, findsOneWidget);
    expect(tester.getSize(field).height, AppTheme.controlHeight);
    expect(tester.getSize(scan).height, AppTheme.controlHeight);
  });

  testWidgets('an item with none at this outlet cannot go in the basket', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    // The keyboard has nothing at Main Road in the demo shelf.
    expect(find.text('None at this outlet'), findsOneWidget);
    expect(
      tester.widget<AppRowButton>(_pickerRow('Basalt 65% Keyboard')).onPressed,
      isNull,
      reason: 'a row with no stock is not a button',
    );

    await tester.tap(_pickerRow('Basalt 65% Keyboard'));
    await tester.pumpAndSettle();

    expect(find.text('Nothing in the basket'), findsOneWidget);
  });

  testWidgets('the basket says how many are on the shelf', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    await _add(tester, 'Solstice Desk Lamp');

    // Three at Main Road, said on the line itself so the limit is visible
    // before Record is pressed.
    expect(find.textContaining('· 3 at this outlet'), findsOneWidget);
  });

  testWidgets('a quantity over the shelf is stopped before it is sent', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    final _FakeRepository repository = _FakeRepository();
    await tester.pumpWidget(_till(repository));
    await tester.pumpAndSettle();

    await _add(tester, 'Solstice Desk Lamp');
    expect(_recordButton(tester).onPressed, isNotNull);

    await tester.enterText(find.byType(ShadInput).last, '5');
    await tester.pumpAndSettle();

    expect(find.textContaining('Only 3 at this outlet'), findsOneWidget);
    expect(
      _recordButton(tester).onPressed,
      isNull,
      reason: 'the till does not offer a sale the shelf cannot fill',
    );
    expect(
      _recordButton(tester).enabled,
      isFalse,
      reason: 'and it looks unavailable, not just inert',
    );

    await tester.enterText(find.byType(ShadInput).last, '2');
    await tester.pumpAndSettle();

    expect(find.textContaining('Only 3 at this outlet'), findsNothing);
    expect(_recordButton(tester).onPressed, isNotNull);
    expect(_recordButton(tester).enabled, isTrue);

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
      routedApp(AppPath.sales, repository: store, store: store),
    );
    await tester.pumpAndSettle();

    await _add(tester, 'Solstice Desk Lamp');
    await tester.tap(find.text('Record sale'));
    await tester.pumpAndSettle();

    // The till clears into the sale's own page, where Receipt makes the PDF.
    expect(find.text('Receipt'), findsOneWidget);
    expect(find.textContaining('Receipt sale-'), findsOneWidget);
    expect(find.text('Solstice Desk Lamp'), findsWidgets);
    expect(find.text('Lines'), findsOneWidget);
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

    await _add(tester, 'Solstice Desk Lamp');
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
    // And the list is the whole catalogue again: the code was a scan, not a
    // search the counter has to clear by hand.
    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);
    expect(
      tester
          .widgetList<ShadInput>(find.byType(ShadInput))
          .last
          .controller
          ?.text,
      '1',
    );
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
    expect(
      tester
          .widgetList<ShadInput>(find.byType(ShadInput))
          .last
          .controller
          ?.text,
      '2',
    );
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

  testWidgets('a barcode typed into the field is a scan too', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    // The scanner page offers "type it instead"; this is the keyboard path the
    // same field carries, so a broken camera never stops a sale.
    await tester.enterText(find.byType(ShadInput).first, '8901234567891');
    await tester.pumpAndSettle();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.textContaining('· 3 at this outlet'), findsOneWidget);
  });

  testWidgets('Enter on a search is a search, not an unknown barcode', (
    WidgetTester tester,
  ) async {
    _sized(tester);
    await tester.pumpWidget(_till(_FakeRepository()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, 'desk lamp');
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

    // The picker says which code it was and where it can be added, and the
    // catalogue is back in full rather than filtered by the code that missed.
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
