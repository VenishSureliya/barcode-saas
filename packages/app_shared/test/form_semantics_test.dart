import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/app_field.dart';
import 'package:app_shared/src/widgets/ui/app_text_field.dart';
import 'package:app_shared/src/widgets/ui/choice_field.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _host(Widget child) => ShadApp(
  theme: AppTheme.light(),
  home: Align(
    alignment: Alignment.topLeft,
    child: SizedBox(width: 480, child: child),
  ),
);

void main() {
  testWidgets('a text field has exactly one accessible name', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _host(
        AppTextField(
          label: 'Outlet name',
          controller: controller,
          placeholder: 'e.g. Main Road',
        ),
      ),
    );
    await tester.pump();

    // The visible label is drawn once for sighted readers but is not repeated
    // as a second semantics node beside the field.
    expect(find.text('Outlet name'), findsOneWidget);
    expect(find.bySemanticsLabel('Outlet name'), findsOneWidget);
    final SemanticsNode field = tester.getSemantics(find.byType(ShadInput));
    expect(field.label, 'Outlet name');
    handle.dispose();
  });

  testWidgets('a choice field and its label share one accessible name', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();

    await tester.pumpWidget(
      _host(
        ChoiceField(
          label: 'Category',
          value: 'Desk',
          options: const <String>['Desk', 'Lighting'],
          onSelected: (String _) {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Category'), findsOneWidget);
    expect(find.bySemanticsLabel('Category'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('an inline error is shown and a field border turns to error', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _host(
        AppTextField(
          label: 'MRP',
          controller: controller,
          error: 'Enter the MRP.',
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Enter the MRP.'), findsOneWidget);
    expect(
      tester.widget<ShadInput>(find.byType(ShadInput)).decoration?.hasError,
      isTrue,
    );
    final SemanticsNode error = tester.getSemantics(
      find.text('Enter the MRP.'),
    );
    expect(error.flagsCollection.isLiveRegion, isTrue);
    handle.dispose();
  });

  testWidgets('a group label stays when the caller opts out of hiding it', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle handle = tester.ensureSemantics();

    await tester.pumpWidget(
      _host(
        AppField(
          label: 'Opening stock',
          excludeLabelSemantics: false,
          child: const Text('Main Road'),
        ),
      ),
    );
    await tester.pump();

    expect(find.bySemanticsLabel('Opening stock'), findsOneWidget);
    handle.dispose();
  });
}
