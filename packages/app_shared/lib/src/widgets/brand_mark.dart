import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_theme.dart';
import 'ui/app_surface.dart';

/// The logo tile and wordmark. The only place the brand lockup is drawn.
class BrandMark extends StatelessWidget {
  const BrandMark({this.subtitle, this.footer, this.size = 34, super.key});

  /// Second line, usually the shop name. Omitted on narrow screens.
  final String? subtitle;

  /// Under the subtitle, e.g. the build number or an update chip.
  final Widget? footer;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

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
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'GStock',
                style: theme.cardTitle.copyWith(
                  fontSize: 17,
                  fontWeight: FontWeight.w500,
                  height: 1.2,
                  letterSpacing: -0.3,
                ),
              ),
              if (subtitle != null)
                Text(
                  subtitle!,
                  style: theme.tiny,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              if (footer != null)
                Padding(
                  padding: const EdgeInsets.only(top: Space.xs),
                  child: footer!,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
