import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _app() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

/// The redesigned dashboard is mostly layout, but each layout decision carries
/// a claim: the ribbon summarises the split, a ledger row is one sentence, and
/// a restock row names both the shortfall and the point it is short of. These
/// tests hold the claims, not the pixels.
void main() {
  testWidgets('the stock split is one labelled composition', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        RegExp('Stock by category: Electronics 42 percent'),
      ),
      findsOneWidget,
    );
    // The legend still writes out each share, so the ribbon is never the only
    // way to read the split.
    expect(
      find.bySemanticsLabel('Electronics, ₹20.4L, 42 percent of stock value'),
      findsOneWidget,
    );

    handle.dispose();
  });

  testWidgets('a ledger row is announced as one sentence', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel('Stock value, ₹48.7L, +8.2%, 1,248 SKUs'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel('Low stock items, 14, +3, 6 out of stock'),
      findsOneWidget,
    );

    handle.dispose();
  });

  testWidgets('a restock row names the shortfall and its reorder point', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(signedInApp(_app()));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsLabel(
        'Basalt 65% Keyboard, EL-3392, reorder at 12, Out of stock',
      ),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(
        'Solstice Desk Lamp, HK-1180, reorder at 20, 3 left',
      ),
      findsOneWidget,
    );

    handle.dispose();
  });
}
