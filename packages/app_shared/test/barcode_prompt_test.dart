import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/inventory/barcode_prompt.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// A product without a barcode slows the till down for the rest of its life,
/// so the form asks once and offers the two ways to settle it.
Widget _app(Future<BarcodePromptResult?> Function(BuildContext) ask) => ShadApp(
  theme: AppTheme.light(),
  home: Builder(
    builder: (BuildContext context) => Align(
      alignment: Alignment.topLeft,
      child: ShadButton(
        onPressed: () => ask(context),
        child: const Text('Save'),
      ),
    ),
  ),
);

void main() {
  testWidgets('the prompt offers a code or the packet, and nothing else', (
    WidgetTester tester,
  ) async {
    BarcodePromptResult? result;
    await tester.pumpWidget(
      _app((BuildContext context) async {
        result = await showMissingBarcodePrompt(
          context,
          productName: 'Paper Cups',
        );
        return result;
      }),
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('This product has no barcode'), findsOneWidget);
    expect(find.text('Paper Cups'), findsOneWidget);
    expect(find.text('Create a barcode'), findsOneWidget);
    expect(find.text('Scan the packet'), findsOneWidget);

    await tester.tap(find.text('Create a barcode'));
    await tester.pumpAndSettle();

    expect(result?.answer, BarcodeAnswer.generate);
    expect(result?.always, isFalse);
  });

  testWidgets('scanning is the other way out', (WidgetTester tester) async {
    BarcodePromptResult? result;
    await tester.pumpWidget(
      _app((BuildContext context) async {
        result = await showMissingBarcodePrompt(
          context,
          productName: 'Paper Cups',
        );
        return result;
      }),
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Scan the packet'));
    await tester.pumpAndSettle();

    expect(result?.answer, BarcodeAnswer.scan);
  });

  testWidgets('the tick says "do not ask me again"', (
    WidgetTester tester,
  ) async {
    BarcodePromptResult? result;
    await tester.pumpWidget(
      _app((BuildContext context) async {
        result = await showMissingBarcodePrompt(
          context,
          productName: 'Paper Cups',
        );
        return result;
      }),
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Always create a code for me'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create a barcode'));
    await tester.pumpAndSettle();

    expect(result?.always, isTrue);
  });

  testWidgets('closing the prompt changes nothing', (
    WidgetTester tester,
  ) async {
    BarcodePromptResult? result;
    await tester.pumpWidget(
      _app((BuildContext context) async {
        result = await showMissingBarcodePrompt(
          context,
          productName: 'Paper Cups',
        );
        return result;
      }),
    );

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pumpAndSettle();

    expect(result, isNull);
  });
}
