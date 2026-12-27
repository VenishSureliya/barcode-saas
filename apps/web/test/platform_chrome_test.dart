import 'package:app_shared/app_shared.dart';
import 'package:app_shared/testing.dart';
import 'package:app_web/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

void main() {
  testWidgets('WebApp follows the dark-mode choice in system chrome', (
    WidgetTester tester,
  ) async {
    final List<MethodCall> calls = <MethodCall>[];
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (
      MethodCall call,
    ) async {
      if (call.method == 'SystemChrome.setSystemUIOverlayStyle') {
        calls.add(call);
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    // Put a known different style in place so the widget's first apply is not
    // deduplicated by SystemChrome's cache.
    SystemChrome.setSystemUIOverlayStyle(
      const SystemUiOverlayStyle(statusBarColor: Color(0xFF123456)),
    );

    await tester.pumpWidget(signedInApp(const WebApp()));
    await tester.pumpAndSettle();

    Map<Object?, Object?> lastStyle() =>
        calls.last.arguments as Map<Object?, Object?>;

    expect(calls, isNotEmpty);
    expect(
      lastStyle()['systemNavigationBarColor'],
      BrandColor.paper.toARGB32(),
    );
    expect(lastStyle()['statusBarIconBrightness'], 'Brightness.dark');
    expect(lastStyle()['systemNavigationBarIconBrightness'], 'Brightness.dark');

    final BuildContext page = tester.element(find.text('Total sales'));
    expect(ShadTheme.of(page).brightness, Brightness.light);

    calls.clear();
    ProviderScope.containerOf(page).read(darkModeProvider.notifier).set(true);
    await tester.pumpAndSettle();

    expect(calls, isNotEmpty);
    expect(lastStyle()['systemNavigationBarColor'], BrandColor.ink.toARGB32());
    expect(lastStyle()['statusBarIconBrightness'], 'Brightness.light');
    expect(lastStyle()['statusBarBrightness'], 'Brightness.dark');
    expect(
      lastStyle()['systemNavigationBarIconBrightness'],
      'Brightness.light',
    );
    expect(
      ShadTheme.of(tester.element(find.text('Total sales'))).brightness,
      Brightness.dark,
    );
  });
}
