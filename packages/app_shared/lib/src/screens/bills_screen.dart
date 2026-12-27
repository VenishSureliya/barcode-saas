import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../feedback.dart';
import '../navigation/app_paths.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/inventory/scanner_launcher.dart';
import '../widgets/sales/bill_history_row.dart';
import '../widgets/sales/sale_scan_resolver.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_text_field.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/page_scaffold.dart';

/// Every sale this person is allowed to see, newest first.
///
/// The database decides the scope: an owner reads the whole business, an
/// employee only their own sales. The page never filters by person, because a
/// client-side filter would be a claim the policy does not make.
class BillsScreen extends ConsumerStatefulWidget {
  const BillsScreen({super.key});

  @override
  ConsumerState<BillsScreen> createState() => _BillsScreenState();
}

class _BillsScreenState extends ConsumerState<BillsScreen> {
  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _looking = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _scan() async {
    if (_looking) return;
    final String? code = await ref.read(barcodeScannerProvider)(context);
    if (!mounted || code == null || code.trim().isEmpty) return;
    _controller.text = code;
    _controller.selection = TextSelection.collapsed(offset: code.length);
    await _lookup();
  }

  Future<void> _lookup() async {
    if (_looking) return;
    final String raw = _controller.text;
    if (raw.trim().isEmpty) {
      setState(() => _error = 'Enter or scan a bill number.');
      return;
    }
    final String? billNo = parseBillNumberInput(raw);
    if (billNo == null) {
      setState(
        () => _error =
            'Enter a bill number like 261226001, or scan the bill barcode.',
      );
      return;
    }
    String? businessId = ref.read(businessIdProvider);
    if (businessId == null) {
      // A cold route or a test can read this page before the shell has
      // resolved the session. Wait for it rather than reporting no business.
      final session = await ref.read(sessionProvider.future);
      if (!mounted) return;
      businessId = session
          ?.memberOf(ref.read(selectedBusinessProvider))
          ?.businessId;
    }
    if (businessId == null) {
      setState(() => _error = 'Pick a business before opening a bill.');
      return;
    }

    setState(() {
      _looking = true;
      _error = null;
    });
    try {
      final String? saleId = await ref
          .read(tenancyRepositoryProvider)
          .saleIdByBillNumber(businessId: businessId, billNo: billNo);
      if (!mounted) return;
      if (saleId == null) {
        setState(() {
          _looking = false;
          _error = 'No bill found for $billNo in this business.';
        });
        return;
      }
      setState(() => _looking = false);
      context.go(AppPath.bill(saleId), extra: AppPath.salesHistory);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _looking = false;
        _error = readFailureMessage(
          error,
          fallback:
              'Could not look up that bill right now. Check your connection '
              'and try again.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<BillSummary>> history = ref.watch(
      billHistoryProvider,
    );
    final ReportPeriod period = ref.watch(billPeriodProvider);

    return PageScaffold(
      leading: const AppBackButton(label: 'Reports'),
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(billHistoryProvider.future),
      ]),
      filters: <Widget>[
        ChoiceChips<ReportPeriod>(
          values: ReportPeriod.values,
          selected: period,
          labelOf: (ReportPeriod value) => value.label,
          onChoose: (ReportPeriod value) =>
              ref.read(billPeriodProvider.notifier).choose(value),
        ),
      ],
      children: <Widget>[
        AppPanel(
          title: 'Find a bill',
          subtitle: 'Scan or type the bill number printed on the receipt.',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              AppTextField(
                label: 'Scan or enter bill number',
                controller: _controller,
                placeholder: 'e.g. 261226001 or GSB261226001',
                enabled: !_looking,
                error: _error,
                autocorrect: false,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                onChanged: (_) {
                  if (_error != null) setState(() => _error = null);
                },
                onSubmitted: (_) => _lookup(),
              ),
              const SizedBox(height: Space.md),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: <Widget>[
                  ShadButton.outline(
                    height: AppTheme.controlHeight,
                    enabled: !_looking,
                    leading: const Icon(LucideIcons.scanBarcode, size: 15),
                    onPressed: _scan,
                    child: const ButtonLabel('Scan barcode'),
                  ),
                  ShadButton(
                    height: AppTheme.controlHeight,
                    enabled: !_looking,
                    leading: const Icon(LucideIcons.search, size: 15),
                    onPressed: _lookup,
                    child: ButtonLabel(_looking ? 'Checking…' : 'Open bill'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Bills',
          subtitle: 'Newest first.',
          child: AsyncContent<List<BillSummary>>(
            value: history,
            height: 260,
            loading: 'Reading the sales',
            onRetry: () => ref.invalidate(billHistoryProvider),
            builder: (List<BillSummary> bills) {
              if (bills.isEmpty) {
                return EmptyState(
                  title: 'No sales in this window',
                  body: period == ReportPeriod.today
                      ? 'Ring a sale and it will appear here immediately.'
                      : 'Try a longer period, or record a sale first.',
                  icon: LucideIcons.receipt,
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (int i = 0; i < bills.length; i++) ...<Widget>[
                    if (i > 0)
                      const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                    BillHistoryRow(
                      bill: bills[i],
                      onPressed: () => context.go(AppPath.bill(bills[i].id)),
                    ),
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
