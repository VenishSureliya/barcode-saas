import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'app_theme.dart';
import 'browser_chrome.dart';

/// Maps the app's light/dark surfaces to native system bars and browser chrome.
///
/// The status bar is transparent over the app's own background; the navigation
/// bar matches the page so Android does not keep a paper/blue strip in dark
/// mode, and icon brightness flips with the surface for contrast.
abstract final class AppSystemChrome {
  static Color backgroundColor(Brightness brightness) =>
      brightness == Brightness.dark ? BrandColor.ink : BrandColor.paper;

  static String backgroundColorHex(Brightness brightness) {
    final int rgb = backgroundColor(brightness).toARGB32() & 0x00FFFFFF;
    return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
  }

  static String colorScheme(Brightness brightness) =>
      brightness == Brightness.dark ? 'dark' : 'light';

  static SystemUiOverlayStyle overlayStyle(Brightness brightness) {
    final bool dark = brightness == Brightness.dark;
    final Color background = backgroundColor(brightness);
    return SystemUiOverlayStyle(
      statusBarColor: const Color(0x00000000),
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: dark ? Brightness.dark : Brightness.light,
      systemNavigationBarColor: background,
      systemNavigationBarDividerColor: background,
      systemNavigationBarIconBrightness: dark
          ? Brightness.light
          : Brightness.dark,
      systemStatusBarContrastEnforced: false,
      systemNavigationBarContrastEnforced: false,
    );
  }

  /// Applies native system bars and, on the web, the browser page chrome.
  static void apply(Brightness brightness) {
    SystemChrome.setSystemUIOverlayStyle(overlayStyle(brightness));
    if (kIsWeb) {
      applyBrowserChrome(
        themeColor: backgroundColorHex(brightness),
        colorScheme: colorScheme(brightness),
      );
    }
  }
}

/// Wraps the app's navigator so system bars and, on the web, the browser
/// theme-colour follow the active theme instead of staying on the light shell.
class AppPlatformChrome extends StatefulWidget {
  const AppPlatformChrome({
    required this.brightness,
    required this.child,
    super.key,
  });

  final Brightness brightness;
  final Widget child;

  @override
  State<AppPlatformChrome> createState() => _AppPlatformChromeState();
}

class _AppPlatformChromeState extends State<AppPlatformChrome> {
  @override
  void initState() {
    super.initState();
    AppSystemChrome.apply(widget.brightness);
  }

  @override
  void didUpdateWidget(AppPlatformChrome oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.brightness != widget.brightness) {
      AppSystemChrome.apply(widget.brightness);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AppSystemChrome.overlayStyle(widget.brightness),
      child: widget.child,
    );
  }
}
