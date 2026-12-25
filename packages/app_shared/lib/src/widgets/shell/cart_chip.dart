import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../navigation/app_paths.dart';
import '../../providers/sale_providers.dart';
import '../../theme/app_theme.dart';
import '../../theme/motion.dart';
import '../ui/app_pressable.dart';
import '../ui/app_surface.dart';

/// Width of the primary View cart pill.
const double _viewCartWidth = 104;

/// Width of the confirmation slot that slides in from the right.
const double _removeSlotWidth = 108;

/// The floating cart chip, shown across the app briefly while the sale has
/// items.
///
/// It fills the available phone width like a bottom cart strip: the sale
/// summary and View cart action sit on the left, with the X on the right. It
/// sits above the tab bar and clears itself after three seconds; changing the
/// basket brings it back for another look.
///
/// Tapping X does not dismiss the chip immediately; the row slides left in
/// place to reveal a Remove confirmation in the same chip, and confirming
/// clears the current sale. Tapping X again cancels.
class CartChip extends ConsumerStatefulWidget {
  const CartChip({this.onOpenCart, super.key});

  /// Opens the Cart page with the current page as its Back hint.
  final VoidCallback? onOpenCart;

  @override
  ConsumerState<CartChip> createState() => _CartChipState();
}

class _CartChipState extends ConsumerState<CartChip> {
  static const Duration _stay = Duration(seconds: 3);

  Timer? _hideTimer;
  bool _visible = false;
  bool _confirming = false;
  bool _removeMounted = false;

  static bool _hasItems(List<SaleBasketLine> lines) =>
      lines.any((SaleBasketLine line) => line.quantity > 0);

