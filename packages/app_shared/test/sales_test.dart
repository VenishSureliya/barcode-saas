import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/app_row_button.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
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
  Future<void> recordSale({
    required String businessId,
    required String outletId,
    required List<SaleLineDraft> lines,
    String? paymentMethod,
  }) async {
    final String? message = refusal;
    if (message != null) throw TenancyFailure(message);
    sent.add((outletId: outletId, lines: lines));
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

void main() {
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
}
