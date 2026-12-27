import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/name_prompt.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

WordPromptResult? _result;

Widget _app({bool offerConfigure = false}) => ShadApp(
  theme: AppTheme.light(),
  home: Builder(
    builder: (BuildContext context) => Align(
      alignment: Alignment.topLeft,
      child: ShadButton(
        onPressed: () async {
          _result = await showWordPrompt(
            context,
            title: 'New category',
            label: 'Category name',
            confirmLabel: 'Add category',
            hint: 'For example: Dairy, Stationery',
            offerConfigure: offerConfigure,
          );
        },
        child: const Text('Add'),
      ),
    ),
  ),
);

void main() {
  setUp(() => _result = null);

  testWidgets('a typed word is handed back, trimmed', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    expect(find.text('New category'), findsOneWidget);
    expect(find.text('Category name'), findsOneWidget);

    await tester.enterText(find.byType(ShadInput), '  Stationery ');
    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();

    expect(_result?.word, 'Stationery');
    expect(_result?.configure, isFalse);
  });

  testWidgets('an empty word is refused in place', (WidgetTester tester) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();

    expect(_result, isNull);
    expect(find.text('Enter a name first.'), findsOneWidget);
  });

  testWidgets('a unit can ask for the detail that comes later', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app(offerConfigure: true));
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput), 'tray');
    await tester.tap(find.text('Add and configure'));
    await tester.pumpAndSettle();

    expect(_result?.word, 'tray');
    expect(_result?.configure, isTrue);
  });

  testWidgets('the scrim and system back do not throw away the typed word', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput), 'Stationery');
    await tester.pump();

    // Tapping the scrim outside the dialog leaves it open.
    await tester.tapAt(const Offset(4, 4));
    await tester.pump();
    expect(find.byType(AppDialog), findsOneWidget);

    // A system back attempt is ignored for this form; only an explicit control
    // closes it.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(AppDialog), findsOneWidget);
    expect(find.text('Stationery'), findsOneWidget);

    // The X close control still works and returns nothing.
    await tester.tap(find.byIcon(LucideIcons.x));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsNothing);
    expect(_result, isNull);
  });

  testWidgets('an empty word clears its error while the field keeps focus', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(_app());
    await tester.tap(find.text('Add'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Add category'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a name first.'), findsOneWidget);
    expect(
      tester
          .widget<EditableText>(
            find.descendant(
              of: find.byType(ShadInput),
              matching: find.byType(EditableText),
            ),
          )
          .focusNode
          .hasFocus,
      isTrue,
    );

    await tester.enterText(find.byType(ShadInput), 'Stationery');
    await tester.pump();
    expect(find.text('Enter a name first.'), findsNothing);
  });
}
