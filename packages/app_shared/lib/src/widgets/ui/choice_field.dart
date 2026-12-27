import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import 'app_field.dart';
import 'app_pressable.dart';
import 'app_row_button.dart';
import 'app_surface.dart';

/// A list of the words a shop already uses, with the current one showing.
///
/// Typing a category forty times is how a catalogue grows three spellings of
/// "Dairy". A menu of what exists is shorter to use and keeps the catalogue
/// consistent; the last row opens the door for a word that is genuinely new.
/// It is a menu, not a text box, so a shopkeeper of any age can pick from it
/// without knowing what to type.
class ChoiceField extends StatefulWidget {
  const ChoiceField({
    required this.label,
    required this.options,
    required this.value,
    required this.onSelected,
    this.hint,
    this.error,
    this.placeholder = 'Choose an option',
    this.addNewLabel = 'Add a new one',
    this.onAddNew,
    this.enabled = true,
    this.maxHeight = 320,
    super.key,
  });

  final String label;

  /// In the order the menu shows them; the form passes a sorted list.
  final List<String> options;

  final String? value;
  final ValueChanged<String> onSelected;
  final String? hint;
  final String? error;
  final String placeholder;

  /// The row at the foot of the menu, e.g. "Add a category". Hidden when
  /// [onAddNew] is null.
  final String addNewLabel;
  final VoidCallback? onAddNew;

  final bool enabled;
  final double maxHeight;

  @override
  State<ChoiceField> createState() => _ChoiceFieldState();
}

class _ChoiceFieldState extends State<ChoiceField> {
  final ShadPopoverController _popover = ShadPopoverController();

  @override
  void dispose() {
    _popover.dispose();
    super.dispose();
  }

  void _choose(String option) {
    _popover.hide();
    if (option != widget.value) widget.onSelected(option);
  }

  void _addNew() {
    _popover.hide();
    widget.onAddNew?.call();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final String? value = widget.value;

    return AppField(
      label: widget.label,
      hint: widget.hint,
      error: widget.error,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // A menu is a short list of words, not a second page: it keeps the
          // field's width when the field is narrow and stops growing at 340,
          // because 600 px of empty row for "Desk" is what makes a dropdown
          // look unfinished.
          final double width = constraints.maxWidth.isFinite
              ? math.min(constraints.maxWidth, 340)
              : 280;

          final bool reduced = Motion.reduced(context);

          return ShadPopover(
            controller: _popover,
            effects: reduced
                ? const <AnimateEffect<dynamic>>[]
                : const <AnimateEffect<dynamic>>[
                    FadeEffect(duration: Motion.base, curve: Motion.standard),
                  ],
            reverseDuration: Motion.of(context, Motion.fast),
            padding: EdgeInsets.zero,
            // shadcn paints a second surface behind the popover's child: its
            // own rounded border and a painted outward border. Left on, the
            // two corners disagree by a pixel and the menu reads as a smudge
            // at the top left. The menu's surface is [AppSurface] below, so
            // this one paints nothing - including the secondary border, which
            // `ShadDecoration.none` leaves in place (the popover copies one in
            // afterwards without a colour, which still draws its corner).
            decoration: const ShadDecoration(
              canMerge: false,
              border: ShadBorder.none,
              focusedBorder: ShadBorder.none,
              errorBorder: ShadBorder.none,
              secondaryBorder: ShadBorder.none,
              secondaryFocusedBorder: ShadBorder.none,
              secondaryErrorBorder: ShadBorder.none,
              disableSecondaryBorder: true,
              color: Color(0x00000000),
            ),
            shadows: const <BoxShadow>[],
            anchor: const ShadAnchorAuto(
              offset: Offset(0, 4),
              fallback: ShadAnchorAuto(
                offset: Offset(0, -4),
                followerAnchor: Alignment.topCenter,
                targetAnchor: Alignment.bottomCenter,
              ),
            ),
            popover: (BuildContext context) => SizedBox(
              width: width,
              child: AppSurface(
                // The menu is the page, raised: same paper, a hairline, and the
                // gap under the field. A white panel on a warm page was the
                // thing that looked unfinished.
                color: scheme.background,
                padding: const EdgeInsets.all(Space.xs),
                radius: AppTheme.radius,
                // shadcn centres a popover's text; a list of choices reads
                // from the left like every other list in the app.
                child: DefaultTextStyle.merge(
                  textAlign: TextAlign.start,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: widget.maxHeight),
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          for (final String option in widget.options)
                            AppRowButton(
                              onPressed: () => _choose(option),
                              selected: option == value,
                              label: option,
                              excludeSemantics: true,
                              // On paper, muted is invisible: the border tone
                              // is the smallest step that still reads as a
                              // hover, and wash marks the choice.
                              hoverColor: scheme.border,
                              selectedColor: theme.wash,
                              padding: const EdgeInsets.symmetric(
                                horizontal: Space.sm + 2,
                                vertical: 2,
                              ),
                              child: Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      option,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.start,
                                      style: theme.body,
                                    ),
                                  ),
                                  if (option == value)
                                    Icon(
                                      LucideIcons.check,
                                      size: 16,
                                      color: theme.link,
                                    ),
                                ],
                              ),
                            ),
                          if (widget.onAddNew != null) ...<Widget>[
                            // Space, not a rule: the gap says "this is a
                            // different kind of choice" without drawing a line.
                            const SizedBox(height: Space.xs),
                            AppRowButton(
                              onPressed: _addNew,
                              hoverColor: scheme.border,
                              child: Row(
                                children: <Widget>[
                                  Icon(
                                    LucideIcons.plus,
                                    size: 16,
                                    color: theme.link,
                                  ),
                                  const SizedBox(width: Space.sm),
                                  Expanded(
                                    child: Text(
                                      widget.addNewLabel,
                                      textAlign: TextAlign.start,
                                      style: theme.bodyStrong.copyWith(
                                        color: theme.link,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            child: AppPressable(
              onTap: _popover.toggle,
              enabled: widget.enabled,
              label: widget.label,
              value: value ?? 'none chosen',
              excludeSemantics: true,
              builder: (BuildContext context, PressableState state) {
                return AnimatedContainer(
                  duration: Motion.of(context, Motion.fast),
                  curve: Motion.standard,
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: Space.sm,
                  ),
                  decoration: ShapeDecoration(
                    color: state.hovered ? scheme.muted : null,
                    shape: AppTheme.squircle(
                      color: state.focused ? scheme.ring : scheme.border,
                      width: state.focused ? 2 : 1,
                    ),
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          value ?? widget.placeholder,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: value == null
                              ? theme.body.copyWith(
                                  color: scheme.mutedForeground,
                                )
                              : theme.body,
                        ),
                      ),
                      const SizedBox(width: Space.sm),
                      Icon(
                        LucideIcons.chevronDown,
                        size: 16,
                        color: scheme.mutedForeground,
                      ),
                    ],
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
