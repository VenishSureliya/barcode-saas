import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/inventory/barcode_scanner_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// The scanner is pushed from a field, so the host stands in for the form and
/// gives the page something to return to.
class _Host extends StatelessWidget {
  const _Host();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ShadButton(
        onPressed: () => showBarcodeScanner(context),
        child: const Text('Open'),
      ),
    );
  }
}

Widget _app() => ShadApp(theme: AppTheme.light(), home: const _Host());

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the close control returns to the field', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await _open(tester);

    expect(find.text('Scan a barcode'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Close the scanner'));
    await tester.pumpAndSettle();

    expect(find.text('Scan a barcode'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('typing instead closes the camera', (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await _open(tester);

    await tester.ensureVisible(find.text('Type it instead'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type it instead'));
    await tester.pumpAndSettle();

    expect(find.text('Scan a barcode'), findsNothing);
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('the scanner controls meet the tap-target guideline', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    await _open(tester);

    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));

    handle.dispose();
  });

  // The header, the copy and the action are taller than a small phone once the
  // text doubles, so the page has to scroll rather than push the camera out.
  for (final Size size in <Size>[
    const Size(320, 640),
    const Size(320, 480),
    const Size(390, 844),
    const Size(844, 390),
  ]) {
    testWidgets(
      'the scanner survives 200 % text at ${size.width.toInt()}x'
      '${size.height.toInt()}',
      (WidgetTester tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

        await tester.pumpWidget(_app());
        await _open(tester);

        expect(tester.takeException(), isNull);
        expect(find.text('Scan a barcode'), findsOneWidget);
        expect(find.text('Type it instead'), findsOneWidget);
      },
    );
  }
}
