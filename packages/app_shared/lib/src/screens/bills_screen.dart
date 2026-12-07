import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../widgets/sales/bill_history_row.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/app_page_route.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/page_scaffold.dart';
import 'bill_screen.dart';

/// Every sale this person is allowed to see, newest first.
///
/// The database decides the scope: an owner reads the whole business, an
/// employee only their own sales. The page never filters by person, because a
/// client-side filter would be a claim the policy does not make.
class BillsScreen extends ConsumerWidget {
  const BillsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<BillSummary>> history = ref.watch(
      billHistoryProvider,
    );
    final ReportPeriod period = ref.watch(billPeriodProvider);

    return PageScaffold(
      leading: const AppBackButton(label: 'Sales'),
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(billHistoryProvider.future),
      ]),
      title: 'Sales history',
      subtitle:
          'Open any sale to see its lines or print the receipt again. '
          'What you can see here follows your place in the business.',
      actions: <Widget>[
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
                      onPressed: () => Navigator.of(context).push(
                        appPageRoute<void>(BillScreen(saleId: bills[i].id)),
                      ),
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
