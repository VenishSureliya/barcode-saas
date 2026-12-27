import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../feedback.dart';
import '../tenancy/restock_draft.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/page_action.dart';
import '../widgets/ui/page_scaffold.dart';

/// The low-stock queue, turned into an order.
///
/// The dashboard can only say "these are low". Purchasing needs a quantity, a
/// cost and something to send. The suggestion here is the shortfall back to
/// each reorder point, and every line stays editable because a supplier sells
/// in pack sizes. Edits are remembered per business on this device, so a
/// half-finished order survives a walk to the shelf.
class RestockScreen extends ConsumerWidget {
  const RestockScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<RestockPlan> value = ref.watch(restockPlanProvider);
    final Map<String, double> draft =
        ref.watch(restockDraftProvider).value ?? const <String, double>{};
    final RestockPlan? suggestions = value.hasValue ? value.value : null;

    // One edited plan for the whole page: the totals and the rows must agree.
    final RestockPlan? resolved = suggestions == null
        ? null
        : draft.entries.fold<RestockPlan>(
            suggestions,
            (RestockPlan plan, MapEntry<String, double> edit) =>
                plan.withOrder(edit.key, edit.value),
          );

    return PageScaffold(
      leading: const AppBackButton(label: 'Dashboard'),
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(restockPlanProvider.future),
      ]),
      actions: <Widget>[
        if (draft.isNotEmpty)
          PageAction(
            label: 'Use suggestions',
            icon: LucideIcons.rotateCcw,
            onPressed: () => ref.read(restockDraftProvider.notifier).clear(),
          ),
        PageAction(
          label: 'Copy list',
          icon: LucideIcons.clipboardCopy,
          primary: true,
          enabled: resolved != null && resolved.items != 0,
          onPressed: resolved == null || resolved.items == 0
              ? null
              : () => _copy(context, resolved),
        ),
      ],
      children: <Widget>[
        AsyncContent<RestockPlan>(
          value: value,
          height: 460,
          loading: 'Building the purchase list',
          onRetry: () => ref.invalidate(restockPlanProvider),
          builder: (RestockPlan plan) {
            final RestockPlan order = draft.entries.fold(
              plan,
              (RestockPlan current, MapEntry<String, double> edit) =>
                  current.withOrder(edit.key, edit.value),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppPanel(
                  title: 'The order',
                  subtitle: 'At cost, before tax and delivery.',
                  child: MetricLedger(
                    entries: <LedgerEntry>[
                      LedgerEntry(
                        label: 'Items',
                        value: '${order.items}',
                        memo: order.items == 1
                            ? 'product to buy'
                            : 'products to buy',
                      ),
                      LedgerEntry(
                        label: 'Units',
                        value: formatQty(order.units),
                        memo: 'across every outlet',
                      ),
                      LedgerEntry(
                        label: 'At cost',
                        value: formatPaise(order.costPaise),
                        memo: 'what the order adds up to',
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.lg),
                AppPanel(
                  title: 'Purchase list',
                  subtitle:
                      'Worst first. Edit any quantity; the order follows.',
                  child: order.lines.isEmpty
                      ? const EmptyState(
                          title: 'Nothing needs ordering',
                          body:
                              'Every product is above its reorder point. When '
                              'one falls to its line it will appear here.',
                          icon: LucideIcons.packageCheck,
                        )
                      : Column(
                          children: <Widget>[
                            for (
                              int i = 0;
                              i < order.lines.length;
                              i++
                            ) ...<Widget>[
                              if (i > 0)
                                Container(
                                  height: 1,
                                  color: ShadTheme.of(context)
                                      .colorScheme
                                      .border,
                                ),
                              _RestockRow(
                                line: order.lines[i],
                                onChanged: (double qty) => ref
                                    .read(restockDraftProvider.notifier)
                                    .setQty(order.lines[i].product.id, qty),
                              ),
                            ],
                          ],
                        ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Future<void> _copy(BuildContext context, RestockPlan order) async {
    try {
      await Clipboard.setData(ClipboardData(text: order.asText()));
      if (!context.mounted) return;
      showAppToast(
        context,
        title: 'Copied the list',
        description: 'Paste it into a message to your supplier.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      if (!context.mounted) return;
      showAppToast(
        context,
        title: 'The list was not copied',
        description: failureMessage(error),
        tone: AppToastTone.error,
      );
    }
  }
}

class _RestockRow extends StatelessWidget {
  const _RestockRow({required this.line, required this.onChanged});

  final RestockLine line;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Product product = line.product;
    final String cover = line.onHand <= 0
        ? 'Out of stock'
        : '${formatQty(line.onHand)} on hand';

    final Widget details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          product.name,
          style: theme.bodyStrong,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Text(
          '$cover · reorder at ${formatQty(product.reorderPoint)} · '
          '${formatPaise(product.costPaise)} per ${product.unit}',
          style: theme.tiny,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
      ],
    );

    final Widget controls = Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: <Widget>[
        _QtyField(
          value: line.orderQty,
          unit: product.unit,
          productName: product.name,
          label: 'Order quantity for ${product.name}',
          onChanged: onChanged,
        ),
        const SizedBox(height: 2),
        Text(formatPaise(line.costPaise), style: theme.tiny),
      ],
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          if (constraints.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                details,
                const SizedBox(height: Space.md),
                Align(alignment: Alignment.centerRight, child: controls),
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(child: details),
              const SizedBox(width: Space.lg),
              controls,
            ],
          );
        },
      ),
    );
  }
}

/// A quantity with a minus, a field and a plus.
///
/// The field is the source of truth while it has focus; the buttons write
/// through it, so typing 17 and pressing "plus" gives 18 rather than the
/// suggestion plus one.
class _QtyField extends StatefulWidget {
  const _QtyField({
    required this.value,
    required this.unit,
    required this.productName,
    required this.label,
    required this.onChanged,
  });

  final double value;
  final String unit;
  final String productName;
  final String label;
  final ValueChanged<double> onChanged;

  @override
  State<_QtyField> createState() => _QtyFieldState();
}

class _QtyFieldState extends State<_QtyField> {
  late final TextEditingController _text = TextEditingController(
    text: formatQty(widget.value),
  );
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(_QtyField old) {
    super.didUpdateWidget(old);
    if (!_focus.hasFocus && widget.value != _parsed) {
      _text.text = formatQty(widget.value);
    }
  }

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  void _onFocus() {
    if (!_focus.hasFocus) _commit();
  }

  double get _parsed {
    final double? parsed = double.tryParse(_text.text.trim());
    return parsed == null || parsed < 0 ? 0 : parsed;
  }

  void _commit() {
    final double qty = _parsed;
    _text.text = formatQty(qty);
    if (qty != widget.value) widget.onChanged(qty);
  }

  void _step(double by) {
    final double next = _parsed + by;
    _text.text = formatQty(next < 0 ? 0 : next);
    widget.onChanged(next < 0 ? 0 : next);
  }

  Widget _stepButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
  }) {
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: ShadButton.outline(
        height: 48,
        width: 48,
        padding: EdgeInsets.zero,
        onPressed: onPressed,
        child: Icon(icon, size: 15),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        _stepButton(
          icon: LucideIcons.minus,
          label: 'Decrease order quantity for ${widget.productName}',
          onPressed: () => _step(-1),
        ),
        const SizedBox(width: Space.sm),
        SizedBox(
          width: 76,
          child: Semantics(
            label: widget.label,
            textField: true,
            child: ShadInput(
              controller: _text,
              focusNode: _focus,
              textAlign: TextAlign.center,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onSubmitted: (String _) => _commit(),
            ),
          ),
        ),
        const SizedBox(width: Space.sm),
        _stepButton(
          icon: LucideIcons.plus,
          label: 'Increase order quantity for ${widget.productName}',
          onPressed: () => _step(1),
        ),
        const SizedBox(width: Space.sm),
        Text(widget.unit, style: ShadTheme.of(context).tiny),
      ],
    );
  }
}
