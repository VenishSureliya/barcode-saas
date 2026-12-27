import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../tenancy/tenancy_repository.dart';
import '../../theme/app_theme.dart';
import '../ui/app_back_button.dart';
import '../ui/app_dialog.dart';
import '../ui/app_field.dart';
import '../ui/app_panel.dart';
import '../ui/app_row_button.dart';
import '../ui/app_text_field.dart';
import '../ui/app_toast.dart';
import '../ui/button_label.dart';
import '../ui/choice_chips.dart';
import '../ui/leave_guard.dart';
import '../ui/loading_trace.dart';
import '../ui/page_scaffold.dart';
import 'outlet_choice.dart';
import 'stock_breakdown.dart';

/// The full page around [StockMovementForm].
class StockMovementPage extends StatefulWidget {
  const StockMovementPage({required this.product, super.key});

  final Product product;

  @override
  State<StockMovementPage> createState() => _StockMovementPageState();
}

class _StockMovementPageState extends State<StockMovementPage> {
  final GlobalKey<_StockMovementFormState> _formKey =
      GlobalKey<_StockMovementFormState>();

  late final Future<bool> Function() _leaveGuard = _confirmLeave;

  Future<bool> _confirmLeave() async {
    final _StockMovementFormState? form = _formKey.currentState;
    return form == null || await form.confirmDiscard();
  }

  @override
  void initState() {
    super.initState();
    LeaveGuard.register(_leaveGuard);
  }

  @override
  void dispose() {
    LeaveGuard.unregister(_leaveGuard);
    super.dispose();
  }

  Future<void> _back() async {
    final _StockMovementFormState? form = _formKey.currentState;
    if (form != null && !await form.confirmDiscard()) return;
    if (!mounted) return;
    goBack(context);
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      leading: _GuardedBackButton(label: 'Inventory', onPressed: _back),
      children: <Widget>[
        StockMovementForm(key: _formKey, product: widget.product),
      ],
    );
  }
}

/// The page's Back control, held to the same question as Cancel.
class _GuardedBackButton extends StatelessWidget {
  const _GuardedBackButton({required this.label, required this.onPressed});

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: ShadButton.ghost(
        height: AppTheme.controlHeight,
        crossAxisAlignment: CrossAxisAlignment.center,
        textStyle: theme.bodyStrong.copyWith(height: 1.15),
        leading: const Icon(LucideIcons.arrowLeft, size: 17),
        onPressed: onPressed,
        child: ButtonLabel(label),
      ),
    );
  }
}

/// What the person came here to do, in their words rather than the ledger's.
///
/// The database stores a movement kind and a signed quantity. Nobody standing in
/// a shop thinks in those terms: they have goods arriving, goods leaving, or
/// goods to carry to the other branch. The intent decides the sign, the reason
/// decides the kind, and the two together are the ledger row.
enum StockIntent {
  add(
    'Add stock',
    'Goods arriving: a purchase, a customer return, or a count that was too low.',
    LucideIcons.packagePlus,
  ),
  remove(
    'Remove stock',
    'Goods leaving outside a sale: damage, loss, or a count that was too high.',
    LucideIcons.packageMinus,
  ),
  transfer(
    'Transfer stock',
    'Carry stock from one shop to another. Only an owner can do this.',
    LucideIcons.arrowLeftRight,
  );

  const StockIntent(this.label, this.help, this.icon);

  final String label;
  final String help;
  final IconData icon;
}

/// Why the goods moved. The label is the shopkeeper's half of the mapping; the
/// `kind` and `sign` are the database's.
enum _Reason {
  bought('Bought', 'purchase', 1),
  returned('Customer return', 'return', 1),
  foundMore('Count was too low', 'adjustment', 1),
  damaged('Damaged or lost', 'waste', -1),
  foundLess('Count was too high', 'adjustment', -1);

  const _Reason(this.label, this.kind, this.sign);

  final String label;
  final String kind;
  final int sign;

  /// The reasons that belong to an intent. Add has three, remove has two.
  static List<_Reason> of(StockIntent intent) => switch (intent) {
    StockIntent.add => const <_Reason>[bought, returned, foundMore],
    StockIntent.remove => const <_Reason>[damaged, foundLess],
    // A transfer needs no reason: the move itself is the story.
    StockIntent.transfer => const <_Reason>[],
  };
}

