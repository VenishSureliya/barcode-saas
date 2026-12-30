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
import '../../widgets/ui/app_back_button.dart';
import '../../widgets/ui/app_dialog.dart';
import '../../widgets/ui/app_field.dart';
import '../../widgets/ui/app_panel.dart';
import '../../widgets/ui/app_row_button.dart';
import '../../widgets/ui/app_text_field.dart';
import '../../widgets/ui/app_toast.dart';
import '../../widgets/ui/async_content.dart';
import '../../widgets/ui/button_label.dart';
import '../../widgets/ui/choice_chips.dart';
import '../../widgets/ui/choice_field.dart';
import '../../widgets/ui/loading_trace.dart';
import '../../widgets/ui/page_scaffold.dart';

/// One customer's khata: what they owe, their bills, and the button to record
/// a payment. Tapping a bill opens the same bill page the rest of the app uses.
class CustomerKhataPage extends ConsumerWidget {
  const CustomerKhataPage({required this.customerId, super.key});

  final String customerId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Customer>> customers = ref.watch(customersProvider);

    return PageScaffold(
      leading: const AppBackButton(label: 'Customers'),
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(customersProvider.future),
        () => ref.read(customerBillsProvider(customerId).future),
      ]),
      children: <Widget>[
        AsyncContent<List<Customer>>(
          value: customers,
          height: 320,
          loading: 'Reading the customer',
          onRetry: () => ref.invalidate(customersProvider),
          builder: (List<Customer> all) {
            Customer? found;
            for (final Customer customer in all) {
              if (customer.id == customerId) {
                found = customer;
                break;
              }
            }
            if (found == null) {
              return EmptyState(
                title: 'That customer is not in this list',
                body:
                    'Their khata may have been cleared or removed. Open '
                    'Customers to see everyone who owes you.',
                icon: LucideIcons.searchX,
                action: ShadButton.outline(
                  height: AppTheme.controlHeight,
                  onPressed: () => _goToUdhaar(context),
                  child: const ButtonLabel('Back to customers'),
                ),
              );
            }
            return _KhataBody(customer: found);
          },
        ),
      ],
    );
  }
}

void _goToUdhaar(BuildContext context) {
  final GoRouter? router = GoRouter.maybeOf(context);
  if (router != null) {
    router.go(AppPath.financeTab('udhaar'));
  }
}

class _KhataBody extends ConsumerWidget {
  const _KhataBody({required this.customer});

  final Customer customer;

