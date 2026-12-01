import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'button_label.dart';
import 'skeleton.dart';

/// A read that is still loading, failed, or has an answer.
///
/// Every panel on every screen asks the same three questions, so the answer is
/// drawn once here. A failure keeps the retry beside the message instead of
/// leaving the person to reload the whole app.
///
/// [skeleton] is the loading answer, and it belongs to the screen: a table
/// passes its own headings and cells, a page passes its own panels. There is
/// no generic placeholder, because a grey rectangle tells a person nothing
/// about what is arriving.
class AsyncContent<T> extends StatelessWidget {
  const AsyncContent({
    required this.value,
    required this.builder,
    required this.onRetry,
    required this.skeleton,
    this.height = 140,
    super.key,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback onRetry;

  /// What the block looks like before its answer arrives.
  final Widget skeleton;

  /// The space a failure needs. The loading state sizes itself, because it is
  /// the real layout with grey values.
  final double height;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return value.when(
      loading: () => Semantics(
        container: true,
        label: 'Loading',
        liveRegion: true,
        // The placeholders are shapes; only the announcement is read out.
        child: ExcludeSemantics(child: Skeleton(child: skeleton)),
      ),
      error: (Object error, StackTrace stack) => SizedBox(
        height: height,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Semantics(
                liveRegion: true,
                child: Text(
                  '$error',
                  textAlign: TextAlign.center,
                  style: theme.muted,
                ),
              ),
              const SizedBox(height: Space.md),
              ShadButton.outline(
                height: 48,
                onPressed: onRetry,
                child: const ButtonLabel('Try again'),
              ),
            ],
          ),
        ),
      ),
      data: builder,
    );
  }
}

/// The honest state for "this read worked and there is nothing in it".
class EmptyState extends StatelessWidget {
  const EmptyState({
    required this.title,
    required this.body,
    this.icon = LucideIcons.inbox,
    this.action,
    super.key,
  });

  final String title;
  final String body;
  final IconData icon;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.lg),
      child: Column(
        children: <Widget>[
          Icon(icon, size: 24, color: theme.colorScheme.mutedForeground),
          const SizedBox(height: Space.sm),
          Text(title, textAlign: TextAlign.center, style: theme.bodyStrong),
          const SizedBox(height: 2),
          Text(body, textAlign: TextAlign.center, style: theme.muted),
          if (action case final Widget widget) ...<Widget>[
            const SizedBox(height: Space.md),
            widget,
          ],
        ],
      ),
    );
  }
}
