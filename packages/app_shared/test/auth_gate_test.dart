import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

Widget _gate() => ShadApp(theme: AppTheme.light(), home: const AuthGate());

void main() {
  testWidgets('signed out lands on the sign-in form', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(signedOutApp(_gate()));
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsWidgets);
    expect(find.text('Needs restocking'), findsNothing);
  });

  testWidgets('signed in without a business lands on onboarding', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(onboardingApp(_gate()));
    await tester.pumpAndSettle();

    expect(find.text('One more step'), findsOneWidget);
    expect(find.text('Open a business'), findsOneWidget);
    expect(find.text('Join with a key'), findsOneWidget);
  });

  testWidgets('a member lands on the dashboard', (WidgetTester tester) async {
    await tester.pumpWidget(signedInApp(_gate()));
    await tester.pumpAndSettle();

    expect(find.text('Outlets this month'), findsOneWidget);
    expect(find.text('Sign in'), findsNothing);
  });
}
