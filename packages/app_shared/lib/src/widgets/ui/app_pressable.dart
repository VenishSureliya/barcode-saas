import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// The interaction states a pressable surface can be in.
@immutable
class PressableState {
  const PressableState({
    this.hovered = false,
    this.focused = false,
    this.pressed = false,
  });

  final bool hovered;
  final bool focused;
  final bool pressed;

  bool get any => hovered || focused || pressed;
}

typedef PressableBuilder = Widget Function(
  BuildContext context,
  PressableState state,
);

/// A pointer, keyboard and screen-reader friendly tap target.
///
/// Navigation items, the account row and other custom surfaces need more than
/// [GestureDetector]: Enter and Space must work, focus must be visible, and
/// TalkBack must hear a button. Building all three in one place keeps the
/// behaviour identical everywhere instead of drifting per call site.
class AppPressable extends StatefulWidget {
  const AppPressable({
    required this.onTap,
    required this.builder,
    this.label,
    this.value,
    this.selected,
    this.enabled = true,
    this.excludeSemantics = false,
    this.cursor = SystemMouseCursors.click,
    this.focusNode,
    super.key,
  });

  final VoidCallback onTap;
  final PressableBuilder builder;

  /// Screen-reader label. Omit when the child already reads well.
  final String? label;
  final String? value;

  /// Set for tabs and nav items so the current one is announced.
  final bool? selected;
  final bool enabled;

  /// True when [label] fully replaces the child's text for screen readers.
  final bool excludeSemantics;
  final MouseCursor cursor;
  final FocusNode? focusNode;

  @override
  State<AppPressable> createState() => _AppPressableState();
}

class _AppPressableState extends State<AppPressable> {
  bool _hovered = false;
  bool _focused = false;
  bool _pressed = false;

  void _setHovered(bool value) {
    if (_hovered == value) return;
    setState(() => _hovered = value);
  }

  void _setPressed(bool value) {
    if (_pressed == value) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final VoidCallback? onTap = widget.enabled ? widget.onTap : null;

    return FocusableActionDetector(
      enabled: widget.enabled,
      focusNode: widget.focusNode,
      onShowFocusHighlight: (bool value) => setState(() => _focused = value),
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: <Type, Action<Intent>>{
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (ActivateIntent intent) {
            onTap?.call();
            return null;
          },
        ),
      },
      child: Semantics(
        container: true,
        button: true,
        enabled: widget.enabled,
        selected: widget.selected,
        label: widget.label,
        value: widget.value,
        onTap: onTap,
        excludeSemantics: widget.excludeSemantics,
        child: MouseRegion(
          cursor: widget.enabled ? widget.cursor : SystemMouseCursors.basic,
          // Hover is tracked here rather than left to the focus highlight,
          // which stays off until the app has seen a keyboard or a mouse
          // press. A row under the pointer has to answer on the way in, or a
          // menu reads as dead.
          onEnter: (PointerEnterEvent _) => _setHovered(true),
          onExit: (PointerExitEvent _) => _setHovered(false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: widget.enabled ? (_) => _setPressed(true) : null,
            onTapUp: widget.enabled ? (_) => _setPressed(false) : null,
            onTapCancel: widget.enabled ? () => _setPressed(false) : null,
            onTap: onTap,
            child: widget.builder(
              context,
              PressableState(
                hovered: _hovered,
                focused: _focused,
                pressed: _pressed,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
