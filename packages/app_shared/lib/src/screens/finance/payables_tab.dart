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
import '../../widgets/finance/finance_format.dart';
import '../../widgets/finance/finance_parts.dart';
import '../../widgets/ui/app_dialog.dart';
import '../../widgets/ui/app_field.dart';
import '../../widgets/ui/app_panel.dart';
import '../../widgets/ui/app_row_button.dart';
import '../../widgets/ui/app_text_field.dart';
import '../../widgets/ui/app_toast.dart';
import '../../widgets/ui/async_content.dart';
import '../../widgets/ui/button_label.dart';
import '../../widgets/ui/choice_chips.dart';
import '../../widgets/ui/initials_avatar.dart';
import '../../widgets/ui/wrapping_button.dart';

/// Opens the shared add-supplier dialog. Used by the Suppliers tab and the
/// Money overview quick actions so adding a supplier is one step from either.
Future<void> showAddSupplierDialog(BuildContext context) {
  return showAppDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext dialogContext) =>
        PopScope(canPop: false, child: const _AddSupplierDialog()),
  );
}

/// Suppliers the shop still needs to pay, with their purchase bills tucked
/// underneath. An owner can add a supplier and record a payment; an employee
/// reads the same list without the payment controls.
class PayablesTab extends ConsumerStatefulWidget {
  const PayablesTab({super.key});

  @override
  ConsumerState<PayablesTab> createState() => _PayablesTabState();
}

class _PayablesTabState extends ConsumerState<PayablesTab> {
  String? _selectedSupplierId;

  Future<void> _addSupplier() {
    return showAddSupplierDialog(context);
  }