/// Stock in, stock out, or stock moved - for one product, at one or two outlets.
///
/// The page answers "what can I do here?" before it asks for a number: three
/// named actions, each with the sentence that explains it, then the shop, the
/// count and the reason. The number on hand is always the sum of appended rows,
/// never an edited figure on the product.
class StockMovementForm extends ConsumerStatefulWidget {
  const StockMovementForm({required this.product, super.key});

  final Product product;

  @override
  ConsumerState<StockMovementForm> createState() => _StockMovementFormState();
}

class _StockMovementFormState extends ConsumerState<StockMovementForm> {
  final TextEditingController _qty = TextEditingController(text: '1');
  final TextEditingController _note = TextEditingController();
  StockIntent _intent = StockIntent.add;
  _Reason _reason = _Reason.bought;
  String? _outletId;
  String? _toOutletId;
  bool _busy = false;
  bool _dirty = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _qty.addListener(_markDirty);
    _note.addListener(_markDirty);
  }

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  void _markDirty() {
    if (_dirty) return;
    if (mounted) {
      setState(() => _dirty = true);
    } else {
      _dirty = true;
    }
  }

  /// True when the person may leave: either nothing was edited, or they chose
  /// to discard. A save in flight is never interrupted.
  Future<bool> confirmDiscard() async {
    if (_busy) return false;
    if (!_dirty) return true;
    return confirmDiscardChanges(
      context,
      title: 'Discard stock change?',
      message: 'The stock change you started has not been saved.',
    );
  }

  Future<void> _cancel() async {
    if (!await confirmDiscard()) return;
    if (!mounted) return;
    _dirty = false;
    context.go(AppPath.product(widget.product.id));
  }

  void _chooseIntent(StockIntent intent) {
    final List<_Reason> reasons = _Reason.of(intent);
    setState(() {
      _dirty = true;
      _intent = intent;
      // A transfer has no reason, so the last one is kept rather than cleared:
      // going back to Add should not silently pick "Damaged or lost".
      if (reasons.isNotEmpty && !reasons.contains(_reason)) {
        _reason = reasons.first;
      }
      _error = null;
      // Moving to the shop it is already in is not a move.
      if (_toOutletId == _outletId) _toOutletId = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;

    final List<Outlet> outlets = _activeOutlets(ref.read(outletsProvider));
    final String? outletId = _chosenOutlet(outlets);
    if (outletId == null) {
      setState(
        () => _error = switch (_intent) {
          StockIntent.transfer => 'Pick the shop the stock is leaving.',
          _ => 'Pick the outlet the stock is at.',
        },
      );
      return;
    }
    if (_intent == StockIntent.transfer) {
      if (_toOutletId == null) {
        setState(() => _error = 'Pick the shop it is going to.');
        return;
      }
      if (_toOutletId == outletId) {
        setState(() => _error = 'Choose two different shops.');
        return;
      }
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
    final bool leaves =
        _intent == StockIntent.remove || _intent == StockIntent.transfer;
    if (leaves && qty > onHand) {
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

    final String note = _note.text.trim();
    final String unit = widget.product.unit;
    final String name = widget.product.name;

    try {
      final TenancyRepository repo = ref.read(tenancyRepositoryProvider);
      String title;
      String description;
      if (_intent == StockIntent.transfer) {
        final String to = _outletName(outlets, _toOutletId);
        await repo.transferStock(
          productId: widget.product.id,
          fromOutlet: outletId,
          toOutlet: _toOutletId!,
          qty: qty,
          note: note.isEmpty ? null : note,
        );
        title = 'Stock transferred';
        description = '${formatQty(qty)} $unit of $name went to $to.';
      } else {
        await repo.recordStock(
          businessId: businessId,
          outletId: outletId,
          productId: widget.product.id,
          kind: _reason.kind,
          qty: qty * _reason.sign,
          note: note.isEmpty ? null : note,
        );
        title = 'Stock updated';
        description =
            '${_reason.label}: ${formatQty(qty)} $unit of $name at '
            '${_outletName(outlets, outletId)}.';
      }
      refreshBusiness(ref);
      if (!mounted) return;
      showAppToast(
        context,
        title: title,
        description: description,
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

  String _outletName(List<Outlet> outlets, String? id) {
    for (final Outlet outlet in outlets) {
      if (outlet.id == id) return outlet.name;
    }
    return 'the other shop';
  }

  double _onHandAt(List<StockLevel> levels, String outletId) {
    for (final StockLevel level in levels) {
      if (level.productId == widget.product.id && level.outletId == outletId) {
        return level.qty;
      }
    }
    return 0;
  }

  /// The action names the outcome, not the mechanism: "Add to Main Road".
  String _submitLabel(List<Outlet> outlets) {
    if (_busy) return 'Saving…';
    final String? at = _chosenOutlet(outlets);
    return switch (_intent) {
      StockIntent.add =>
        at == null ? 'Add stock' : 'Add to ${_outletName(outlets, at)}',
      StockIntent.remove =>
        at == null ? 'Remove stock' : 'Remove from ${_outletName(outlets, at)}',
      StockIntent.transfer =>
        _toOutletId == null
            ? 'Transfer stock'
            : 'Transfer to ${_outletName(outlets, _toOutletId)}',
    };
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<Outlet> outlets = _activeOutlets(ref.watch(outletsProvider));
    final List<StockLevel> levels =
        ref.watch(stockLevelsProvider).value ?? const <StockLevel>[];
    final bool owner = ref.watch(roleProvider) == BusinessRole.owner;
    final List<StockIntent> intents = <StockIntent>[
      StockIntent.add,
      StockIntent.remove,
      if (owner) StockIntent.transfer,
    ];
    final String? outletId = _chosenOutlet(outlets);
    final double onHand = outletId == null ? 0 : _onHandAt(levels, outletId);
    final String unit = widget.product.unit;
    final List<Outlet> targets = outlets
        .where((Outlet outlet) => outlet.id != outletId)
        .toList();
    final List<_Reason> reasons = _Reason.of(_intent);

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop || _busy || !_dirty || RouteLeaveGuard.isManaged(context)) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final ModalRoute<dynamic>? route = ModalRoute.of(context);
          if (route != null && !route.isCurrent) return;
          if (!await confirmDiscard()) return;
          if (!context.mounted) return;
          _dirty = false;
          final GoRouter? router = GoRouter.maybeOf(context);
          if (router != null) {
            context.go(AppPath.product(widget.product.id));
          } else {
            Navigator.of(context).pop();
          }
        });
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Stock', style: theme.eyebrow),
          const SizedBox(height: Space.xs),
          Semantics(
            header: true,
            child: Text(
              widget.product.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.pageTitle,
            ),
          ),
          const SizedBox(height: Space.xs),
          Text(
            'Stock is counted outlet by outlet. Every change is kept in the '
            'history.',
            style: theme.tiny,
          ),
          const SizedBox(height: Space.lg),
          AppPanel(
            title: 'On the shelf',
            subtitle: outlets.length == 1
                ? 'The count this product has right now.'
                : 'The count this product has right now, shop by shop.',
            child: StockBreakdown(
              product: widget.product,
              levels: levels,
              outlets: outlets,
            ),
          ),
          const SizedBox(height: Space.lg),
          AppPanel(
            title: 'Record a change',
            subtitle: 'Pick what happened, then the shop and the count.',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                // Three named errands rather than a "What happened" list: the
                // person arrives knowing they have stock to add, remove or move,
                // and each row says which one it is and what it covers.
                for (int i = 0; i < intents.length; i++) ...<Widget>[
                  if (i > 0)
                    Container(height: 1, color: theme.colorScheme.border),
                  _IntentRow(
                    key: Key('stock-intent-${intents[i].name}'),
                    intent: intents[i],
                    selected: intents[i] == _intent,
                    enabled: !_busy,
                    onTap: () => _chooseIntent(intents[i]),
                  ),
                ],
                if (!owner) ...<Widget>[
                  const SizedBox(height: Space.sm),
                  Text(
                    'Moving stock between shops is an owner’s job; adding and '
                    'removing stock is open to everyone.',
                    style: theme.tiny,
                  ),
                ],
                const SizedBox(height: Space.lg),
                Semantics(
                  container: true,
                  label: _intent == StockIntent.transfer ? 'From' : 'At',
                  explicitChildNodes: true,
                  child: OutletChoice(
                    key: Key(
                      _intent == StockIntent.transfer
                          ? 'stock-from'
                          : 'stock-at',
                    ),
                    outlets: outlets,
                    selectedId: outletId,
                    enabled: !_busy,
                    label: _intent == StockIntent.transfer ? 'From' : 'At',
                    onSelected: (String id) => setState(() {
                      _dirty = true;
                      _outletId = id;
                      if (_toOutletId == id) _toOutletId = null;
                      _error = null;
                    }),
                  ),
                ),
                if (_intent == StockIntent.transfer &&
                    outletId != null) ...<Widget>[
                  const SizedBox(height: Space.md),
                  Semantics(
                    container: true,
                    label: 'To',
                    explicitChildNodes: true,
                    child: OutletChoice(
                      key: const Key('stock-to'),
                      outlets: targets,
                      selectedId: _toOutletId,
                      enabled: !_busy && targets.isNotEmpty,
                      label: 'To',
                      hint: targets.isEmpty
                          ? 'There is no other open shop to transfer stock to.'
                          : null,
                      onSelected: (String id) => setState(() {
                        _dirty = true;
                        _toOutletId = id;
                      }),
                    ),
                  ),
                ],
                if (outletId != null) ...<Widget>[
                  const SizedBox(height: Space.sm),
                  Text(
                    '${formatQty(onHand)} $unit on hand here now',
                    style: theme.tiny,
                  ),
                ],
                if (reasons.isNotEmpty) ...<Widget>[
                  const SizedBox(height: Space.lg),
                  AppField(
                    label: 'Why',
                    child: Semantics(
                      container: true,
                      label: 'Why',
                      explicitChildNodes: true,
                      child: ChoiceChips<_Reason>(
                        values: reasons,
                        selected: _reason,
                        labelOf: (_Reason reason) => reason.label,
                        onChoose: _busy
                            ? (_Reason _) {}
                            : (_Reason reason) => setState(() {
                                _dirty = true;
                                _reason = reason;
                              }),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: Space.lg),
                _numberFields(unit),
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
                      enabled: !_busy,
                      onPressed: _busy ? null : _cancel,
                      child: const ButtonLabel('Cancel'),
                    ),
                    ShadButton(
                      key: const Key('stock-save'),
                      height: 48,
                      enabled: !_busy && outlets.isNotEmpty,
                      onPressed: _busy || outlets.isEmpty ? null : _submit,
                      child: _BusyButtonLabel(
                        busy: _busy,
                        label: _submitLabel(outlets),
                        color: theme.colorScheme.primaryForeground,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The count and the optional note, side by side on a desk and stacked on a
  /// phone, so the pair never squeezes either field under 150 px.
  Widget _numberFields(String unit) {
    final Widget qty = AppTextField(
      label: 'Quantity',
      semanticsLabel: 'Quantity in $unit',
      controller: _qty,
      placeholder: 'e.g. 1',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: <TextInputFormatter>[
        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
      ],
      enabled: !_busy,
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
    );
    final Widget note = AppTextField(
      label: 'Note (optional)',
      controller: _note,
      placeholder: 'e.g. Restocked from supplier',
      enabled: !_busy,
      onChanged: (_) {
        if (_error != null) setState(() => _error = null);
      },
    );

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool stacked =
            constraints.maxWidth < 520 ||
            MediaQuery.textScalerOf(context).scale(14) > 19;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              qty,
              const SizedBox(height: Space.md),
              note,
            ],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Expanded(child: qty),
            const SizedBox(width: Space.md),
            Expanded(flex: 2, child: note),
          ],
        );
      },
    );
  }
}

/// A button label with a quiet pulse while the stock change is being saved.
class _BusyButtonLabel extends StatelessWidget {
  const _BusyButtonLabel({
    required this.busy,
    required this.label,
    required this.color,
  });

  final bool busy;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      fit: FlexFit.loose,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (busy) ...<Widget>[
              BusyDots(size: 4, color: color),
              const SizedBox(width: Space.sm),
            ],
            Text(label, maxLines: 1, softWrap: false),
          ],
        ),
      ),
    );
  }
}

/// One of the three errands: its name, the sentence that explains it, and a
/// tick when it is the one chosen.
class _IntentRow extends StatelessWidget {
  const _IntentRow({
    required this.intent,
    required this.selected,
    required this.enabled,
    required this.onTap,
    super.key,
  });

  final StockIntent intent;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;

    return AppRowButton(
      onPressed: enabled ? onTap : null,
      selected: selected,
      label: '${intent.label}. ${intent.help}',
      excludeSemantics: true,
      padding: const EdgeInsets.symmetric(
        horizontal: Space.sm,
        vertical: Space.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              intent.icon,
              size: 18,
              color: selected ? scheme.primary : scheme.mutedForeground,
            ),
          ),
          const SizedBox(width: Space.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  intent.label,
                  style: theme.bodyStrong.copyWith(
                    color: selected ? scheme.primary : null,
                  ),
                ),
                const SizedBox(height: 2),
                Text(intent.help, style: theme.tiny),
              ],
            ),
          ),
          if (selected) ...<Widget>[
            const SizedBox(width: Space.sm),
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(LucideIcons.check, size: 16, color: scheme.primary),
            ),
          ],
        ],
      ),
    );
  }
}
