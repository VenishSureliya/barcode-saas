import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/dashboard/sales_activity_feed.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

final SaleActivity _sale = SaleActivity(
  saleId: 'sale-0001',
  at: DateTime(2026, 12, 28, 1, 7),
  actorName: 'Asha Patel',
  outletName: 'Main Road',
  totalPaise: 1300000,
  items: 2,
  productNames: const <String>['Basalt 65% Keyboard'],
);

final SaleActivity _cancellation = SaleActivity(
  saleId: 'sale-0002',
  at: DateTime(2026, 12, 27, 18, 45),
  actorName: 'Venish Sureliya',
  sellerName: 'Asha Patel',
  outletName: 'Station Road',
  totalPaise: 275000,
  items: 1,
  productNames: const <String>['Solstice Desk Lamp'],
  kind: SaleActivityKind.cancellation,
);

final List<SaleActivity> _activities = <SaleActivity>[_sale, _cancellation];

Widget _feed({
  List<SaleActivity>? activities,
  ValueChanged<SaleActivity>? onOpen,
  bool scrollable = false,
}) {
  final Widget content = Padding(
    padding: const EdgeInsets.all(Space.lg),
    child: SalesActivityFeed(
      activities: activities ?? _activities,
      onOpen: onOpen,
    ),
  );
  return ShadApp(
    theme: AppTheme.light(),
    home: scrollable ? SingleChildScrollView(child: content) : content,
  );
}

