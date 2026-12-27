import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('the shell titles the route and keeps Title.color on theme', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final ValueNotifier<bool> dark = ValueNotifier<bool>(false);
    addTearDown(dark.dispose);

    final GoRouter router = buildAppRouter(
      session: demoSession,
      member: demoMember,
      initialLocation: AppPath.dashboard,
      chrome: (BuildContext context, Widget child) =>
          AppChrome(session: demoSession, member: demoMember, child: child),
    );

    await tester.pumpWidget(
      signedInApp(
        ValueListenableBuilder<bool>(
          valueListenable: dark,
          builder: (BuildContext context, bool isDark, Widget? _) =>
              ShadApp.router(
                theme: isDark ? AppTheme.dark() : AppTheme.light(),
                routerConfig: router,
              ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Title title() {
      final Finder finder = find.byWidgetPredicate(
        (Widget widget) =>
            widget is Title && widget.title.endsWith(' — GStock'),
      );
      expect(finder, findsOneWidget);
      return tester.widget<Title>(finder);
    }

    expect(title().title, 'Dashboard — GStock');
    expect(title().color, AppTheme.light().colorScheme.background);

    router.go(AppPath.inventory);
    await tester.pumpAndSettle();
    expect(title().title, 'Inventory — GStock');
    expect(title().color, AppTheme.light().colorScheme.background);

    dark.value = true;
    await tester.pumpAndSettle();
    expect(title().title, 'Inventory — GStock');
    expect(title().color, AppTheme.dark().colorScheme.background);

    dark.value = false;
    await tester.pumpAndSettle();
    expect(title().color, AppTheme.light().colorScheme.background);
  });
}
