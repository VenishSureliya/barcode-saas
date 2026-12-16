import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../theme/app_theme.dart';
import '../ui/app_field.dart';
import '../ui/qty_stepper.dart';

/// Opening stock, one line per shop.
///
/// A product can reach the front shop and the back room on the same afternoon,
/// so the form asks the count beside each outlet's name instead of asking for a
/// place and a number and then, for the second shop, a trip to another page. The
/// rows start at zero; only the counts above zero become movements.
class StockByOutlet extends StatelessWidget {
  const StockByOutlet({
    required this.outlets,
    required this.controllerFor,
    this.enabled = true,
    this.hint =
        'How many are on the shelf right now, shop by shop. '
        'Leave a shop at 0 if it has none.',
    super.key,
  });

  final List<Outlet> outlets;

  /// One controller per outlet id. The form owns them, so a rebuild keeps a
  /// half-typed number.
  final TextEditingController Function(String outletId) controllerFor;

  final bool enabled;
  final String? hint;

  /// The row for one outlet, so a test or a keyboard user can name the shop
  /// whose count they mean.
  static Key rowKey(String outletId) => Key('opening-stock-$outletId');

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppField(
      label: 'Opening stock',
      hint: hint,
      child: outlets.isEmpty
          ? Text(
              'Open an outlet before recording stock: stock belongs to a shop.',
              style: theme.muted,
            )
          : LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool narrow = constraints.maxWidth < 600;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    for (int i = 0; i < outlets.length; i++) ...<Widget>[
                      if (i > 0) const SizedBox(height: Space.sm),
                      _Row(
                        key: rowKey(outlets[i].id),
                        name: outlets[i].name,
                        narrow: narrow,
                        controls: StepperControls(
                          controller: controllerFor(outlets[i].id),
                          label: 'Opening stock at ${outlets[i].name}',
                          enabled: enabled,
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.name,
    required this.controls,
    required this.narrow,
    super.key,
  });

  final String name;
  final Widget controls;
  final bool narrow;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Widget label = Padding(
      // The name lines up with the first line of the buttons beside it, so the
      // row reads as "this shop, this count" rather than as two fields.
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Text(
        name,
        style: theme.bodyStrong,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );

    if (narrow) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[label, controls],
      );
    }

    return Row(
      children: <Widget>[
        // A fixed column, so the steppers line up under one another however
        // long the shop's name is, and the width matches the reorder point's
        // stepper below.
        SizedBox(width: 220, child: label),
        const SizedBox(width: Space.lg),
        SizedBox(width: 340, child: controls),
      ],
    );
  }
}