  void _openInventory() {
    final GoRouter? router = GoRouter.maybeOf(context);
    router?.go(AppPath.inventory, extra: AppPath.financeTab('payables'));
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool owner = ref.watch(roleProvider) == BusinessRole.owner;
    final AsyncValue<List<SupplierBalance>> suppliers = ref.watch(
      supplierBalancesProvider,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text('Suppliers', style: theme.cardTitle),
        ),
        const SizedBox(height: Space.xs),
        Text(
          'You owe suppliers for stock bought on credit. Add a supplier, then '
          'record their bill from a stock purchase.',
          style: theme.tiny,
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: <Widget>[
            WrappingButton(
              label: 'Add supplier',
              variant: AppButtonVariant.primary,
              leading: const Icon(LucideIcons.plus, size: 16),
              onPressed: _addSupplier,
            ),
            WrappingButton(
              label: 'Add stock on credit',
              variant: AppButtonVariant.outline,
              leading: const Icon(LucideIcons.packagePlus, size: 16),
              onPressed: _openInventory,
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        Text(
          'To record a supplier bill: open a product in Inventory → Stock → '
          'Add stock → Bought. Enter what you paid now and what stays on '
          'credit.',
          style: theme.tiny,
        ),
        if (!owner) ...<Widget>[
          const SizedBox(height: Space.sm),
          Text(
            'You can add suppliers and record purchases. Only an owner can '
            'settle supplier bills or void payments and purchases.',
            style: theme.body,
          ),
        ],
        const SizedBox(height: Space.lg),
        AsyncContent<List<SupplierBalance>>(
          value: suppliers,
          height: 300,
          loading: 'Reading supplier bills',
          onRetry: () => ref.invalidate(supplierBalancesProvider),
          builder: (List<SupplierBalance> all) {
            if (all.isEmpty) {
              return EmptyState(
                title: 'No supplier bills yet',
                body:
                    'Add stock bought on credit to create a supplier bill: '
                    'open a product in Inventory → Stock → Add stock → Bought.',
                icon: LucideIcons.receiptText,
                action: WrappingButton(
                  label: 'Add stock on credit',
                  variant: AppButtonVariant.outline,
                  leading: const Icon(LucideIcons.packagePlus, size: 16),
                  onPressed: _openInventory,
                ),
              );
            }
            final int due = all.fold<int>(
              0,
              (int sum, SupplierBalance supplier) =>
                  sum + supplier.outstandingPaise,
            );
            final int dueCount = all
                .where((SupplierBalance supplier) => supplier.hasOutstanding)
                .length;
            final String? selectedId =
                all.any((SupplierBalance s) => s.id == _selectedSupplierId)
                ? _selectedSupplierId
                : null;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (dueCount == 0)
                  Text('All supplier bills are clear.', style: theme.bodyStrong)
                else
                  Text(
                    dueCount == 1
                        ? '${formatPaise(due)} to pay 1 supplier'
                        : '${formatPaise(due)} to pay $dueCount suppliers',
                    style: theme.bodyStrong,
                  ),
                const SizedBox(height: Space.md),
                AppPanel(
                  title: 'Suppliers',
                  eyebrow: dueCount == 0
                      ? 'All clear'
                      : '${formatPaise(due)} to pay',
                  subtitle: 'Tap a supplier to see their bills.',
                  padding: const EdgeInsets.all(Space.lg),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      for (int i = 0; i < all.length; i++) ...<Widget>[
                        if (i > 0)
                          Container(height: 1, color: theme.colorScheme.border),
                        _SupplierRow(
                          supplier: all[i],
                          expanded: selectedId == all[i].id,
                          onPressed: () => setState(() {
                            _selectedSupplierId = selectedId == all[i].id
                                ? null
                                : all[i].id;
                          }),
                        ),
                        if (selectedId == all[i].id)
                          Padding(
                            padding: const EdgeInsets.only(
                              left: Space.xs,
                              right: Space.xs,
                              bottom: Space.md,
                            ),
                            child: _SupplierBills(
                              supplier: all[i],
                              owner: owner,
                            ),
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
}

class _SupplierRow extends StatelessWidget {
  const _SupplierRow({
    required this.supplier,
    required this.expanded,
    required this.onPressed,
  });

  final SupplierBalance supplier;
  final bool expanded;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool due = supplier.hasOutstanding;
    final String dueLine = due
        ? 'You owe ${supplier.name} ${formatPaise(supplier.outstandingPaise)}'
        : 'Clear';
    final String billLine =
        '${supplier.billCount} ${supplier.billCount == 1 ? 'bill' : 'bills'}';
    final String label =
        '${supplier.name}, $dueLine, $billLine. '
        '${expanded ? 'Hide' : 'Show'} bills';

    return AppRowButton(
      onPressed: onPressed,
      selected: expanded,
      label: label,
      excludeSemantics: true,
      minHeight: 64,
      padding: const EdgeInsets.symmetric(
        vertical: Space.md,
        horizontal: Space.xs,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InitialsAvatar(initials: supplier.initials, size: 36),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(supplier.name, style: theme.bodyStrong),
                const SizedBox(height: 2),
                Text(dueLine, style: theme.body),
                const SizedBox(height: 2),
                Text(billLine, style: theme.tiny),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Icon(
              expanded ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: 18,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
        ],
      ),
    );
  }
}

class _SupplierBills extends ConsumerWidget {
  const _SupplierBills({required this.supplier, required this.owner});

  final SupplierBalance supplier;
  final bool owner;

  Future<void> _recordPayment(BuildContext context, PurchaseBalance purchase) {
    return showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => PopScope(
        canPop: false,
        child: _SupplierPaymentDialog(purchase: purchase),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<PurchaseBalance>> purchases = ref.watch(
      purchaseBalancesProvider,
    );

    return AsyncContent<List<PurchaseBalance>>(
      value: purchases,
      height: 140,
      loading: 'Reading bills',
      onRetry: () => ref.invalidate(purchaseBalancesProvider),
      builder: (List<PurchaseBalance> all) {
        final List<PurchaseBalance> bills =
            all
                .where((PurchaseBalance p) => p.supplierId == supplier.id)
                .toList()
              ..sort(
                (PurchaseBalance a, PurchaseBalance b) =>
                    b.purchasedAt.compareTo(a.purchasedAt),
              );
        if (bills.isEmpty) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            child: Text('No bills for this supplier yet.', style: theme.muted),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < bills.length; i++) ...<Widget>[
              if (i > 0) Container(height: 1, color: theme.colorScheme.border),
              _PurchaseRow(
                purchase: bills[i],
                owner: owner,
                onRecordPayment: () => _recordPayment(context, bills[i]),
              ),
            ],
          ],
        );
      },
    );
  }
}

class _PurchaseRow extends StatelessWidget {
  const _PurchaseRow({
    required this.purchase,
    required this.owner,
    required this.onRecordPayment,
  });

  final PurchaseBalance purchase;
  final bool owner;
  final VoidCallback onRecordPayment;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final DateTime now = DateTime.now();
    final bool overdue = purchase.isOverdue(now);
    final bool voided = purchase.isVoided;
    final String stamp = formatShopDate(purchase.purchasedAt);
    final String? dueDate = purchase.dueDate == null
        ? null
        : formatShopDate(purchase.dueDate!);
    final bool canPay = owner && purchase.isOpen;
    final String meta = dueDate == null ? stamp : '$stamp · Due $dueDate';
    final String summary =
        'Bill ${purchase.reference}, $meta, total '
        '${formatPaise(purchase.totalPaise)}, paid '
        '${formatPaise(purchase.paidPaise)}, balance '
        '${formatPaise(purchase.balancePaise)}, ${purchase.statusLabel}'
        '${overdue ? ', overdue' : ''}';

    return Semantics(
      container: true,
      label: summary,
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text(
                  purchase.reference,
                  style: theme.bodyStrong.copyWith(
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
                FinanceStatusWord(label: purchase.statusLabel, alert: voided),
                if (overdue)
                  const FinanceStatusWord(
                    label: 'Overdue',
                    alert: true,
                    icon: LucideIcons.triangleAlert,
                  ),
              ],
            ),
            const SizedBox(height: Space.xs),
            Text(meta, style: theme.tiny),
            const SizedBox(height: Space.sm),
            Wrap(
              spacing: Space.xl,
              runSpacing: Space.sm,
              children: <Widget>[
                FinanceFigure(
                  label: 'Total',
                  value: formatPaise(purchase.totalPaise),
                ),
                FinanceFigure(
                  label: 'Paid',
                  value: formatPaise(purchase.paidPaise),
                ),
                FinanceFigure(
                  label: 'Balance',
                  value: formatPaise(purchase.balancePaise),
                  emphasize: purchase.balancePaise > 0,
                  alert: overdue && purchase.balancePaise > 0,
                ),
              ],
            ),
            if (canPay) ...<Widget>[
              const SizedBox(height: Space.md),
              ShadButton.outline(
                height: AppTheme.controlHeight,
                leading: const Icon(LucideIcons.handCoins, size: 15),
                onPressed: onRecordPayment,
                child: const ButtonLabel('Record payment'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Records a payment against one supplier bill.
class _SupplierPaymentDialog extends ConsumerStatefulWidget {
  const _SupplierPaymentDialog({required this.purchase});

  final PurchaseBalance purchase;

  @override
  ConsumerState<_SupplierPaymentDialog> createState() =>
      _SupplierPaymentDialogState();
}

class _SupplierPaymentDialogState
    extends ConsumerState<_SupplierPaymentDialog> {
  late final TextEditingController _amount = TextEditingController(
    text: paiseToInput(widget.purchase.balancePaise),
  );
  final TextEditingController _reference = TextEditingController();
  final TextEditingController _note = TextEditingController();
  final FocusNode _amountFocus = FocusNode();
  String _method = paymentMethods.first.value;
  bool _busy = false;
  String? _amountError;
  String? _error;
  String? _clientRequestId;

  @override
  void dispose() {
    _amount.dispose();
    _reference.dispose();
    _note.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final int? paise = parseRupeeInput(_amount.text);
    String? amountError;
    if (_amount.text.trim().isEmpty) {
      amountError = 'Enter the payment amount.';
    } else if (paise == null) {
      amountError = 'Enter an amount like 250 or 250.50.';
    } else if (paise <= 0) {
      amountError = 'Enter an amount above zero.';
    } else if (paise > widget.purchase.balancePaise) {
      amountError = 'The payment is more than the balance due.';
    }
    if (amountError != null) {
      setState(() {
        _amountError = amountError;
        _error = null;
      });
      _amountFocus.requestFocus();
      return;
    }

    setState(() {
      _busy = true;
      _amountError = null;
      _error = null;
    });

    final int paid = paise!;
    final String reference = _reference.text.trim();
    final String note = _note.text.trim();
    final String requestId = _clientRequestId ??= newClientRequestId();
    try {
      final TenancyRepository repo = ref.read(tenancyRepositoryProvider);
      await repo.recordSupplierPayment(
        purchaseId: widget.purchase.id,
        amountPaise: paid,
        method: _method,
        reference: reference.isEmpty ? null : reference,
        note: note.isEmpty ? null : note,
        clientRequestId: requestId,
      );
      refreshBusiness(ref);
      if (!mounted) return;
      final int balance = widget.purchase.balancePaise - paid;
      showAppToast(
        context,
        title: 'Payment recorded',
        description: balance > 0
            ? 'You paid ${widget.purchase.supplierName} ${formatPaise(paid)}. '
                  'You still owe ${widget.purchase.supplierName} '
                  '${formatPaise(balance)}.'
            : 'You paid ${widget.purchase.supplierName} ${formatPaise(paid)}. '
                  'Bill fully paid.',
        tone: AppToastTone.success,
      );
      Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return AppDialog(
      title: Semantics(header: true, child: const Text('Record payment')),
      description: Text(
        'Bill ${widget.purchase.reference} from '
        '${widget.purchase.supplierName}. Balance '
        '${formatPaise(widget.purchase.balancePaise)}.',
      ),
      maxWidth: 480,
      actions: <Widget>[
        ShadButton.outline(
          height: AppTheme.controlHeight,
          enabled: !_busy,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
        ShadButton(
          height: AppTheme.controlHeight,
          enabled: !_busy,
          onPressed: _busy ? null : _submit,
          child: ButtonLabel(_busy ? 'Recording payment…' : 'Record payment'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppTextField(
            label: 'Amount',
            controller: _amount,
            focusNode: _amountFocus,
            prefix: '₹',
            placeholder: 'e.g. 2500',
            error: _amountError,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              _clientRequestId = null;
              if (_amountError != null || _error != null) {
                setState(() {
                  _amountError = null;
                  _error = null;
                });
              }
            },
          ),
          const SizedBox(height: Space.md),
          AppField(
            label: 'Method',
            child: Semantics(
              container: true,
              label: 'Method',
              explicitChildNodes: true,
              child: Wrap(
                alignment: WrapAlignment.start,
                children: <Widget>[
                  ChoiceChips<String>(
                    values: <String>[
                      for (final ({String value, String label}) option
                          in paymentMethods)
                        option.value,
                    ],
                    selected: _method,
                    labelOf: paymentMethodLabel,
                    enabled: !_busy,
                    onChoose: (String value) {
                      if (_busy) return;
                      setState(() {
                        _clientRequestId = null;
                        _method = value;
                        _error = null;
                      });
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Reference (optional)',
            controller: _reference,
            placeholder: 'e.g. UTR or cheque number',
            enabled: !_busy,
            textInputAction: TextInputAction.next,
            onChanged: (_) => _clientRequestId = null,
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Note (optional)',
            controller: _note,
            placeholder: 'e.g. Paid by UPI',
            enabled: !_busy,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
            onChanged: (_) => _clientRequestId = null,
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
        ],
      ),
    );
  }
}

class _AddSupplierDialog extends ConsumerStatefulWidget {
  const _AddSupplierDialog();

  @override
  ConsumerState<_AddSupplierDialog> createState() => _AddSupplierDialogState();
}

class _AddSupplierDialogState extends ConsumerState<_AddSupplierDialog> {
  final TextEditingController _name = TextEditingController();
  final TextEditingController _phone = TextEditingController();
  final FocusNode _nameFocus = FocusNode();
  bool _busy = false;
  String? _nameError;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() {
        _nameError = 'Enter the supplier name.';
        _error = null;
      });
      _nameFocus.requestFocus();
      return;
    }
    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) {
      setState(() => _error = 'Could not find this shop. Try again.');
      return;
    }
    setState(() {
      _busy = true;
      _nameError = null;
      _error = null;
    });
    final String phone = _phone.text.trim();
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .createSupplier(
            businessId: businessId,
            name: name,
            phone: phone.isEmpty ? null : phone,
          );
      refreshBusiness(ref);
      if (!mounted) return;
      showAppToast(
        context,
        title: 'Supplier added',
        description:
            '$name is saved. Record a bill from a stock purchase: open a '
            'product in Inventory → Stock → Add stock → Bought.',
        tone: AppToastTone.success,
      );
      Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return AppDialog(
      title: Semantics(header: true, child: const Text('Add a supplier')),
      description: const Text(
        'Save the supplier now. Add their bill from a stock purchase: '
        'open a product in Inventory → Stock → Add stock → Bought.',
      ),
      maxWidth: 420,
      actions: <Widget>[
        ShadButton.outline(
          height: AppTheme.controlHeight,
          enabled: !_busy,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
        ShadButton(
          height: AppTheme.controlHeight,
          enabled: !_busy,
          onPressed: _busy ? null : _submit,
          child: ButtonLabel(_busy ? 'Saving…' : 'Add supplier'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppTextField(
            label: 'Supplier name',
            controller: _name,
            focusNode: _nameFocus,
            placeholder: 'e.g. Meridian Wholesale',
            error: _nameError,
            enabled: !_busy,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_nameError != null || _error != null) {
                setState(() {
                  _nameError = null;
                  _error = null;
                });
              }
            },
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Phone (optional)',
            controller: _phone,
            placeholder: 'e.g. 98200 11223',
            enabled: !_busy,
            keyboardType: TextInputType.phone,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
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
        ],
      ),
    );
  }
}
