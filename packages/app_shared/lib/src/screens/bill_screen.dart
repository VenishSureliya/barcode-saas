import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/session.dart';
import '../feedback.dart';
import '../navigation/app_paths.dart';
import '../receipts/receipt_pdf.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/sales/bill_barcode_block.dart';
import '../widgets/sales/bill_status.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/app_dialog.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/page_action.dart';
import '../widgets/ui/page_scaffold.dart';

/// How the bill page hands a receipt to the platform. Tests override this seam
/// so the busy state and failures are exercised without a share sheet.
typedef ReceiptSharer = Future<void> Function({
  required Bill bill,
  required ReceiptHeader header,
});

final Provider<ReceiptSharer> receiptSharerProvider = Provider<ReceiptSharer>(
  (Ref ref) => shareReceipt,
);

/// One sale, with its lines and its receipt.
///
/// Everything on the page comes from the stored sale. Prices, costs and the
/// total were copied onto the row when it happened, so opening an old bill does
/// not quietly reprice it from today's catalogue. Sharing hands the customer
/// the same document they were given at the till.
class BillScreen extends ConsumerStatefulWidget {
  const BillScreen({
    required this.saleId,
    this.backLabel = 'Sales history',
    super.key,
  });

  final String saleId;

  /// The page Back names: history normally, Cart when just recorded at the
  /// cart page.
  final String backLabel;

  @override
  ConsumerState<BillScreen> createState() => _BillScreenState();
}

class _BillScreenState extends ConsumerState<BillScreen> {
  bool _printing = false;
  bool _cancelling = false;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<Bill> value = ref.watch(billProvider(widget.saleId));
    final Bill? bill = value.value;

