import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';

/// A card surface with squircle corners.
///
/// shadcn's [ShadCard] paints a [BoxDecoration], whose corners are quarter
/// circles. This paints the same kind of surface with
/// [RoundedSuperellipseBorder] instead, and leaves the padding, colour and
/// border to the caller, so a panel, a stat tile and a key block all share the
/// same corner curve.
class AppSurface extends StatelessWidget {
  const AppSurface({
    required this.child,
    this.padding,
    this.margin,
    this.width,
    this.height,
    this.alignment,
    this.constraints,
    this.color,
    this.borderColor,
    this.radius,
    this.shadows = const <BoxShadow>[],
    this.clip = false,
    super.key,
  });

  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final double? width;
  final double? height;
  final AlignmentGeometry? alignment;
  final BoxConstraints? constraints;

  /// Defaults to the theme's card colour.
  final Color? color;

  /// Defaults to the theme's hairline border colour. Pass
  /// `const Color(0x00000000)` for a transparent outline that keeps the
  /// content inset unchanged.
  final Color? borderColor;

  /// Defaults to [AppTheme.panelRadius].
  final BorderRadiusGeometry? radius;

  final List<BoxShadow> shadows;

  /// Clip the child to the squircle. Needed when the child paints its own
  /// background or draws to the edge.
  final bool clip;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Container(
      width: width,
      height: height,
      alignment: alignment,
      constraints: constraints,
      margin: margin,
      padding: padding,
      clipBehavior: clip ? Clip.antiAlias : Clip.none,
      decoration: AppTheme.surface(
        color: color ?? theme.colorScheme.card,
        borderColor: borderColor ?? theme.colorScheme.border,
        radius: radius,
        shadows: shadows,
      ),
      child: child,
    );
  }
}
