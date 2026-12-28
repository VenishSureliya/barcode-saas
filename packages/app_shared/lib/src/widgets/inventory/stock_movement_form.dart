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
import '../ui/app_surface.dart';
import '../ui/app_text_field.dart';
import '../ui/app_toast.dart';
import '../ui/button_label.dart';
import '../ui/choice_chips.dart';
import '../ui/initials_avatar.dart';
import '../ui/leave_guard.dart';
import '../ui/loading_trace.dart';
import '../ui/page_scaffold.dart';
import 'outlet_choice.dart';
import 'stock_breakdown.dart';
import 'supplier_picker.dart';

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

/// How much of a supplier bill is being settled at the moment it is recorded.
enum _BillPayment {
  paidNow('Paid now'),
  partlyPaid('Partly paid'),
  onCredit('On credit');

  const _BillPayment(this.label);

  final String label;
}

/// The way money left the shop for a supplier bill.
enum _PaymentMethod {
  cash('Cash', 'cash'),
  upi('UPI', 'upi'),
  card('Card', 'card'),
  bank('Bank', 'bank'),
  other('Other', 'other');

  const _PaymentMethod(this.label, this.value);

  final String label;

  /// The value written to `record_purchase`.
  final String value;
}

/// The supplier-bill inputs that can reject a value before a write is tried.
enum _BillField { unitCost, paidNow, dueDate }

/// Stock in, stock out, or stock moved - for one product, at one or two outlets.
///
/// The page answers "what can I do here?" before it asks for a number: three
/// named actions, each with the sentence that explains it, then the shop, the
/// count and the reason. The number on hand is always the sum of appended rows,
/// never an edited figure on the product.
///
/// Adding bought stock can also name the supplier and record the bill against
/// them, including what was paid now and what stays on credit. Without a
/// supplier it stays the plain stock movement it always was.
class StockMovementForm extends ConsumerStatefulWidget {
  const StockMovementForm({required this.product, super.key});

  final Product product;

  @override
  ConsumerState<StockMovementForm> createState() => _StockMovementFormState();
}

class _StockMovementFormState extends ConsumerState<StockMovementForm> {
  final TextEditingController _qty = TextEditingController(text: '1');
  final TextEditingController _note = TextEditingController();
  final TextEditingController _billNumber = TextEditingController();
  late final TextEditingController _unitCost = TextEditingController(
    text: _rupees(widget.product.costPaise),
  );
  final TextEditingController _paidNow = TextEditingController();
  final TextEditingController _dueDate = TextEditingController();
  final FocusNode _qtyFocus = FocusNode();
  final FocusNode _unitCostFocus = FocusNode();
  final FocusNode _paidNowFocus = FocusNode();
  final FocusNode _dueDateFocus = FocusNode();
  StockIntent _intent = StockIntent.add;
  _Reason _reason = _Reason.bought;
  String? _outletId;
  String? _toOutletId;
  Supplier? _supplier;
  _BillPayment _payment = _BillPayment.paidNow;
  _PaymentMethod _method = _PaymentMethod.cash;
  String? _unitCostError;
  String? _paidNowError;
  String? _dueDateError;
  bool _busy = false;
  bool _dirty = false;
  String? _error;
  String? _clientRequestId;

  /// Bought stock is the one movement that can carry a supplier bill.
  bool get _isPurchase =>
      _intent == StockIntent.add && _reason == _Reason.bought;

  static String _rupees(int paise) =>
      paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

