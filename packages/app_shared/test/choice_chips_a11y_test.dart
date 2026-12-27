import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/choice_chips.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

double _contrast(Color a, Color b) {
  final double la = a.computeLuminance();
  final double lb = b.computeLuminance();
  final double light = la > lb ? la : lb;
  final double dark = la > lb ? lb : la;
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  for (final ShadThemeData theme in <ShadThemeData>[
    AppTheme.light(),
    AppTheme.dark(),
  ]) {
    testWidgets(
      'a disabled selected choice stays readable in ${theme.brightness.name}',
      (WidgetTester tester) async {
        await tester.pumpWidget(
          ShadApp(
            theme: theme,
            home: Align(
              alignment: Alignment.topLeft,
              child: ChoiceChips<String>(
                values: const <String>['Today', 'Week'],
                selected: 'Today',
                labelOf: (String value) => value,
                enabled: false,
                onChoose: (_) {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final Text selected = tester.widget<Text>(find.text('Today'));
        final Color foreground = selected.style!.color!;
        final AnimatedContainer pill = tester.widget<AnimatedContainer>(
          find.ancestor(
            of: find.text('Today'),
            matching: find.byType(AnimatedContainer),
          ),
        );
        final Color fill = (pill.decoration! as ShapeDecoration).color!;

        expect(fill, theme.wash);
        expect(_contrast(foreground, fill), greaterThanOrEqualTo(4.5));
        expect(_contrast(foreground, theme.quiet), greaterThanOrEqualTo(4.5));
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('at large text a choice label wraps without an ellipsis', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(390, 700);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      ShadApp(
        theme: AppTheme.light(),
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 220,
            child: ChoiceChips<String>(
              values: const <String>['All categories', 'Desk'],
              selected: 'All categories',
              labelOf: (String value) => value,
              onChoose: (_) {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final Text label = tester.widget<Text>(find.text('All categories'));
    expect(label.maxLines, 2);
    expect(label.overflow, TextOverflow.visible);

    final Finder target = find.ancestor(
      of: find.text('All categories'),
      matching: find.byType(AppPressable),
    );
    expect(tester.getSize(target).height, greaterThanOrEqualTo(48));
    expect(tester.takeException(), isNull);
  });
}
