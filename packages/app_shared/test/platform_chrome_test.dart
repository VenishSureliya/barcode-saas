import 'package:app_shared/app_shared.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppSystemChrome', () {
    test('maps light to paper and dark to ink', () {
      expect(
        AppSystemChrome.backgroundColor(Brightness.light),
        BrandColor.paper,
      );
      expect(AppSystemChrome.backgroundColor(Brightness.dark), BrandColor.ink);
      expect(AppSystemChrome.backgroundColorHex(Brightness.light), '#F7F3EB');
      expect(AppSystemChrome.backgroundColorHex(Brightness.dark), '#0B1118');
      expect(AppSystemChrome.colorScheme(Brightness.light), 'light');
      expect(AppSystemChrome.colorScheme(Brightness.dark), 'dark');
    });

    test('light style uses dark icons over paper navigation', () {
      final SystemUiOverlayStyle style = AppSystemChrome.overlayStyle(
        Brightness.light,
      );

      expect(style.statusBarColor, const Color(0x00000000));
      expect(style.statusBarIconBrightness, Brightness.dark);
      expect(style.statusBarBrightness, Brightness.light);
      expect(style.systemNavigationBarColor, BrandColor.paper);
      expect(style.systemNavigationBarDividerColor, BrandColor.paper);
      expect(style.systemNavigationBarIconBrightness, Brightness.dark);
      expect(style.systemStatusBarContrastEnforced, isFalse);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
    });

    test('dark style uses light icons over ink navigation', () {
      final SystemUiOverlayStyle style = AppSystemChrome.overlayStyle(
        Brightness.dark,
      );

      expect(style.statusBarColor, const Color(0x00000000));
      expect(style.statusBarIconBrightness, Brightness.light);
      expect(style.statusBarBrightness, Brightness.dark);
      expect(style.systemNavigationBarColor, BrandColor.ink);
      expect(style.systemNavigationBarDividerColor, BrandColor.ink);
      expect(style.systemNavigationBarIconBrightness, Brightness.light);
      expect(style.systemStatusBarContrastEnforced, isFalse);
      expect(style.systemNavigationBarContrastEnforced, isFalse);
    });

    testWidgets('the chrome widget sends matching styles to the platform', (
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

      // Put a known different style in place so the widget's first apply is
      // not deduplicated by SystemChrome's cache.
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(statusBarColor: Color(0xFF123456)),
      );
      await tester.pump();
      calls.clear();

      await tester.pumpWidget(
        const AppPlatformChrome(
          brightness: Brightness.light,
          child: SizedBox(),
        ),
      );
      await tester.pump();

      expect(calls, hasLength(1));
      Map<Object?, Object?> args =
          calls.single.arguments as Map<Object?, Object?>;
      expect(args['statusBarColor'], 0x00000000);
      expect(args['statusBarIconBrightness'], 'Brightness.dark');
      expect(args['statusBarBrightness'], 'Brightness.light');
      expect(args['systemNavigationBarColor'], BrandColor.paper.toARGB32());
      expect(args['systemNavigationBarIconBrightness'], 'Brightness.dark');
      expect(args['systemStatusBarContrastEnforced'], isFalse);
      expect(args['systemNavigationBarContrastEnforced'], isFalse);

      final AnnotatedRegion<SystemUiOverlayStyle> region = tester.widget(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
      );
      expect(region.value, AppSystemChrome.overlayStyle(Brightness.light));

      calls.clear();
      await tester.pumpWidget(
        const AppPlatformChrome(brightness: Brightness.dark, child: SizedBox()),
      );
      await tester.pump();

      expect(calls, hasLength(1));
      args = calls.single.arguments as Map<Object?, Object?>;
      expect(args['statusBarIconBrightness'], 'Brightness.light');
      expect(args['statusBarBrightness'], 'Brightness.dark');
      expect(args['systemNavigationBarColor'], BrandColor.ink.toARGB32());
      expect(args['systemNavigationBarIconBrightness'], 'Brightness.light');

      // Rebuilding with the same brightness does not repaint or resend chrome.
      calls.clear();
      await tester.pumpWidget(
        const AppPlatformChrome(
          brightness: Brightness.dark,
          child: ColoredBox(color: Color(0xFF000000)),
        ),
      );
      await tester.pump();
      expect(calls, isEmpty);
    });
  });
}
