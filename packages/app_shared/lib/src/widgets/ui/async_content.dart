import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import 'button_label.dart';
import 'loading_trace.dart';

/// A read that is still loading, failed, or has an answer.
///
/// Every panel on every screen asks the same three questions, so the answer is
/// drawn once here. A failure keeps the retry beside the message instead of
/// leaving the person to reload the whole app.
///
/// [loading] is a sentence, not a placeholder: the app never guesses at the
/// shape of an answer it does not have yet. It reserves [height], so the page
/// does not jump when the real content arrives.
class AsyncContent<T> extends StatelessWidget {
  const AsyncContent({
    required this.value,
    required this.builder,
    required this.onRetry,
    this.loading = 'Loading',
    this.height = 140,
    super.key,
  });

  final AsyncValue<T> value;
  final Widget Function(T data) builder;
  final VoidCallback onRetry;

  /// What is being read, in the person's words.
  final String loading;

  /// The space the loading and failure states need.
  final double height;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return value.when(
      loading: () => LoadingTrace(label: loading, minHeight: height),
      error: (Object error, StackTrace stack) => Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.lg),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height > 200 ? 200 : height),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  _Plate(
                    icon: LucideIcons.cloudOff,
                    color: theme.dangerText,
                  ),
                  const SizedBox(height: Space.md),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      '$error',
                      textAlign: TextAlign.center,
                      style: theme.body,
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
      padding: const EdgeInsets.symmetric(vertical: Space.xl),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              _Plate(
                icon: icon,
                color: theme.colorScheme.mutedForeground,
              ),
              const SizedBox(height: Space.md),
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.cardTitle.copyWith(fontSize: 16),
              ),
              const SizedBox(height: Space.xs),
              Text(body, textAlign: TextAlign.center, style: theme.muted),
              if (action case final Widget widget) ...<Widget>[
                const SizedBox(height: Space.lg),
                widget,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A quiet disc that holds an icon, so an empty or failed block reads as a
/// deliberate state instead of a gap in the layout.
class _Plate extends StatelessWidget {
  const _Plate({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 44,
      height: 44,
      child: DecoratedBox(
        decoration: ShapeDecoration(
          color: color.withValues(alpha: .08),
          shape: const RoundedSuperellipseBorder(
            borderRadius: BorderRadius.all(Radius.circular(14)),
          ),
        ),
        child: Center(child: Icon(icon, size: 19, color: color)),
      ),
    );
  }
}