  Future<void> _collect(BuildContext context, WidgetRef ref) {
    return showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext dialogContext) => PopScope(
        canPop: false,
        child: _CollectPaymentDialog(customer: customer),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<CustomerBill>> bills = ref.watch(
      customerBillsProvider(customer.id),
    );
    final String phone = (customer.phone ?? '').trim();
    final bool clear = !customer.hasOutstanding;
    final int openBills = customer.openBillCount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppPanel(
          title: customer.name,
          eyebrow: 'Udhaar khata',
          subtitle: phone.isEmpty ? 'No phone added' : phone,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                container: true,
                label: clear
                    ? '${customer.name}, all clear'
                    : '${customer.name} owes ${formatPaise(customer.outstandingPaise)} across '
                          '$openBills ${openBills == 1 ? 'bill' : 'bills'}',
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        clear
                            ? 'All clear'
                            : '${formatPaise(customer.outstandingPaise)} due',
                        style: theme.metric.copyWith(
                          fontSize: 32,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: Space.xs),
                      Text(
                        clear
                            ? 'This customer does not owe anything now.'
                            : '${openBills == 1 ? '1 bill is' : '$openBills bills are'} still open.',
                        style: theme.tiny,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: Space.lg),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: <Widget>[
                  ShadButton(
                    height: AppTheme.controlHeight,
                    enabled: !clear,
                    leading: const Icon(LucideIcons.handCoins, size: 15),
                    onPressed: clear ? null : () => _collect(context, ref),
                    child: const ButtonLabel('Collect payment'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Bills',
          eyebrow: bills.hasValue
              ? bills.value!.length == 1
                    ? '1 bill'
                    : '${bills.value!.length} bills'
              : null,
          subtitle: 'Newest first. Tap a bill to open it.',
          child: AsyncContent<List<CustomerBill>>(
            value: bills,
            height: 240,
            loading: 'Reading bills',
            onRetry: () => ref.invalidate(customerBillsProvider(customer.id)),
            builder: (List<CustomerBill> all) {
              if (all.isEmpty) {
                return EmptyState(
                  title: 'No bills on this khata yet',
                  body: 'A bill sold on udhaar will appear here immediately.',
                  icon: LucideIcons.receipt,
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (int i = 0; i < all.length; i++) ...<Widget>[
                    if (i > 0)
                      Container(height: 1, color: theme.colorScheme.border),
                    _KhataBillRow(bill: all[i], customerId: customer.id),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

class _KhataBillRow extends StatelessWidget {
  const _KhataBillRow({required this.bill, required this.customerId});

  final CustomerBill bill;
  final String customerId;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String stamp = formatShopDate(bill.soldAt);
    final String status = bill.paymentStatus.label;
    final bool cancelled = bill.cancelled;
    final String summary =
        'Bill ${bill.reference}, $stamp at ${bill.outletName}, '
        'total ${formatPaise(bill.totalPaise)}, paid ${formatPaise(bill.paidPaise)}, '
        'outstanding ${formatPaise(bill.outstandingPaise)}, $status';

    return AppRowButton(
      onPressed: () {
        final GoRouter? router = GoRouter.maybeOf(context);
        if (router != null) {
          router.go(
            AppPath.bill(bill.saleId),
            extra: AppPath.customerKhata(customerId),
          );
        }
      },
      label: summary,
      excludeSemantics: true,
      minHeight: 64,
      padding: const EdgeInsets.symmetric(
        vertical: Space.md,
        horizontal: Space.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                bill.reference,
                style: theme.bodyStrong.copyWith(
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
              FinanceStatusWord(
                label: status,
                alert: cancelled,
                icon: cancelled ? LucideIcons.circleAlert : null,
              ),
            ],
          ),
          const SizedBox(height: Space.xs),
          Text('$stamp · ${bill.outletName}', style: theme.tiny),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.xl,
            runSpacing: Space.sm,
            children: <Widget>[
              FinanceFigure(
                label: 'Total',
                value: formatPaise(bill.totalPaise),
              ),
              FinanceFigure(label: 'Paid', value: formatPaise(bill.paidPaise)),
              FinanceFigure(
                label: 'Outstanding',
                value: formatPaise(bill.outstandingPaise),
                emphasize: bill.outstandingPaise > 0,
                alert: false,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The dialog that records a customer's payment against their oldest bills.
class _CollectPaymentDialog extends ConsumerStatefulWidget {
  const _CollectPaymentDialog({required this.customer});

  final Customer customer;

  @override
  ConsumerState<_CollectPaymentDialog> createState() =>
      _CollectPaymentDialogState();
}

class _CollectPaymentDialogState extends ConsumerState<_CollectPaymentDialog> {
  late final TextEditingController _amount = TextEditingController(
    text: paiseToInput(widget.customer.outstandingPaise),
  );
  final TextEditingController _note = TextEditingController();
  final FocusNode _amountFocus = FocusNode();
  String _method = paymentMethods.first.value;
  String? _outletId;
  bool _busy = false;
  String? _amountError;
  String? _outletError;
  String? _error;
  String? _clientRequestId;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    _amountFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final int? paise = parseRupeeInput(_amount.text);
    String? amountError;
    if (_amount.text.trim().isEmpty) {
      amountError = 'Enter the amount received.';
    } else if (paise == null) {
      amountError = 'Enter an amount like 250 or 250.50.';
    } else if (paise <= 0) {
      amountError = 'Enter an amount above zero.';
    } else if (paise > widget.customer.outstandingPaise) {
      amountError = 'The payment is more than the outstanding balance.';
    }

    final List<Outlet> outlets = _activeOutlets(ref.read(outletsProvider));
    final String? outletId =
        _outletId ?? (outlets.isEmpty ? null : outlets.first.id);
    String? outletError;
    if (outletId == null) {
      outletError = 'Open an outlet before recording a payment.';
    }

    if (amountError != null || outletError != null) {
      setState(() {
        _amountError = amountError;
        _outletError = outletError;
        _error = null;
      });
      if (amountError != null) _amountFocus.requestFocus();
      return;
    }

    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) {
      setState(() => _error = 'Could not find this shop. Try again.');
      return;
    }

    setState(() {
      _busy = true;
      _amountError = null;
      _outletError = null;
      _error = null;
    });

    final int paid = paise!;
    final String note = _note.text.trim();
    final String requestId = _clientRequestId ??= newClientRequestId();
    try {
      final TenancyRepository repo = ref.read(tenancyRepositoryProvider);
      await repo.recordCustomerPayment(
        businessId: businessId,
        customerId: widget.customer.id,
        amountPaise: paid,
        method: _method,
        outletId: outletId!,
        note: note.isEmpty ? null : note,
        clientRequestId: requestId,
      );
      refreshBusiness(ref);
      if (!mounted) return;
      final int balance = widget.customer.outstandingPaise - paid;
      showAppToast(
        context,
        title: 'Payment recorded',
        description: balance > 0
            ? '${widget.customer.name} paid ${formatPaise(paid)}. '
                  '${widget.customer.name} still owes you '
                  '${formatPaise(balance)}.'
            : '${widget.customer.name} paid ${formatPaise(paid)}. '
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
    final AsyncValue<List<Outlet>> outlets = ref.watch(outletsProvider);
    final List<Outlet> active = _activeOutlets(outlets);
    final String? selectedId =
        _outletId ?? (active.isEmpty ? null : active.first.id);
    String? selectedName;
    for (final Outlet outlet in active) {
      if (outlet.id == selectedId) {
        selectedName = outlet.name;
        break;
      }
    }

    return AppDialog(
      title: Semantics(header: true, child: const Text('Record payment')),
      description: Text(
        '${widget.customer.name} owes '
        '${formatPaise(widget.customer.outstandingPaise)}.',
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
            placeholder: 'e.g. 250',
            error: _amountError,
            enabled: !_busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: <TextInputFormatter>[
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
            ],
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _submit(),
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
          if (outlets.hasError)
            AppField(
              label: 'Outlet',
              error: _outletError ?? readFailureMessage(outlets.error!),
              child: Align(
                alignment: Alignment.centerLeft,
                child: ShadButton.outline(
                  height: AppTheme.controlHeight,
                  enabled: !_busy,
                  onPressed: _busy
                      ? null
                      : () => ref.invalidate(outletsProvider),
                  child: const ButtonLabel('Try again'),
                ),
              ),
            )
          else if (outlets.isLoading)
            AppField(
              label: 'Outlet',
              child: LoadingTrace(
                label: 'Reading outlets',
                minHeight: MediaQuery.textScalerOf(context).scale(14) > 19
                    ? 140
                    : 64,
              ),
            )
          else if (active.isEmpty)
            AppField(
              label: 'Outlet',
              error: _outletError,
              child: Text(
                'Open an outlet before recording a payment.',
                style: theme.body,
              ),
            )
          else
            ChoiceField(
              label: 'Outlet',
              options: <String>[
                for (final Outlet outlet in active) outlet.name,
              ],
              value: selectedName,
              enabled: !_busy,
              error: _outletError,
              hint: 'Where the money was received.',
              onSelected: (String name) {
                if (_busy) return;
                String? id;
                for (final Outlet outlet in active) {
                  if (outlet.name == name) {
                    id = outlet.id;
                    break;
                  }
                }
                setState(() {
                  _clientRequestId = null;
                  _outletId = id;
                  _outletError = null;
                  _error = null;
                });
              },
            ),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Note (optional)',
            controller: _note,
            placeholder: 'e.g. Paid at the counter',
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

List<Outlet> _activeOutlets(AsyncValue<List<Outlet>> value) =>
    (value.value ?? const <Outlet>[])
        .where((Outlet outlet) => outlet.active)
        .toList();
