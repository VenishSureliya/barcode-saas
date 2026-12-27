import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/session.dart';
import '../feedback.dart';
import '../receipts/receipt_pdf.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/app_dialog.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/page_action.dart';
import '../widgets/ui/page_scaffold.dart';

/// One sale, with its lines and its receipt.
///
/// Everything on the page comes from the stored sale. Prices, costs and the
/// total were copied onto the row when it happened, so opening an old bill does
/// not quietly reprice it from today's catalogue. Reprinting hands the customer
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
            label: _cancelling ? 'Cancelling…' : 'Cancel sale',
            icon: LucideIcons.ban,
            destructive: true,
            enabled: !_cancelling && !_printing,
            onPressed: () => _cancelSale(bill),
          ),
        PageAction(
          label: _printing ? 'Opening…' : 'Receipt',
          icon: LucideIcons.printer,
          enabled: bill != null && !_printing && !_cancelling,
          onPressed: bill == null ? null : () => _printReceipt(bill),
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
      await shareReceipt(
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
          title: 'Could not open the receipt',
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
    final String stamp = DateFormat('d MMMM yyyy, HH:mm').format(bill.soldAt);
    final int adjustment = bill.totalPaise - bill.linesTotalPaise;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        AppPanel(
          title: bill.outletName,
          eyebrow: stamp,
          subtitle:
              'Receipt ${shortSaleId(bill.id)}'
              '${bill.paymentMethod == null ? '' : ' · ${bill.paymentMethod}'}',
          child: MetricLedger(
            entries: <LedgerEntry>[
              if (bill.cancelledAt case final DateTime cancelledAt)
                LedgerEntry(
                  label: 'Status',
                  value: 'Cancelled',
                  memo:
                      '${DateFormat('d MMMM yyyy, HH:mm').format(cancelledAt)}'
                      ' · stock returned to the shelf',
                  alert: true,
                ),
              LedgerEntry(
                label: 'Total',
                value: formatPaise(bill.totalPaise),
                memo: 'what the customer paid',
              ),
              LedgerEntry(
                label: 'Items',
                value: formatQty(bill.items),
                memo: bill.items == 1
                    ? 'unit on this bill'
                    : 'units on this bill',
              ),
              if (owner) ...<LedgerEntry>[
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
              if (adjustment != 0)
                LedgerEntry(
                  label: 'Adjustment',
                  value: formatPaise(adjustment),
                  memo: 'the bill total differs from the line prices',
                  alert: adjustment < 0,
                ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Lines',
          subtitle: 'What was on the bill, at the price charged that day.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (int i = 0; i < bill.lines.length; i++) ...<Widget>[
                if (i > 0)
                  Container(height: 1, color: theme.colorScheme.border),
                _BillLineRow(line: bill.lines[i]),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        Text(
          'A reprint uses the stored sale, so it cannot disagree with the '
          'receipt the customer was given.',
          style: theme.tiny,
        ),
      ],
    );
  }
}

class _BillLineRow extends StatelessWidget {
  const _BillLineRow({required this.line});

  final BillLine line;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String price =
        '${formatQty(line.qty)} ${line.unit} × '
        '${formatPaise(line.unitPricePaise)}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final Widget name = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                line.productName,
                style: theme.bodyStrong,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(price, style: theme.tiny),
            ],
          );
          final Widget total = Text(
            formatPaise(line.totalPaise),
            style: theme.figure,
            maxLines: 1,
          );

          if (constraints.maxWidth < 420) {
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
