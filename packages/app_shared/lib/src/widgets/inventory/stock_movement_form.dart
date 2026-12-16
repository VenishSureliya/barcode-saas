import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../theme/app_theme.dart';
import '../ui/app_back_button.dart';
import '../ui/app_surface.dart';
import '../ui/app_toast.dart';
import '../ui/button_label.dart';
import '../ui/field_semantics.dart';
import '../ui/page_scaffold.dart';
import 'outlet_choice.dart';

/// The full page around [StockMovementForm].
class StockMovementPage extends StatelessWidget {
  const StockMovementPage({required this.product, super.key});

  final Product product;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      leading: const AppBackButton(),
      children: <Widget>[StockMovementForm(product: product)],
    );
  }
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

/// Opening stock, deliveries, returns and breakage for one product.
///
/// The form starts by asking where the goods are, then appends a signed ledger
/// row through `record_stock`. The number on hand is always the sum of those
/// rows, never an edited figure on the product.
class StockMovementForm extends ConsumerStatefulWidget {
  const StockMovementForm({required this.product, super.key});

  final Product product;

  @override
  ConsumerState<StockMovementForm> createState() => _StockMovementFormState();
}

class _StockMovementFormState extends ConsumerState<StockMovementForm> {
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
      if (!mounted) return;
      showAppToast(
        context,
        title: 'Stock updated',
        description:
            '${_movement.label} ${formatQty(qty)} ${widget.product.unit} of '
            '${widget.product.name}.',
        tone: AppToastTone.success,
      );
      context.go(AppPath.product(widget.product.id));
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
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

    return AppSurface(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            widget.product.name,
            style: theme.cardTitle.copyWith(fontSize: 18),
          ),
          Text(
            'Stock is counted outlet by outlet. Every change is kept in the '
            'history.',
            style: theme.tiny,
          ),
          const SizedBox(height: Space.lg),
          OutletChoice(
            outlets: outlets,
            selectedId: outletId,
            enabled: !_busy,
            onSelected: (String id) => setState(() => _outletId = id),
          ),
          if (outletId != null) ...<Widget>[
            const SizedBox(height: Space.sm),
            Text(
              '${formatQty(onHand)} $unit on hand here now',
              style: theme.tiny,
            ),
          ],
          const SizedBox(height: Space.lg),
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
                        onPressed: _busy ? null : () {},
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
                  label: 'Quantity in $unit',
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
            const SizedBox(height: Space.md),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
          const SizedBox(height: Space.lg),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            alignment: WrapAlignment.end,
            children: <Widget>[
              ShadButton.outline(
                height: 48,
                onPressed: _busy
                    ? null
                    : () => context.go(AppPath.product(widget.product.id)),
                child: const ButtonLabel('Cancel'),
              ),
              ShadButton(
                height: 48,
                onPressed: _busy || outlets.isEmpty ? null : _submit,
                child: ButtonLabel(_busy ? 'Saving…' : 'Save'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