void _size(WidgetTester tester, Size size, {double textScale = 1}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  testWidgets('a row shows initials, activity, item, status, outlet and time '
      'without repeating the actor name', (WidgetTester tester) async {
    _size(tester, const Size(700, 800));
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_feed());
    await tester.pumpAndSettle();

    // The actor is carried by the initials and the row's screen-reader name,
    // never by visible body text.
    expect(find.text('Asha Patel'), findsNothing);
    expect(find.text('Venish Sureliya'), findsNothing);
    expect(find.text('AP'), findsOneWidget);
    expect(find.text('VS'), findsOneWidget);

    expect(find.text('Sold item'), findsOneWidget);
    expect(find.text('Cancelled sale'), findsOneWidget);
    expect(find.text('Basalt 65% Keyboard'), findsOneWidget);
    expect(find.text('Solstice Desk Lamp'), findsOneWidget);

    expect(find.text('Paid'), findsOneWidget);
    expect(find.text('Cancelled'), findsOneWidget);
    expect(find.text('Main Road'), findsOneWidget);
    expect(find.text('Station Road'), findsOneWidget);
    expect(find.text('28 Dec, 01:07'), findsOneWidget);
    expect(find.text('27 Dec, 18:45'), findsOneWidget);
    expect(find.text('2 items'), findsOneWidget);
    expect(find.text('1 item'), findsOneWidget);
    // Only another actor's cancellation names the original seller.
    expect(find.text('sold by Asha Patel'), findsOneWidget);

    expect(find.text('₹13,000'), findsOneWidget);
    expect(find.text('₹2,750'), findsOneWidget);

    // No chevron or arrow on the row.
    expect(find.byIcon(LucideIcons.chevronRight), findsNothing);

    // Semantics keeps the actor's action sentence plus status and amount.
    expect(
      find.bySemanticsLabel(
        'Asha Patel sold Basalt 65% Keyboard at Main Road, Paid, '
        '28 Dec, 01:07, ₹13,000, 2 items',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Venish Sureliya cancelled the sale of Solstice Desk Lamp at '
        'Station Road, Cancelled, 27 Dec, 18:45, ₹2,750, 1 item, '
        'sold by Asha Patel',
      ),
      findsOneWidget,
    );

    handle.dispose();
  });

  testWidgets('the amount is larger, right-aligned and on the activity line', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(700, 800));
    await tester.pumpWidget(_feed(activities: <SaleActivity>[_sale]));
    await tester.pumpAndSettle();

    final Text amount = tester.widget<Text>(find.text('₹13,000'));
    expect(amount.style!.fontSize, greaterThanOrEqualTo(18));
    expect(amount.style!.fontWeight, FontWeight.w600);

    final Rect row = tester.getRect(find.byType(AppPressable));
    final Rect price = tester.getRect(find.text('₹13,000'));
    final Rect activity = tester.getRect(find.text('Sold item'));
    final Rect product = tester.getRect(find.text('Basalt 65% Keyboard'));

    // Right aligned to the row's inner edge, beside the activity label.
    expect(price.right, greaterThan(row.right - Space.lg));
    expect(price.right, lessThanOrEqualTo(row.right));
    expect(price.top, closeTo(activity.top, 1));
    expect(price.left, greaterThan(product.right));
  });

  testWidgets('cancelled rows keep the red status and struck-through amount', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(700, 800));
    await tester.pumpWidget(_feed(activities: <SaleActivity>[_cancellation]));
    await tester.pumpAndSettle();

    final Text status = tester.widget<Text>(find.text('Cancelled'));
    expect(status.style!.color, AppTheme.light().dangerText);
    expect(status.style!.fontWeight, FontWeight.w600);

    final Text amount = tester.widget<Text>(find.text('₹2,750'));
    expect(amount.style!.decoration, TextDecoration.lineThrough);
  });

  testWidgets('rows keep a breathing gap between hover surfaces', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(700, 800));
    await tester.pumpWidget(_feed());
    await tester.pumpAndSettle();

    final Finder rows = find.byType(AppPressable);
    expect(rows, findsNWidgets(2));
    final Rect first = tester.getRect(rows.at(0));
    final Rect second = tester.getRect(rows.at(1));

    expect(second.top - first.bottom, greaterThanOrEqualTo(Space.sm));
    expect(first.height, greaterThanOrEqualTo(48));
    expect(second.height, greaterThanOrEqualTo(48));
  });

  testWidgets(
    '200 % text wraps product and stacks the amount without overflow',
    (WidgetTester tester) async {
      _size(tester, const Size(320, 1200), textScale: 2);
      final SaleActivity longSale = SaleActivity(
        saleId: 'sale-long',
        at: DateTime(2026, 12, 28, 1, 7),
        actorName: 'Asha Patel',
        outletName: 'Main Road',
        totalPaise: 1300000,
        items: 2,
        productNames: const <String>[
          'Solstice Desk Lamp Limited Edition Walnut Shade',
        ],
      );
      await tester.pumpWidget(
        _feed(
          activities: <SaleActivity>[longSale, _cancellation],
          scrollable: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.text('Solstice Desk Lamp Limited Edition Walnut Shade'),
        findsOneWidget,
      );
      expect(find.text('₹13,000'), findsOneWidget);
      expect(find.text('Cancelled sale'), findsOneWidget);
      expect(find.text('₹2,750'), findsOneWidget);
      expect(find.byType(FittedBox), findsNothing);

      // At this width and scale the amount stacks below the details.
      final Rect row = tester.getRect(find.byType(AppPressable).first);
      final Rect price = tester.getRect(find.text('₹13,000'));
      final Rect meta = tester.getRect(find.text('Main Road').first);
      expect(price.top, greaterThan(meta.bottom));
      expect(price.left, greaterThanOrEqualTo(row.left));
      expect(price.right, lessThanOrEqualTo(row.right));
      expect(price.bottom, lessThanOrEqualTo(row.bottom));
    },
  );

  testWidgets('credit rows show customer, status, bill number and due', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(700, 900));
    final SemanticsHandle handle = tester.ensureSemantics();
    final SaleActivity pending = SaleActivity(
      saleId: 'sale-0003',
      at: DateTime(2026, 12, 28, 2, 15),
      actorName: 'Asha Patel',
      outletName: 'Main Road',
      totalPaise: 150000,
      items: 1,
      productNames: const <String>['Solstice Desk Lamp'],
      billNo: '281226001',
      customerName: 'Ramesh Kumar',
      paymentStatus: BillPaymentStatus.pending,
      outstandingPaise: 150000,
    );
    final SaleActivity partial = SaleActivity(
      saleId: 'sale-0004',
      at: DateTime(2026, 12, 28, 2, 40),
      actorName: 'Asha Patel',
      outletName: 'Main Road',
      totalPaise: 275000,
      items: 2,
      productNames: const <String>['Basalt 65% Keyboard'],
      billNo: '281226002',
      customerName: 'Ramesh Kumar',
      paymentStatus: BillPaymentStatus.partiallyPaid,
      outstandingPaise: 50000,
    );
    await tester.pumpWidget(
      _feed(activities: <SaleActivity>[pending, partial]),
    );
    await tester.pumpAndSettle();

    // The actor stays in the monogram and semantics only.
    expect(find.text('Asha Patel'), findsNothing);
    expect(find.text('Sold item to Ramesh Kumar'), findsNWidgets(2));
    expect(find.text('Pending'), findsOneWidget);
    expect(find.text('Partially paid'), findsOneWidget);
    expect(find.text('Bill 281226001'), findsOneWidget);
    expect(find.text('Bill 281226002'), findsOneWidget);
    expect(find.text('₹1,500 due'), findsOneWidget);
    expect(find.text('₹500 due'), findsOneWidget);
    expect(find.text('₹1,500'), findsOneWidget);
    expect(find.text('₹2,750'), findsOneWidget);

    expect(
      find.bySemanticsLabel(
        'Asha Patel sold Solstice Desk Lamp to Ramesh Kumar at Main Road, '
        'Pending, 28 Dec, 02:15, ₹1,500, ₹1,500 due, bill 281226001, 1 item',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Asha Patel sold Basalt 65% Keyboard to Ramesh Kumar at Main Road, '
        'Partially paid, 28 Dec, 02:40, ₹2,750, ₹500 due, bill 281226002, '
        '2 items',
      ),
      findsOneWidget,
    );
    handle.dispose();
  });

  testWidgets('tapping a row opens that sale', (WidgetTester tester) async {
    _size(tester, const Size(700, 800));
    SaleActivity? opened;
    await tester.pumpWidget(
      _feed(onOpen: (SaleActivity activity) => opened = activity),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Basalt 65% Keyboard'));
    await tester.pumpAndSettle();

    expect(opened?.saleId, 'sale-0001');
  });
}
