import 'dart:async';

import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/inventory/barcode_scanner_page.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'fake_scanner_platform.dart';

/// The scanner is pushed from a field, so the host stands in for the form and
/// gives the page something to return to.
class _Host extends StatelessWidget {
  const _Host({this.onResult});

  final ValueChanged<String?>? onResult;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ShadButton(
        onPressed: () async {
          final String? code = await showBarcodeScanner(context);
          onResult?.call(code);
        },
        child: const Text('Open'),
      ),
    );
  }
}

Widget _app({ValueChanged<String?>? onResult}) => ShadApp(
  theme: AppTheme.light(),
  home: _Host(onResult: onResult),
);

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

  testWidgets('a scan stops the camera before handing the code back', (
    WidgetTester tester,
  ) async {
    final FakeScannerPlatform fake = installFakeScannerPlatform();
    String? result;
    bool finished = false;
    await tester.pumpWidget(
      _app(
        onResult: (String? value) {
          result = value;
          finished = true;
        },
      ),
    );
    await _open(tester);
    expect(fake.events, <String>['start']);

    // Two frames from one trigger must not scan or stop twice.
    fake.emit('8901234567891');
    fake.emit('8901234567891');
    await tester.pump();
    await tester.pump();

    // The caller must not receive the code while the scanner route is still
    // on screen animating out; the bottom bar opens the cart on that answer.
    expect(finished, isFalse);
    expect(find.text('Scan a barcode'), findsOneWidget);

    await tester.pumpAndSettle();
    expect(result, '8901234567891');
    expect(finished, isTrue);
    expect(fake.events, <String>['start', 'stop', 'dispose']);
    expect(MobileScannerController.platformSessionOwner, isNull);
    expect(find.byType(BarcodeScannerPage), findsNothing);
  });

  testWidgets('closing while the camera is still starting closes at once', (
    WidgetTester tester,
  ) async {
    final FakeScannerPlatform fake = installFakeScannerPlatform()
      ..startGate = Completer<void>();
    bool finished = false;
    await tester.pumpWidget(
      _app(
        onResult: (String? _) {
          finished = true;
        },
      ),
    );
    await _open(tester);
    expect(fake.events, <String>['start']);

    await tester.tap(find.bySemanticsLabel('Close the scanner'));
    await tester.pumpAndSettle();
    expect(finished, isTrue);
    expect(find.byType(BarcodeScannerPage), findsNothing);
    // The pending start is released when it settles; it never reopens a scan.
    fake.startGate!.complete();
    await tester.pumpAndSettle();
    expect(fake.events, containsAllInOrder(<String>['start', 'stop']));
    expect(fake.events.skipWhile((String e) => e != 'dispose'), isNotEmpty);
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
    testWidgets('the scanner survives 200 % text at ${size.width.toInt()}x'
        '${size.height.toInt()}', (WidgetTester tester) async {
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
    });
  }
}
