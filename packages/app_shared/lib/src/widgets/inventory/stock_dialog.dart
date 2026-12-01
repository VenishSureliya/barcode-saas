import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../tenancy/tenancy_providers.dart';
import '../../tenancy/tenancy_repository.dart';
import '../../theme/app_theme.dart';
import '../ui/button_label.dart';
import '../ui/dialog_close_button.dart';
import '../ui/field_semantics.dart';

/// Opening stock, deliveries, returns and breakage for one product.
///
/// Stock is counted per outlet, so the dialog starts by asking where the goods
/// are. It then adds a signed ledger row through `record_stock`; the number on
/// hand is always the sum of those rows, never an edited figure on the product.
class StockDialog extends ConsumerStatefulWidget {
  const StockDialog({required this.product, super.key});

  final Product product;

  @override
  ConsumerState<StockDialog> createState() => _StockDialogState();
}

/// What happened to the goods. The database stores a movement kind and a signed
/// quantity; this is the shopkeeper's half of that mapping.
enum _Movement {
  received('Received', 'purchase', 1),
  returned('Returned', 'return', 1),
  damaged('Damaged or lost', 'waste', -1);

  const _Movement(this.label, this.kind, this.sign);

  final String label;
  final String kind;
  final int sign;
}

class _StockDialogState extends ConsumerState<StockDialog> {
  final TextEditingController _qty = TextEditingController(text: '1');
  final TextEditingController _note = TextEditingController();
  _Movement _movement = _Movement.received;
  String? _outletId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;

    final List<Outlet> outlets = _activeOutlets(ref.read(outletsProvider));
    final String? outletId = _chosenOutlet(outlets);
    if (outletId == null) {
      setState(() => _error = 'Pick the outlet the stock is at.');
      return;
    }

    final double? qty = double.tryParse(_qty.text.trim());
    if (qty == null || qty <= 0) {
      setState(() => _error = 'Enter a quantity above zero.');
      return;
    }

    final double onHand = _onHandAt(
      ref.read(stockLevelsProvider).value ?? const <StockLevel>[],
      outletId,
    );
    if (_movement.sign < 0 && qty > onHand) {
      setState(
        () => _error =
            'There ${onHand == 1 ? 'is' : 'are'} only '
            '${formatQty(onHand)} here, so that much cannot leave.',
      );
      return;
    }

    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref
          .read(tenancyRepositoryProvider)
          .recordStock(
            businessId: businessId,
            outletId: outletId,
            productId: widget.product.id,
            kind: _movement.kind,
            qty: qty * _movement.sign,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      refreshBusiness(ref);
      if (mounted) Navigator.of(context).pop();
    } on TenancyFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// One outlet is chosen for you; several need a tap.
  String? _chosenOutlet(List<Outlet> outlets) {
    if (_outletId != null) return _outletId;
    return outlets.length == 1 ? outlets.first.id : null;
  }

  List<Outlet> _activeOutlets(AsyncValue<List<Outlet>> value) =>
      (value.value ?? const <Outlet>[])
          .where((Outlet outlet) => outlet.active)
          .toList();

  double _onHandAt(List<StockLevel> levels, String outletId) {
    for (final StockLevel level in levels) {
      if (level.productId == widget.product.id && level.outletId == outletId) {
        return level.qty;
      }
    }
    return 0;
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<Outlet> outlets = _activeOutlets(ref.watch(outletsProvider));
    final String? outletId = _chosenOutlet(outlets);
    final double onHand = outletId == null
        ? 0
        : _onHandAt(
            ref.watch(stockLevelsProvider).value ?? const <StockLevel>[],
            outletId,
          );
    final String unit = widget.product.unit;

    return ShadDialog(
      title: Semantics(
        header: true,
        child: Text('Stock for ${widget.product.name}'),
      ),
      description: const Text(
        'Stock is counted outlet by outlet. Every change is kept in the history.',
      ),
      constraints: const BoxConstraints(maxWidth: 480),
      closeIcon: const DialogCloseButton(),
      closeIconPosition: ShadPosition.directional(
        top: 8,
        end: 8,
        textDirection: Directionality.of(context),
      ),
      scrollable: true,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
        ShadButton(
          height: 48,
          onPressed: _busy || outlets.isEmpty ? null : _submit,
          child: ButtonLabel(_busy ? 'Saving…' : 'Save'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('At', style: theme.eyebrow),
          const SizedBox(height: Space.sm),
          if (outlets.isEmpty)
            Text(
              'Open an outlet before recording stock: stock belongs to a shop.',
              style: theme.muted,
            )
          else
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: <Widget>[
                for (final Outlet outlet in outlets)
                  outlet.id == outletId
                      ? ShadButton.secondary(
                          height: 48,
                          onPressed: () {},
                          child: ButtonLabel(outlet.name),
                        )
                      : ShadButton.outline(
                          height: 48,
                          onPressed: _busy
                              ? null
                              : () => setState(() => _outletId = outlet.id),
                          child: ButtonLabel(outlet.name),
                        ),
              ],
            ),
          if (outletId != null) ...<Widget>[
            const SizedBox(height: Space.sm),
            Text(
              '${formatQty(onHand)} $unit on hand here now',
              style: theme.tiny,
            ),
          ],
          const SizedBox(height: Space.md),
          Text('What happened', style: theme.eyebrow),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: <Widget>[
              for (final _Movement movement in _Movement.values)
                movement == _movement
                    ? ShadButton.secondary(
                        height: 48,
                        onPressed: () {},
                        child: ButtonLabel(movement.label),
                      )
                    : ShadButton.outline(
                        height: 48,
                        onPressed: _busy
                            ? null
                            : () => setState(() => _movement = movement),
                        child: ButtonLabel(movement.label),
                      ),
            ],
          ),
          const SizedBox(height: Space.md),
          Row(
            children: <Widget>[
              Expanded(
                child: FieldSemantics(
                  label: 'Quantity in ${widget.product.unit}',
                  child: ShadInput(
                    controller: _qty,
                    placeholder: Text('Quantity ($unit)'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    enabled: !_busy,
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                flex: 2,
                child: FieldSemantics(
                  label: 'Note',
                  child: ShadInput(
                    controller: _note,
                    placeholder: const Text('Note (optional)'),
                    enabled: !_busy,
                  ),
                ),
              ),
            ],
          ),
          if (_error != null) ...<Widget>[
            const SizedBox(height: Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
