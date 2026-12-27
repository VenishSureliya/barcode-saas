import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import 'app_pressable.dart';
import 'loading_trace.dart';

/// One decision in an approval queue: the facts on the left, the answers on
/// the right. A narrow card stacks the actions under the facts, right-aligned,
/// so they stay 48 px targets instead of shrinking into the text.
class ApprovalRow extends StatelessWidget {
  const ApprovalRow({
    required this.details,
    required this.actions,
    this.onOpen,
    super.key,
  });

  final Widget details;
  final Widget actions;

  /// When set, the fact block opens a page. There is deliberately no hover
  /// fill on an approval row; keyboard focus still gets its ring.
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final Widget body = onOpen == null
        ? details
        : _OpenableDetails(onTap: onOpen!, child: details);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 560;
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: body),
              const SizedBox(width: Space.lg),
              actions,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            body,
            const SizedBox(height: Space.sm),
            Align(alignment: Alignment.centerRight, child: actions),
          ],
        );
      },
    );
  }
}

class _OpenableDetails extends StatelessWidget {
  const _OpenableDetails({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return AppPressable(
      onTap: onTap,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          decoration: ShapeDecoration(
            color: AppTheme.hidden(theme.colorScheme.accent),
            shape: AppTheme.squircle(
              radius: const BorderRadius.all(Radius.circular(8)),
              color: state.focused
                  ? theme.colorScheme.ring
                  : AppTheme.hidden(theme.colorScheme.ring),
              width: 2,
            ),
          ),
          child: child,
        );
      },
    );
  }
}

/// Approve and decline as two quiet icon controls.
///
/// They carry no resting or hover fill; the tick and cross do the talking.
/// Sixteen pixels of space between them keeps the two targets distinct.
class ApprovalActions extends StatelessWidget {
  const ApprovalActions({
    required this.onApprove,
    required this.onDecline,
    this.subject = '',
    this.busy = false,
    super.key,
  });

  final VoidCallback onApprove;
  final VoidCallback onDecline;

  /// The person or proposal being decided, used to name each control for a
  /// screen reader and its tooltip.
  final String subject;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String workingLabel = subject.isEmpty
        ? 'Saving decision'
        : 'Saving decision for $subject';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (busy) ...<Widget>[
          Semantics(
            container: true,
            liveRegion: true,
            label: workingLabel,
            child: const BusyDots(size: 4),
          ),
          const SizedBox(width: Space.sm),
        ],
        _IconAction(
          icon: LucideIcons.check,
          verb: 'Approve',
          subject: subject,
          color: theme.colorScheme.primary,
          onTap: busy ? null : onApprove,
        ),
        const SizedBox(width: Space.lg),
        _IconAction(
          icon: LucideIcons.x,
          verb: 'Decline',
          subject: subject,
          color: theme.colorScheme.mutedForeground,
          onTap: busy ? null : onDecline,
        ),
      ],
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction({
    required this.icon,
    required this.verb,
    required this.subject,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String verb;
  final String subject;
  final Color color;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool enabled = onTap != null;
    final String label = subject.isEmpty ? verb : '$verb $subject';
    final bool reduced = Motion.reduced(context);
    return ShadTooltip(
      builder: (BuildContext context) => Text(verb),
      effects: reduced
          ? const <AnimateEffect<dynamic>>[]
          : const <AnimateEffect<dynamic>>[
              FadeEffect(duration: Motion.base, curve: Motion.standard),
            ],
      duration: Motion.of(context, Motion.base),
      reverseDuration: Motion.of(context, Motion.fast),
      child: AppPressable(
        enabled: enabled,
        onTap: onTap ?? () {},
        label: label,
        excludeSemantics: true,
        builder: (BuildContext context, PressableState state) {
          return AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            curve: Motion.standard,
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: ShapeDecoration(
              shape: AppTheme.squircle(
                radius: AppTheme.radius,
                color: state.focused
                    ? theme.colorScheme.ring
                    : AppTheme.hidden(theme.colorScheme.ring),
                width: 2,
              ),
            ),
            child: Icon(
              icon,
              size: 20,
              color: enabled
                  ? color
                  : theme.colorScheme.mutedForeground.withValues(alpha: .35),
            ),
          );
        },
      ),
    );
  }
}