  @override
  void initState() {
    super.initState();
    _visible = _hasItems(ref.read(saleBasketProvider));
    if (_visible) _armHide();
    ref.listenManual<List<SaleBasketLine>>(saleBasketProvider, (
      List<SaleBasketLine>? previous,
      List<SaleBasketLine> next,
    ) {
      if (identical(previous, next)) return;
      final bool show = _hasItems(next);
      _hideTimer?.cancel();
      setState(() {
        _visible = show;
        _confirming = false;
        _removeMounted = false;
      });
      if (show) _armHide();
    });
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  void _armHide() {
    _hideTimer?.cancel();
    // Confirming removal is an explicit choice: keep the strip on screen until
    // the reader presses Remove or cancels it, never hide it out from under.
    if (_confirming) return;
    _hideTimer = Timer(_stay, () {
      if (!mounted || _confirming) return;
      setState(() {
        _visible = false;
        _confirming = false;
        _removeMounted = false;
      });
    });
  }

  void _setConfirming(bool value) {
    if (value == _confirming) return;
    _hideTimer?.cancel();
    setState(() {
      _confirming = value;
      if (value) _removeMounted = true;
    });
    if (!value) _armHide();
  }

  void _resetConfirmation() {
    if (!_confirming && !_removeMounted) return;
    setState(() {
      _confirming = false;
      _removeMounted = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final List<SaleBasketLine> lines = ref.watch(saleBasketProvider);
    final double count = lines.fold<double>(
      0,
      (double sum, SaleBasketLine line) =>
          sum + (line.quantity > 0 ? line.quantity : 0),
    );
    final Widget chip = count <= 0
        ? const SizedBox.shrink()
        : _chip(context, lines, count);
    final Duration motion = Motion.of(context, Motion.base);

    return IgnorePointer(
      ignoring: !_visible,
      child: AnimatedSwitcher(
        duration: motion,
        switchInCurve: Motion.standard,
        switchOutCurve: Motion.standard,
        transitionBuilder: (Widget child, Animation<double> animation) {
          final Animation<Offset> slide = Tween<Offset>(
            begin: const Offset(0, .08),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: animation, curve: Motion.standard));
          return FadeTransition(
            opacity: animation,
            child: SlideTransition(position: slide, child: child),
          );
        },
        child: _visible && count > 0
            ? KeyedSubtree(
                key: const ValueKey<String>('cart-chip'),
                child: chip,
              )
            : const SizedBox.shrink(key: ValueKey<String>('cart-chip-hidden')),
      ),
    );
  }

  Widget _chip(BuildContext context, List<SaleBasketLine> lines, double count) {
    final int total = lines.fold<int>(
      0,
      (int sum, SaleBasketLine line) => sum + line.totalPaise,
    );
    final String countText = count == 1
        ? '1 item'
        : '${formatQty(count)} items';
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final Duration slide = Motion.of(context, Motion.base);

    void openCart() {
      _resetConfirmation();
      final VoidCallback? open = widget.onOpenCart;
      if (open != null) {
        open();
      } else {
        context.go(AppPath.cart);
      }
    }

    void remove() {
      _resetConfirmation();
      ref.read(saleBasketProvider.notifier).clear();
    }

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 480),
      child: SizedBox(
        width: double.infinity,
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final double width = constraints.maxWidth;
            final double shift = _removeSlotWidth / width;

            return AppSurface(
              padding: EdgeInsets.zero,
              color: scheme.card,
              borderColor: scheme.border,
              radius: BorderRadius.circular(999),
              clip: true,
              child: Stack(
                children: <Widget>[
                  AnimatedSlide(
                    duration: slide,
                    curve: Motion.standard,
                    offset: Offset(_confirming ? -shift : 0, 0),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 64),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: _CartSummary(
                              countText: countText,
                              total: formatPaise(total),
                              onTap: openCart,
                            ),
                          ),
                          const SizedBox(width: Space.sm),
                          _ViewCartButton(
                            countText: countText,
                            total: total,
                            onTap: openCart,
                          ),
                          const SizedBox(width: Space.xs),
                          _DismissButton(
                            confirming: _confirming,
                            onTap: () => _setConfirming(!_confirming),
                          ),
                          const SizedBox(width: 6),
                        ],
                      ),
                    ),
                  ),
                  if (_removeMounted)
                    Positioned(
                      top: 0,
                      right: 0,
                      bottom: 0,
                      width: _removeSlotWidth,
                      child: IgnorePointer(
                        ignoring: !_confirming,
                        child: ExcludeSemantics(
                          excluding: !_confirming,
                          child: AnimatedSlide(
                            duration: slide,
                            curve: Motion.standard,
                            offset: Offset(_confirming ? 0 : 1, 0),
                            onEnd: () {
                              if (!_confirming && _removeMounted && mounted) {
                                setState(() => _removeMounted = false);
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.only(
                                top: Space.sm,
                                right: 6,
                                bottom: Space.sm,
                              ),
                              child: _RemoveButton(onPressed: remove),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

/// The left-hand side of the strip: what is in the sale and how much it comes
/// to. Tapping it opens the same Cart page as the primary button.
class _CartSummary extends StatelessWidget {
  const _CartSummary({
    required this.countText,
    required this.total,
    required this.onTap,
  });

  final String countText;
  final String total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onTap,
      label: 'Open cart, $countText, $total',
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.only(
            left: 14,
            right: Space.xs,
            top: Space.sm,
            bottom: Space.sm,
          ),
          color: state.hovered ? scheme.accent : null,
          child: Row(
            children: <Widget>[
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: ShapeDecoration(
                  color: theme.wash,
                  shape: AppTheme.squircle(radius: BorderRadius.circular(10)),
                ),
                child: Icon(
                  LucideIcons.shoppingCart,
                  size: 17,
                  color: theme.link,
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      'In cart',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.bodyStrong.copyWith(fontSize: 14),
                    ),
                    Text(
                      '$countText · $total',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.tiny,
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// The filled action that opens the Cart page, matching the primary button in
/// the reference strip.
class _ViewCartButton extends StatelessWidget {
  const _ViewCartButton({
    required this.countText,
    required this.total,
    required this.onTap,
  });

  final String countText;
  final int total;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onTap,
      label: 'View cart, $countText, ${formatPaise(total)}',
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        final Color fill = state.pressed
            ? Color.lerp(scheme.primary, scheme.foreground, .14) ??
                  scheme.primary
            : state.hovered
            ? Color.lerp(scheme.primary, scheme.foreground, .08) ??
                  scheme.primary
            : scheme.primary;
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          width: _viewCartWidth,
          height: 48,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: ShapeDecoration(
            color: fill,
            shape: AppTheme.squircle(radius: BorderRadius.circular(999)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'View cart',
              maxLines: 1,
              softWrap: false,
              style: theme.bodyStrong.copyWith(
                color: scheme.primaryForeground,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The X at the end of the strip. Its first tap reveals the Remove confirmation;
/// while the confirmation is open it cancels it.
class _DismissButton extends StatelessWidget {
  const _DismissButton({required this.confirming, required this.onTap});

  final bool confirming;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onTap,
      label: confirming ? 'Cancel removing cart' : 'Remove cart',
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return SizedBox(
          width: 48,
          height: 48,
          child: Center(
            child: AnimatedContainer(
              duration: Motion.of(context, Motion.fast),
              curve: Motion.standard,
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: state.hovered || confirming
                    ? scheme.accent
                    : theme.quiet,
                shape: AppTheme.squircle(
                  radius: BorderRadius.circular(999),
                  color: scheme.border,
                ),
              ),
              child: Icon(
                LucideIcons.x,
                size: 18,
                color: confirming ? scheme.foreground : scheme.mutedForeground,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The destructive confirmation that slides into the chip after the first X
/// tap. Pressing it clears the sale and hides the chip.
class _RemoveButton extends StatelessWidget {
  const _RemoveButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppPressable(
      onTap: onPressed,
      label: 'Remove cart and all items',
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        final Color fill = state.pressed
            ? Color.lerp(scheme.destructive, scheme.foreground, .14) ??
                  scheme.destructive
            : state.hovered
            ? Color.lerp(scheme.destructive, scheme.foreground, .08) ??
                  scheme.destructive
            : scheme.destructive;
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          alignment: Alignment.center,
          decoration: ShapeDecoration(
            color: fill,
            shape: AppTheme.squircle(radius: BorderRadius.circular(999)),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.center,
            child: Text(
              'Remove',
              maxLines: 1,
              softWrap: false,
              style: theme.bodyStrong.copyWith(
                color: scheme.destructiveForeground,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ),
        );
      },
    );
  }
}
