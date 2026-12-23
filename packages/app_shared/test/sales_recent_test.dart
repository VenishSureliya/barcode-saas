import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

List<Map<String, dynamic>> _rows() {
  final DateTime now = DateTime.now();
  final DateTime today = DateTime(now.year, now.month, now.day, 0, 5);
  String at(DateTime value) => value.toUtc().toIso8601String();
  return <Map<String, dynamic>>[
    <String, dynamic>{
      'id': 's1',
      'outlet_id': demoOutletId,
      'total_paise': 100000,
      'payment_method': null,
      'sold_at': at(today),
    },
    <String, dynamic>{
      'id': 's2',
      'outlet_id': demoSecondOutletId,
      'total_paise': 500000,
      'payment_method': 'UPI',
      'sold_at': at(today.subtract(const Duration(days: 3))),
    },
    <String, dynamic>{
      'id': 's3',
      'outlet_id': demoOutletId,
      'total_paise': 250000,
      'payment_method': 'Cash',
      'sold_at': at(today.subtract(const Duration(days: 45))),
    },
  ];
}

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('recent sales can be sorted and filtered by period and outlet', (
    WidgetTester tester,
  ) async {
    _phone(tester);
    await tester.pumpWidget(routedApp(AppPath.sales, mySales: _rows()));
    await tester.pumpAndSettle();

    final String low = formatPaise(100000);
    final String high = formatPaise(500000);
    final String mid = formatPaise(250000);

    double y(String value) => tester.getTopLeft(find.text(value)).dy;

    // Newest first by default: today's low, 3-day-old high, 45-day-old mid.
    expect(y(low), lessThan(y(high)));
    expect(y(high), lessThan(y(mid)));

    await tester.tap(find.text('Highest'));
    await tester.pumpAndSettle();
    expect(y(high), lessThan(y(mid)));
    expect(y(mid), lessThan(y(low)));

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text(low), findsOneWidget);
    expect(find.text(high), findsNothing);
    expect(find.text(mid), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ShadButton, 'Station Road'));
    await tester.pumpAndSettle();
    expect(find.text(high), findsOneWidget);
    expect(find.text(low), findsNothing);
    expect(find.text(mid), findsNothing);

    await tester.tap(find.text('Today'));
    await tester.pumpAndSettle();
    expect(find.text('No sales match'), findsOneWidget);
    expect(find.text('Try another period, outlet or sort.'), findsOneWidget);
  });
}