  @override
  void initState() {
    super.initState();
    _qty.addListener(_markDirty);
    _note.addListener(_markDirty);
    _billNumber.addListener(_markDirty);
    _unitCost.addListener(_markDirty);
    _paidNow.addListener(_markDirty);
    _dueDate.addListener(_markDirty);
  }

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    _billNumber.dispose();
    _unitCost.dispose();
    _paidNow.dispose();
    _dueDate.dispose();
    _qtyFocus.dispose();
    _unitCostFocus.dispose();
    _paidNowFocus.dispose();
    _dueDateFocus.dispose();
    super.dispose();
  }

  void _markDirty() {
    _clientRequestId = null;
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
      _clientRequestId = null;
      _intent = intent;
      // A transfer has no reason, so the last one is kept rather than cleared:
      // going back to Add should not silently pick "Damaged or lost".
      if (reasons.isNotEmpty && !reasons.contains(_reason)) {
        _reason = reasons.first;
      }
      _error = null;
      _unitCostError = null;
      _paidNowError = null;
      _dueDateError = null;
      // Moving to the shop it is already in is not a move.
      if (_toOutletId == _outletId) _toOutletId = null;
    });
  }

  Future<void> _pickSupplier() async {
    if (_busy) return;
    final Supplier? picked = await showSupplierPicker(
      context,
      selected: _supplier,
    );
    if (picked == null || !mounted) return;
    setState(() {
      _dirty = true;
      _clientRequestId = null;
      _supplier = picked;
      _error = null;
      _unitCostError = null;
      _paidNowError = null;
      _dueDateError = null;
    });
  }

  void _removeSupplier() {
    if (_busy) return;
    setState(() {
      _dirty = true;
      _clientRequestId = null;
      _supplier = null;
      _error = null;
      _unitCostError = null;
      _paidNowError = null;
      _dueDateError = null;
    });
  }

  void _reject(String message, {FocusNode? focus}) {
    setState(() {
      _error = message;
      _unitCostError = null;
      _paidNowError = null;
      _dueDateError = null;
    });
    focus?.requestFocus();
  }

  void _rejectBillField(_BillField field, String message) {
    setState(() {
      _error = null;
      _unitCostError = field == _BillField.unitCost ? message : null;
      _paidNowError = field == _BillField.paidNow ? message : null;
      _dueDateError = field == _BillField.dueDate ? message : null;
    });
    switch (field) {
      case _BillField.unitCost:
        _unitCostFocus.requestFocus();
      case _BillField.paidNow:
        _paidNowFocus.requestFocus();
      case _BillField.dueDate:
        _dueDateFocus.requestFocus();
    }
  }

  static int? _parsePaise(String raw) {
    final String text = raw.trim();
    if (text.isEmpty) return null;
    final double? rupees = double.tryParse(text);
    if (rupees == null || !rupees.isFinite) return null;
    return (rupees * 100).round();
  }

  static DateTime? _parseDate(String raw) {
    final String text = raw.trim();
    int? day;
    int? month;
    int? year;
    final RegExpMatch? indian = RegExp(r'^(\d{1,2})/(\d{1,2})/(\d{4})$')
        .firstMatch(text);
    if (indian != null) {
      day = int.parse(indian.group(1)!);
      month = int.parse(indian.group(2)!);
      year = int.parse(indian.group(3)!);
    } else {
      final RegExpMatch? iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})$')
          .firstMatch(text);
      if (iso == null) return null;
      year = int.parse(iso.group(1)!);
      month = int.parse(iso.group(2)!);
      day = int.parse(iso.group(3)!);
    }
    final DateTime parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  Future<void> _submit() async {
    if (_busy) return;

    final List<Outlet> outlets = _activeOutlets(ref.read(outletsProvider));
    final String? outletId = _chosenOutlet(outlets);
    if (outletId == null) {
      _reject(switch (_intent) {
        StockIntent.transfer => 'Pick the shop the stock is leaving.',
        _ => 'Pick the outlet the stock is at.',
      });
      return;
    }
    if (_intent == StockIntent.transfer) {
      if (_toOutletId == null) {
        _reject('Pick the shop it is going to.');
        return;
      }
      if (_toOutletId == outletId) {
        _reject('Choose two different shops.');
        return;
      }
    }

    final double? qty = double.tryParse(_qty.text.trim());
    if (qty == null || qty <= 0) {
      _reject('Enter a quantity above zero.', focus: _qtyFocus);
      return;
    }

    final double onHand = _onHandAt(
      ref.read(stockLevelsProvider).value ?? const <StockLevel>[],
      outletId,
    );
    final bool leaves =
        _intent == StockIntent.remove || _intent == StockIntent.transfer;
    if (leaves && qty > onHand) {
      _reject(
        'There ${onHand == 1 ? 'is' : 'are'} only '
        '${formatQty(onHand)} here, so that much cannot leave.',
      );
      return;
    }

    final bool withSupplier = _isPurchase && _supplier != null;
    int unitCostPaise = 0;
    int paidNowPaise = 0;
    String paymentMethod = _PaymentMethod.cash.value;
    DateTime? dueDate;
    String? invoiceNo;

    if (withSupplier) {
      final int? cost = _parsePaise(_unitCost.text);
      if (cost == null) {
        _rejectBillField(_BillField.unitCost, 'Enter the unit cost.');
        return;
      }
      if (cost < 0) {
        _rejectBillField(_BillField.unitCost, 'Unit cost cannot be negative.');
        return;
      }
      unitCostPaise = cost;
      final int total = (qty * unitCostPaise).round();

      switch (_payment) {
        case _BillPayment.paidNow:
          paidNowPaise = total;
        case _BillPayment.onCredit:
          paidNowPaise = 0;
        case _BillPayment.partlyPaid:
          final int? paid = _parsePaise(_paidNow.text);
          if (paid == null) {
            _rejectBillField(
              _BillField.paidNow,
              'Enter how much you paid now.',
            );
            return;
          }
          if (paid <= 0) {
            _rejectBillField(
              _BillField.paidNow,
              'Paid now must be above zero.',
            );
            return;
          }
          if (paid > total) {
            _rejectBillField(
              _BillField.paidNow,
              'Paid now cannot be more than the bill total.',
            );
            return;
          }
          paidNowPaise = paid;
      }

      if (_payment != _BillPayment.onCredit) {
        paymentMethod = _method.value;
        if (paymentMethod.isEmpty) {
          _reject('Pick a payment method.');
          return;
        }
      }

      final String rawDue = _dueDate.text.trim();
      if (rawDue.isNotEmpty) {
        final DateTime? parsed = _parseDate(rawDue);
        if (parsed == null) {
          _rejectBillField(
            _BillField.dueDate,
            'Enter the due date as DD/MM/YYYY.',
          );
          return;
        }
        dueDate = parsed;
      }

      final String bill = _billNumber.text.trim();
      invoiceNo = bill.isEmpty ? null : bill;
    }

    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) return;
    final String? requestId = withSupplier
        ? (_clientRequestId ??= newClientRequestId())
        : null;

    setState(() {
      _busy = true;
      _error = null;
      _unitCostError = null;
      _paidNowError = null;
      _dueDateError = null;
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
      } else if (withSupplier) {
        final Supplier supplier = _supplier!;
        await repo.recordPurchase(
          businessId: businessId,
          supplierId: supplier.id,
          lines: <PurchaseLineDraft>[
            PurchaseLineDraft(
              productId: widget.product.id,
              outletId: outletId,
              qty: qty,
              unitCostPaise: unitCostPaise,
            ),
          ],
          invoiceNo: invoiceNo,
          dueDate: dueDate,
          adjustmentPaise: 0,
          paidNowPaise: paidNowPaise,
          paymentMethod: paymentMethod,
          note: note.isEmpty ? null : note,
          clientRequestId: requestId,
        );
        final int total = (qty * unitCostPaise).round();
        final int credit = total - paidNowPaise;
        title = 'Purchase recorded';
        description = credit > 0
            ? '${formatPaise(credit)} on credit to ${supplier.name}'
            : 'Paid ${formatPaise(paidNowPaise)} to ${supplier.name}';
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
      _dirty = false;
      _clientRequestId = null;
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
                      _clientRequestId = null;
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
                        _clientRequestId = null;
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
                                _clientRequestId = null;
                                _reason = reason;
                                _error = null;
                                _unitCostError = null;
                                _paidNowError = null;
                                _dueDateError = null;
                              }),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: Space.lg),
                if (_isPurchase) ...<Widget>[
                  _supplierField(theme),
                  const SizedBox(height: Space.lg),
                ],
                _numberFields(
                  unit,
                  includeNote: !(_isPurchase && _supplier != null),
                ),
                if (_isPurchase && _supplier != null) ...<Widget>[
                  const SizedBox(height: Space.lg),
                  _supplierBill(theme, unit),
                ],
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
                    ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: ShadButton(
                        key: const Key('stock-save'),
                        height: 0,
                        enabled: !_busy && outlets.isNotEmpty,
                        onPressed: _busy || outlets.isEmpty ? null : _submit,
                        child: _BusyButtonLabel(
                          busy: _busy,
                          label: _submitLabel(outlets),
                          color: theme.colorScheme.primaryForeground,
                        ),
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

  Widget _supplierField(ShadThemeData theme) {
    final Supplier? supplier = _supplier;

    return AppField(
      label: 'Supplier',
      hint: supplier == null
          ? 'Optional. Pick one to record this bill and any credit.'
          : null,
      child: Semantics(
        container: true,
        label: 'Supplier',
        explicitChildNodes: true,
        child: supplier == null
            ? AppRowButton(
                key: const Key('supplier-choose'),
                onPressed: _busy ? null : _pickSupplier,
                label: 'Choose supplier',
                excludeSemantics: true,
                minHeight: 48,
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.sm,
                  vertical: Space.sm,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      LucideIcons.store,
                      size: 18,
                      color: theme.colorScheme.mutedForeground,
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(child: Text('Choose supplier', style: theme.body)),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 16,
                      color: theme.colorScheme.mutedForeground,
                    ),
                  ],
                ),
              )
            : LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) {
                  final bool stacked =
                      constraints.maxWidth < 420 ||
                      MediaQuery.textScalerOf(context).scale(14) > 19;
                  final String? phone = supplier.phone?.trim();
                  final String phoneText = phone == null || phone.isEmpty
                      ? ''
                      : phone;
                  final String semantics =
                      '${supplier.name}'
                      '${phoneText.isEmpty ? '' : ', $phoneText'}. '
                      'Change supplier';
                  final Widget chosen = AppRowButton(
                    key: const Key('supplier-choose'),
                    onPressed: _busy ? null : _pickSupplier,
                    label: semantics,
                    excludeSemantics: true,
                    selected: true,
                    minHeight: 48,
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.sm,
                      vertical: Space.sm,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Padding(
                          padding: const EdgeInsets.only(top: Space.xxs),
                          child: InitialsAvatar(initials: supplier.initials),
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text(supplier.name, style: theme.bodyStrong),
                              if (phoneText.isNotEmpty) ...<Widget>[
                                const SizedBox(height: Space.xxs),
                                Text(phoneText, style: theme.tiny),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Padding(
                          padding: const EdgeInsets.only(top: Space.xxs),
                          child: Icon(
                            LucideIcons.chevronRight,
                            size: 16,
                            color: theme.colorScheme.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  );
                  final Widget remove = ShadButton.outline(
                    key: const Key('supplier-remove'),
                    height: 48,
                    enabled: !_busy,
                    onPressed: _busy ? null : _removeSupplier,
                    child: const ButtonLabel('Remove supplier'),
                  );

                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        chosen,
                        const SizedBox(height: Space.xs),
                        Align(alignment: Alignment.centerLeft, child: remove),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Expanded(child: chosen),
                      const SizedBox(width: Space.sm),
                      remove,
                    ],
                  );
                },
              ),
      ),
    );
  }

  Widget _supplierBill(ShadThemeData theme, String unit) {
    final Supplier supplier = _supplier!;
    final Widget paymentChoice = AppField(
      label: 'Payment',
      child: Semantics(
        container: true,
        label: 'Payment',
        explicitChildNodes: true,
        child: ChoiceChips<_BillPayment>(
          values: _BillPayment.values,
          selected: _payment,
          labelOf: (_BillPayment value) => value.label,
          enabled: !_busy,
          onChoose: _busy
              ? (_BillPayment _) {}
              : (_BillPayment value) => setState(() {
                  _dirty = true;
                  _clientRequestId = null;
                  _payment = value;
                  _paidNowError = null;
                  _error = null;
                }),
        ),
      ),
    );
    final Widget methodChoice = AppField(
      label: 'Method',
      child: Semantics(
        container: true,
        label: 'Method',
        explicitChildNodes: true,
        child: ChoiceChips<_PaymentMethod>(
          values: _PaymentMethod.values,
          selected: _method,
          labelOf: (_PaymentMethod value) => value.label,
          enabled: !_busy,
          onChoose: _busy
              ? (_PaymentMethod _) {}
              : (_PaymentMethod value) => setState(() {
                  _dirty = true;
                  _clientRequestId = null;
                  _method = value;
                  _error = null;
                }),
        ),
      ),
    );

    return AppSurface(
      key: const Key('supplier-bill'),
      color: theme.quiet,
      borderColor: theme.colorScheme.border,
      radius: AppTheme.radius,
      padding: const EdgeInsets.all(Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Semantics(
            header: true,
            child: Text('Supplier bill', style: theme.cardTitle),
          ),
          const SizedBox(height: Space.xs),
          Text(
            'What this supplier charged and how you settled it.',
            style: theme.tiny,
          ),
          const SizedBox(height: Space.md),
          _billSummary(theme, supplier, unit),
          const SizedBox(height: Space.md),
          AppTextField(
            key: const Key('purchase-bill-number'),
            label: 'Bill number (optional)',
            controller: _billNumber,
            placeholder: 'e.g. MW-2041',
            enabled: !_busy,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            key: const Key('purchase-unit-cost'),
            label: 'Unit cost',
            controller: _unitCost,
            focusNode: _unitCostFocus,
            error: _unitCostError,
            prefix: '₹',
            placeholder: '0.00',
            hint: 'What this supplier charged per $unit',
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            enabled: !_busy,
            onChanged: (_) {
              if (_unitCostError != null || _error != null) {
                setState(() {
                  _unitCostError = null;
                  _error = null;
                });
              }
            },
          ),
          const SizedBox(height: Space.md),
          paymentChoice,
          if (_payment != _BillPayment.onCredit) ...<Widget>[
            const SizedBox(height: Space.md),
            methodChoice,
          ],
          if (_payment == _BillPayment.partlyPaid) ...<Widget>[
            const SizedBox(height: Space.md),
            AppTextField(
              key: const Key('purchase-paid-now'),
              label: 'Paid now',
              controller: _paidNow,
              focusNode: _paidNowFocus,
              error: _paidNowError,
              prefix: '₹',
              placeholder: '0.00',
              hint: 'The rest stays on credit.',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              enabled: !_busy,
              onChanged: (_) {
                if (_paidNowError != null || _error != null) {
                  setState(() {
                    _paidNowError = null;
                    _error = null;
                  });
                }
              },
            ),
          ],
          const SizedBox(height: Space.md),
          AppTextField(
            key: const Key('purchase-due-date'),
            label: 'Due date (optional)',
            controller: _dueDate,
            focusNode: _dueDateFocus,
            error: _dueDateError,
            placeholder: 'DD/MM/YYYY',
            hint: 'When the balance should be paid.',
            keyboardType: TextInputType.datetime,
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9/-]')),
            ],
            enabled: !_busy,
            onChanged: (_) {
              if (_dueDateError != null || _error != null) {
                setState(() {
                  _dueDateError = null;
                  _error = null;
                });
              }
            },
          ),
          const SizedBox(height: Space.md),
          _noteField(),
        ],
      ),
    );
  }

  Widget _billSummary(ShadThemeData theme, Supplier supplier, String unit) {
    return ListenableBuilder(
      listenable: Listenable.merge(<Listenable>[_qty, _unitCost, _paidNow]),
      builder: (BuildContext context, Widget? child) {
        final double parsedQty = double.tryParse(_qty.text.trim()) ?? 0;
        final double qty = parsedQty.isFinite && parsedQty > 0 ? parsedQty : 0;
        final int? parsedCost = _parsePaise(_unitCost.text);
        final int unitCostPaise = parsedCost == null || parsedCost < 0
            ? 0
            : parsedCost;
        final int total = (qty * unitCostPaise).round();
        final String totalLine =
            'Bill total ${formatPaise(total)} for ${formatQty(qty)} $unit';
        final String resultLine;
        switch (_payment) {
          case _BillPayment.paidNow:
            resultLine = 'Paying now ${formatPaise(total)} · On credit ₹0';
          case _BillPayment.onCredit:
            resultLine = '${formatPaise(total)} to pay to ${supplier.name}';
          case _BillPayment.partlyPaid:
            final int? parsedPaid = _parsePaise(_paidNow.text);
            final int paid = parsedPaid == null || parsedPaid < 0
                ? 0
                : parsedPaid;
            final int credit = paid > total ? 0 : total - paid;
            resultLine =
                'Paying now ${formatPaise(paid)} · '
                'On credit ${formatPaise(credit)}';
        }

        return Semantics(
          container: true,
          liveRegion: true,
          label: '$totalLine. $resultLine',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                totalLine,
                key: const Key('bill-total'),
                style: theme.bodyStrong,
              ),
              const SizedBox(height: Space.xxs),
              Text(
                resultLine,
                key: const Key('bill-result'),
                style: theme.body,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _noteField() => AppTextField(
    key: const Key('stock-note'),
    label: 'Note (optional)',
    controller: _note,
    placeholder: 'e.g. Restocked from supplier',
    enabled: !_busy,
    onChanged: (_) {
      if (_error != null) setState(() => _error = null);
    },
  );

  /// The count and the optional note, side by side on a desk and stacked on a
  /// phone, so the pair never squeezes either field under 150 px.
  Widget _numberFields(String unit, {bool includeNote = true}) {
    final Widget qty = AppTextField(
      key: const Key('stock-qty'),
      label: 'Quantity',
      semanticsLabel: 'Quantity in $unit',
      controller: _qty,
      focusNode: _qtyFocus,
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
    if (!includeNote) return qty;
    final Widget note = _noteField();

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
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (busy) ...<Widget>[
            BusyDots(size: 4, color: color),
            const SizedBox(width: Space.sm),
          ],
          Flexible(
            child: Text(label, textAlign: TextAlign.center, softWrap: true),
          ),
        ],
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
