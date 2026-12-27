import 'package:app_web/main.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('the web entry can hold the semantics tree on', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = startWebSemantics();
    try {
      expect(SemanticsBinding.instance.semanticsEnabled, isTrue);
      expect(
        SemanticsBinding.instance.debugOutstandingSemanticsHandles,
        greaterThan(0),
      );
    } finally {
      // The real entry point keeps this handle for the app's lifetime; a test
      // must release it before the harness checks for leaked handles.
      handle.dispose();
    }
  });
}
