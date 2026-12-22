import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/app_field.dart';
import 'package:app_shared/src/widgets/ui/app_text_field.dart';
import 'package:app_shared/src/widgets/ui/choice_field.dart';
import 'package:app_shared/src/widgets/ui/qty_stepper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// The two controls the product form leans on: a number a shopkeeper can step
/// with a button, and a list that remembers what the catalogue already uses.
Widget _host(Widget child) => ShadApp(
  theme: AppTheme.light(),
  home: Align(
    alignment: Alignment.topLeft,
    child: SizedBox(width: 480, child: child),
  ),
);

void main() {
  testWidgets('a text field and the button beside it are the same height', (
    WidgetTester tester,
  ) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _host(
        Row(
          children: <Widget>[
            Expanded(
              child: AppTextField(label: 'Search', controller: controller),
            ),
            const SizedBox(width: Space.sm),
            ShadButton.outline(onPressed: () {}, child: const Text('Scan')),
          ],
        ),
      ),
    );

    expect(
      tester.getSize(find.byType(ShadInput)).height,
      AppTheme.controlHeight,
    );
    expect(
      tester.getSize(find.widgetWithText(ShadButton, 'Scan')).height,
      AppTheme.controlHeight,
    );
  });

  testWidgets('a single-line field centres its text between the strokes', (
    WidgetTester tester,
  ) async {
    final TextEditingController controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _host(AppTextField(label: 'Name', controller: controller)),
    );
    await tester.pump();

    final Rect field = tester.getRect(find.byType(ShadInput));
    final Rect text = tester.getRect(find.byType(EditableText));
    expect(field.height, AppTheme.controlHeight);
    expect(
      text.top - field.top,
      closeTo(field.bottom - text.bottom, 0.5),
      reason: 'the glyph line sits in the middle, not high with a tail below',
    );
  });

  group('a quantity steps with its buttons', () {
    testWidgets('plus adds one and minus takes one away', (
      WidgetTester tester,
    ) async {
      final TextEditingController controller = TextEditingController(text: '3');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _host(
          QtyStepper(
            controller: controller,
            label: 'Opening stock',
            unit: 'pc',
          ),
        ),
      );

      await tester.tap(find.byIcon(LucideIcons.plus));
      await tester.pump();
      expect(controller.text, '4');

      await tester.tap(find.byIcon(LucideIcons.minus));
      await tester.tap(find.byIcon(LucideIcons.minus));
      await tester.pump();
      expect(controller.text, '2');
    });

    testWidgets('an empty box steps up from zero', (WidgetTester tester) async {
      final TextEditingController controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _host(QtyStepper(controller: controller, label: 'Opening stock')),
      );

      await tester.tap(find.byIcon(LucideIcons.plus));
      await tester.pump();
      expect(controller.text, '1');
    });

    testWidgets('it never steps below zero', (WidgetTester tester) async {
      final TextEditingController controller = TextEditingController(text: '0');
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _host(QtyStepper(controller: controller, label: 'Opening stock')),
      );

      await tester.tap(find.byIcon(LucideIcons.minus));
      await tester.pump();
      expect(controller.text, '0');
    });

    testWidgets('the unit sits beside the number it counts', (
      WidgetTester tester,
    ) async {
      final TextEditingController controller = TextEditingController();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        _host(
          QtyStepper(
            controller: controller,
            label: 'Opening stock',
            unit: 'kg',
          ),
        ),
      );

      expect(find.text('Opening stock'), findsOneWidget);
      expect(find.text('kg'), findsOneWidget);
    });
  });

  group('a choice shows what it holds', () {
    testWidgets('picking an option hands it back and closes the list', (
      WidgetTester tester,
    ) async {
      String? chosen;
      await tester.pumpWidget(
        _host(
          ChoiceField(
            label: 'Category',
            value: null,
            options: const <String>['Desk', 'Lighting'],
            placeholder: 'Choose a category',
            onSelected: (String value) => chosen = value,
          ),
        ),
      );

      await tester.tap(find.text('Choose a category'));
      await tester.pumpAndSettle();
      expect(find.text('Desk'), findsOneWidget);

      await tester.tap(find.text('Lighting'));
      await tester.pumpAndSettle();

      expect(chosen, 'Lighting');
      expect(find.text('Desk'), findsNothing, reason: 'the list is closed');
    });

    testWidgets('a chosen value is what the field says', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          ChoiceField(
            label: 'Unit',
            value: 'kg',
            options: const <String>['pc', 'kg'],
            onSelected: (String value) {},
          ),
        ),
      );

      expect(find.text('kg'), findsOneWidget);
      expect(find.text('Choose an option'), findsNothing);
    });

    testWidgets('the list can offer a way to add one that is missing', (
      WidgetTester tester,
    ) async {
      bool asked = false;
      await tester.pumpWidget(
        _host(
          ChoiceField(
            label: 'Category',
            value: null,
            options: const <String>['Desk'],
            placeholder: 'Choose a category',
            onSelected: (String value) {},
            onAddNew: () => asked = true,
          ),
        ),
      );

      await tester.tap(find.text('Choose a category'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add a new one'));
      await tester.pumpAndSettle();

      expect(asked, isTrue);
    });

    testWidgets('the label is written above the field, not hidden in it', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(
        _host(
          ChoiceField(
            label: 'How do you sell it?',
            value: null,
            options: const <String>['pc'],
            placeholder: 'Choose a unit',
            onSelected: (String value) {},
          ),
        ),
      );

      expect(find.text('How do you sell it?'), findsOneWidget);
      expect(find.byType(AppField), findsOneWidget);
    });
  });
}
