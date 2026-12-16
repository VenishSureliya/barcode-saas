import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/choice_field.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// The menu opens over the field, so the tests that care about where a row sits
/// give the field a window tall enough for the list to fit below it.
Widget _host({
  String? value,
  List<String> options = const <String>['Desk', 'Lighting', 'Stationery'],
  ValueChanged<String>? onSelected,
}) => ShadApp(
  theme: AppTheme.light(),
  home: Padding(
    padding: const EdgeInsets.all(24),
    child: Align(
      alignment: Alignment.topLeft,
      child: SizedBox(
        width: 420,
        child: ChoiceField(
          label: 'Category',
          value: value,
          options: options,
          placeholder: 'Choose a category',
          addNewLabel: 'Add a category',
          onAddNew: () {},
          onSelected: onSelected ?? (String _) {},
        ),
      ),
    ),
  ),
);

/// The row that carries [label] inside the open menu.
Finder _row(String label) => find.ancestor(
  of: find.text(label),
  matching: find.byType(AnimatedContainer),
);

ShapeDecoration _frame(WidgetTester tester, Finder row) =>
    tester.widget<AnimatedContainer>(row).decoration! as ShapeDecoration;

Future<TestGesture> _mouse(WidgetTester tester) async {
  // A real pointer, not a tap: hover is what the menu is being held to.
  final TestGesture gesture = await tester.createGesture(
    kind: PointerDeviceKind.mouse,
  );
  await gesture.addPointer(location: const Offset(1, 1));
  addTearDown(gesture.removePointer);
  return gesture;
}

void main() {
  testWidgets('an option lights up under the pointer', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(600, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();

    final TestGesture mouse = await _mouse(tester);
    await tester.tap(find.text('Choose a category'));
    await tester.pumpAndSettle();

    final ShadColorScheme scheme = AppTheme.light().colorScheme;
    final Finder desk = _row('Desk');

    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(
      _frame(tester, desk).color,
      AppTheme.hidden(scheme.border),
      reason: 'a row at rest is quiet, not filled',
    );

    await mouse.moveTo(tester.getCenter(find.text('Desk')));
    await tester.pumpAndSettle();
    expect(
      _frame(tester, desk).color,
      scheme.border,
      reason: 'the pointer must be visible on the row it is over',
    );

    await mouse.moveTo(const Offset(1, 1));
    await tester.pumpAndSettle();
    expect(_frame(tester, desk).color, AppTheme.hidden(scheme.border));
  });

  testWidgets('menu rows start at the left edge and stay on one line', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(600, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose a category'));
    await tester.pumpAndSettle();

    final Finder labels = find.descendant(
      of: find.byType(ChoiceField),
      matching: find.text('Desk'),
    );
    final Rect desk = tester.getRect(labels);
    final Rect lighting = tester.getRect(
      find.descendant(
        of: find.byType(ChoiceField),
        matching: find.text('Lighting'),
      ),
    );

    // The text starts at the same place on every row, close to the menu's
    // left edge, and each row is a 48 px target.
    expect(desk.left, lighting.left);
    expect(lighting.top - desk.top, inInclusiveRange(44, 52));

    // The menu is narrower than the field when the field is wide: a short list
    // of words does not need the full width.
    final Rect menu = tester.getRect(find.text('Add a category'));
    expect(menu.width, lessThan(420));
  });

  testWidgets('the menu has one frame, and it is the page\'s paper', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(600, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host());
    await tester.pumpAndSettle();

    // shadcn's popover paints a frame of its own behind whatever it is given.
    // Left on it shows a second corner a pixel away from the menu's, which is
    // what read as a smudge at the top left.
    final ShadPopover popover = tester.widget<ShadPopover>(
      find.byType(ShadPopover),
    );
    expect(popover.decoration?.disableSecondaryBorder, isTrue);
    expect(popover.decoration?.color, const Color(0x00000000));
    expect(popover.decoration?.border, ShadBorder.none);

    await tester.tap(find.text('Choose a category'));
    await tester.pumpAndSettle();

    // The raised surface is the page colour, not a white card on paper.
    final AppSurface surface = tester.widget<AppSurface>(
      find.descendant(
        of: find.byType(ChoiceField),
        matching: find.byType(AppSurface),
      ),
    );
    expect(surface.color, AppTheme.light().colorScheme.background);
  });

  testWidgets('the chosen option is marked', (WidgetTester tester) async {
    tester.view.physicalSize = const Size(600, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(value: 'Lighting'));
    await tester.pumpAndSettle();
    // Before the menu opens, the field is the only place the word appears.
    await tester.tap(find.text('Lighting'));
    await tester.pumpAndSettle();

    // With the menu open the chosen word is on screen twice, so the rows are
    // read from the scrolling list the menu draws them in.
    Finder row(String label) => find
        .ancestor(
          of: find.descendant(
            of: find.byType(SingleChildScrollView),
            matching: find.text(label),
          ),
          matching: find.byType(AnimatedContainer),
        )
        .first;

    final ShadColorScheme scheme = AppTheme.light().colorScheme;
    expect(_frame(tester, row('Lighting')).color, AppTheme.light().wash);
    expect(_frame(tester, row('Desk')).color, AppTheme.hidden(scheme.border));
  });
}