    return PageScaffold(
      leading: AppBackButton(label: widget.backLabel),
      actions: <Widget>[
        if (bill != null && !bill.cancelled)
          PageAction(
            label: 'New sale',
            icon: LucideIcons.plus,
            primary: true,
            enabled: !_cancelling && !_printing,
            onPressed: () => _startNewSale(bill),
          ),
        PageAction(
          label: _printing ? 'Preparing receipt…' : 'Share receipt',
          icon: LucideIcons.share2,
          enabled: bill != null && !_printing && !_cancelling,
          onPressed: bill == null ? null : () => _printReceipt(bill),
        ),
        if (bill != null && !bill.cancelled && !bill.hasRecordedPayment)
          PageAction(
            label: _cancelling ? 'Cancelling…' : 'Cancel sale',
            icon: LucideIcons.ban,
            destructive: true,
            enabled: !_cancelling && !_printing,
            onPressed: () => _cancelSale(bill),
          ),
      ],
      children: <Widget>[
        AsyncContent<Bill>(
          value: value,
          height: 320,
          loading: 'Reading the sale…',
          onRetry: () => ref.invalidate(billProvider(widget.saleId)),
          builder: (Bill recorded) => _BillBody(bill: recorded),
        ),
      ],
    );
  }

  void _startNewSale(Bill bill) {
    // The bill stays the opener hint so system Back returns to it, while the
    // basket on the Cart page is ready for the next customer.
    context.go(AppPath.cart, extra: AppPath.bill(bill.id));
  }

  Future<void> _cancelSale(Bill bill) async {
    if (_cancelling || bill.cancelled) return;
    final bool confirmed =
        await showAppDialog<bool>(
          context: context,
          builder: (BuildContext context) => AppDialog(
            title: Semantics(
              header: true,
              child: const Text('Cancel this sale?'),
            ),
            description: Text(
              'The sale will be marked cancelled, its stock returned to '
              '${bill.outletName}, and the cancellation recorded in activity.',
            ),
            actions: <Widget>[
              ShadButton.outline(
                height: 48,
                onPressed: () => Navigator.of(context).pop(false),
                child: const ButtonLabel('Keep sale'),
              ),
              ShadButton.destructive(
                height: 48,
                onPressed: () => Navigator.of(context).pop(true),
                child: const ButtonLabel('Cancel sale'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;

    setState(() => _cancelling = true);
    try {
      await ref.read(tenancyRepositoryProvider).cancelSale(bill.id);
      if (!mounted) return;
      refreshBusiness(ref);
      ref.invalidate(billProvider(widget.saleId));
      setState(() => _cancelling = false);
      showAppToast(
        context,
        title: 'Sale cancelled',
        description: 'Stock returned to ${bill.outletName}.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _cancelling = false);
      showAppToast(
        context,
        title: 'The sale was not cancelled',
        description: failureMessage(error),
        tone: AppToastTone.error,
      );
    }
  }

  Future<void> _printReceipt(Bill bill) async {
    final Membership? membership = ref.read(currentMembershipProvider);
    final List<Outlet> outlets =
        ref.read(outletsProvider).value ?? const <Outlet>[];
    String? address;
    for (final Outlet outlet in outlets) {
      final bool matches = bill.outletId == null
          ? outlet.name == bill.outletName
          : outlet.id == bill.outletId;
      if (matches) address = outlet.address;
    }

    setState(() => _printing = true);
    try {
      await ref.read(receiptSharerProvider)(
        bill: bill,
        header: ReceiptHeader(
          businessName: membership?.businessName ?? 'Receipt',
          outletAddress: address,
        ),
      );
    } on Object catch (error) {
      if (mounted) {
        showAppToast(
          context,
          title: 'Could not share the receipt',
          description: failureMessage(error),
          tone: AppToastTone.error,
        );
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }
}

class _BillBody extends ConsumerWidget {
  const _BillBody({required this.bill});

  final Bill bill;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final BusinessRole? role = ref.watch(roleProvider);
    final bool owner = role == BusinessRole.owner;
    final BillPaymentStatus status = billStatusOf(
      cancelled: bill.cancelled,
      status: bill.paymentStatus,
    );
    final String stamp = DateFormat('d MMMM yyyy, HH:mm').format(bill.soldAt);
    final int adjustment = bill.totalPaise - bill.linesTotalPaise;
    final String? rawCustomer = bill.customerName?.trim();
    final String? customer = rawCustomer == null || rawCustomer.isEmpty
        ? null
        : rawCustomer;
    final String? rawMethod = bill.paymentMethod?.trim();
    final String? method = rawMethod == null || rawMethod.isEmpty
        ? null
        : paymentMethodLabel(rawMethod);
    final int due = status == BillPaymentStatus.cancelled
        ? 0
        : bill.outstandingPaise > 0
        ? bill.outstandingPaise
        : 0;
    final int paid = bill.paidPaise;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppPanel(
          eyebrow: 'Bill',
          title: bill.reference,
          trailing: BillStatusAtom(status: status, emphasised: true),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Icon(
                    customer == null
                        ? LucideIcons.user
                        : LucideIcons.circleUser,
                    size: 16,
                    color: customer == null
                        ? theme.colorScheme.mutedForeground
                        : theme.fg,
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(
                      customer ?? 'Walk-in',
                      style: customer == null ? theme.muted : theme.bodyStrong,
                      softWrap: true,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.lg,
                runSpacing: Space.xs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  _MetaItem(icon: LucideIcons.store, text: bill.outletName),
                  _MetaItem(icon: LucideIcons.clock, text: stamp),
                ],
              ),
              if (bill.cancelledAt case final DateTime cancelledAt) ...<Widget>[
                const SizedBox(height: Space.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(LucideIcons.ban, size: 15, color: theme.dangerText),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        'Cancelled on '
                        '${DateFormat('d MMMM yyyy, HH:mm').format(cancelledAt)}'
                        ' · stock returned to the shelf',
                        style: theme.tiny.copyWith(color: theme.dangerText),
                        softWrap: true,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Items',
          subtitle:
              '${formatQty(bill.items)} '
              '${bill.items == 1 ? 'unit' : 'units'} on this bill',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < bill.lines.length; i++) ...<Widget>[
                if (i > 0)
                  Container(height: 1, color: theme.colorScheme.border),
                _BillLineRow(line: bill.lines[i]),
              ],
              const SizedBox(height: Space.sm),
              Container(height: 1, color: theme.colorScheme.border),
              const SizedBox(height: Space.sm),
              if (adjustment != 0) ...<Widget>[
                _SummaryRow(
                  label: 'Subtotal',
                  value: formatPaise(bill.linesTotalPaise),
                ),
                _SummaryRow(
                  label: adjustment < 0 ? 'Discount' : 'Adjustment',
                  value: formatPaise(adjustment),
                ),
              ],
              _SummaryRow(
                label: 'Total',
                value: formatPaise(bill.totalPaise),
                lead: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Payment',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (status == BillPaymentStatus.cancelled)
                Text(
                  'This sale was cancelled. No payment is due.',
                  style: theme.body,
                  softWrap: true,
                )
              else ...<Widget>[
                _SummaryRow(label: 'Paid', value: formatPaise(paid)),
                if (due > 0) _SummaryRow(label: 'Due', value: formatPaise(due)),
              ],
              if (method != null)
                _SummaryRow(label: 'Method', value: method)
              else if (status != BillPaymentStatus.cancelled)
                Padding(
                  padding: const EdgeInsets.only(top: Space.xs),
                  child: Text('No payment method recorded.', style: theme.tiny),
                ),
              if (bill.hasRecordedPayment &&
                  status != BillPaymentStatus.cancelled)
                Padding(
                  padding: const EdgeInsets.only(top: Space.sm),
                  child: Text(
                    'This bill has a payment recorded. Refund or adjust the '
                    'payment before cancelling.',
                    style: theme.tiny,
                    softWrap: true,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Scan to open this bill',
          subtitle: 'The receipt carries the same code.',
          child: BillBarcodeBlock(
            saleId: bill.id,
            billNo: bill.billNo,
            reference: bill.reference,
          ),
        ),
        if (owner) ...<Widget>[
          const SizedBox(height: Space.lg),
          AppPanel(
            title: 'Profit',
            subtitle: 'Owner view · the cost stored with this sale',
            child: MetricLedger(
              entries: <LedgerEntry>[
                LedgerEntry(
                  label: 'Cost',
                  value: formatPaise(bill.costPaise),
                  memo: 'the cost that applied when it sold',
                ),
                LedgerEntry(
                  label: 'Margin',
                  value: formatPaise(bill.marginPaise),
                  memo: 'total minus cost',
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _MetaItem extends StatelessWidget {
  const _MetaItem({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Icon(icon, size: 15, color: theme.colorScheme.mutedForeground),
        const SizedBox(width: Space.xs + 2),
        Flexible(child: Text(text, style: theme.tiny, softWrap: true)),
      ],
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    this.lead = false,
  });

  final String label;
  final String value;
  final bool lead;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool stacked = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget labelText = Text(
      label,
      style: lead ? theme.bodyStrong.copyWith(fontSize: 15.5) : theme.body,
      softWrap: true,
    );
    final Widget valueText = Text(
      value,
      style: lead
          ? theme.metric.copyWith(fontSize: 22)
          : theme.figure.copyWith(fontSize: 15),
      textAlign: stacked ? TextAlign.start : TextAlign.end,
      softWrap: true,
    );
    final Widget row = stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              labelText,
              const SizedBox(height: Space.xs),
              valueText,
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              Expanded(child: labelText),
              const SizedBox(width: Space.md),
              valueText,
            ],
          );

    return Padding(
      padding: EdgeInsets.symmetric(vertical: lead ? Space.sm : Space.xs),
      child: row,
    );
  }
}

class _BillLineRow extends StatelessWidget {
  const _BillLineRow({required this.line});

  final BillLine line;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String unit = line.unit.trim();
    final String qtyUnit = unit.isEmpty
        ? formatQty(line.qty)
        : '${formatQty(line.qty)} $unit';
    final String price = '$qtyUnit × ${formatPaise(line.unitPricePaise)}';
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Widget name = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(line.productName, style: theme.bodyStrong, softWrap: true),
              const SizedBox(height: 2),
              Text(price, style: theme.tiny, softWrap: true),
            ],
          );
          final Widget total = Text(
            formatPaise(line.totalPaise),
            style: theme.figure.copyWith(fontSize: 15),
          );

          if (constraints.maxWidth < 420 || largeText) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                name,
                const SizedBox(height: Space.sm),
                total,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: name),
              const SizedBox(width: Space.md),
              total,
            ],
          );
        },
      ),
    );
  }
}
