import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/widgets/ui/loading_trace.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _light(Widget home) => ShadApp(theme: AppTheme.light(), home: home);

void main() {
  test('busy labels end in a typographic ellipsis, never a question', () {
    expect(busyLabel('Reading the catalogue'), 'Reading the catalogue…');
    expect(busyLabel('Preparing?'), 'Preparing…');
    expect(busyLabel('Downloading...'), 'Downloading…');
    expect(busyLabel('Checking…'), 'Checking…');
    expect(busyLabel('Cancelling?'), 'Cancelling…');
  });

  testWidgets('the launch label ends in an ellipsis', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      _light(const SplashScreen(label: 'Checking your session')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Checking your session…'), findsOneWidget);
    expect(find.textContaining('?'), findsNothing);
  });

  testWidgets('a loading trace shows its label as a state, not a question', (
    WidgetTester tester,
  ) async {
    final SemanticsHandle semantics = tester.ensureSemantics();
    await tester.pumpWidget(_light(const LoadingTrace(label: 'Preparing?')));
    await tester.pump();

    expect(find.text('Preparing…'), findsOneWidget);
    expect(find.textContaining('?'), findsNothing);
    expect(find.bySemanticsLabel('Preparing. Loading.'), findsOneWidget);
    semantics.dispose();
  });
}
