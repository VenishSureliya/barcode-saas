import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_theme.dart';
import 'ui/app_surface.dart';

/// The logo tile and wordmark. The only place the brand lockup is drawn.
class BrandMark extends StatelessWidget {
  const BrandMark({
    this.subtitle,
    this.footer,
    this.size = 34,
    this.showMark = true,
    this.titleSize = 17,
    super.key,
  });

  /// Second line. The rail puts the business switcher here, so this is a widget
  /// rather than a string: the shop's name is a control, not a caption.
  final Widget? subtitle;

  /// Under the subtitle, e.g. the build number or an update chip.
  final Widget? footer;
  final double size;

  /// The rail uses the wordmark on its own, without the logo tile.
  final bool showMark;

  /// Size of the "GStock" wordmark.
  final double titleSize;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          'GStock',
          style: theme.cardTitle.copyWith(
            fontSize: titleSize,
            fontWeight: showMark ? FontWeight.w500 : FontWeight.w600,
            height: 1.2,
            letterSpacing: showMark ? -0.3 : -0.5,
          ),
        ),
        if (subtitle case final Widget widget)
          DefaultTextStyle.merge(style: theme.tiny, child: widget),
        if (footer != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: footer!,
          ),
      ],
    );

    if (!showMark) return words;

    return Row(
      children: <Widget>[
        AppSurface(
          width: size,
          height: size,
          alignment: Alignment.center,
          color: theme.colorScheme.primary,
          borderColor: const Color(0x00000000),
          radius: BorderRadius.circular(size * 0.3),
          child: ExcludeSemantics(
            child: Icon(
              LucideIcons.boxes,
              size: size * 0.5,
              color: theme.colorScheme.primaryForeground,
            ),
          ),
        ),
        const SizedBox(width: Space.md - 2),
        Expanded(child: words),
      ],
    );
  }
}
