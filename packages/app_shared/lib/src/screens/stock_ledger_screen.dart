import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../widgets/inventory/stock_ledger_list.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/page_scaffold.dart';

/// Which way the stock went, as a filter over the ledger.
enum LedgerDirection {
  both('Both'),
  incoming('In'),
  outgoing('Out');

  const LedgerDirection(this.label);

  final String label;

  bool accepts(StockLedgerEntry entry) => switch (this) {
    LedgerDirection.both => true,
    LedgerDirection.incoming => entry.isIn,
    LedgerDirection.outgoing => !entry.isIn,
  };
}

/// Everything that moved, for the whole business, in one place.
///
/// The product page answers "where did this count come from"; this page answers
/// "what happened in the shop". It is grouped by day and filterable by
/// direction and outlet, because those are the three questions a ledger is
/// opened with: when, which way, and where.
class StockLedgerScreen extends ConsumerStatefulWidget {
  const StockLedgerScreen({super.key});

  @override
  ConsumerState<StockLedgerScreen> createState() => _StockLedgerScreenState();
}

class _StockLedgerScreenState extends ConsumerState<StockLedgerScreen> {
  LedgerDirection _direction = LedgerDirection.both;
  String? _outletId;

  void _clearFilters() {
    setState(() {
      _direction = LedgerDirection.both;
      _outletId = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<StockLedgerEntry>> ledger = ref.watch(
      stockLedgerProvider,
    );
    final ReportPeriod period = ref.watch(ledgerPeriodProvider);
    final List<StockLedgerEntry> entries =
        ledger.value ?? const <StockLedgerEntry>[];

    // The outlet filter offers only the shops that actually appear in this
    // window, so choosing one can never land on an empty list. A filter for a
    // shop that has since left the window falls back to "all" for this frame
    // rather than being written back into state during build.
    final Map<String, String> outlets = <String, String>{
      for (final StockLedgerEntry entry in entries)
        entry.outletId: entry.outletName,
    };
    final String? outletFilter =
        _outletId != null && outlets.containsKey(_outletId) ? _outletId : null;

    final List<StockLedgerEntry> shown = entries
        .where(_direction.accepts)
        .where(
          (StockLedgerEntry entry) =>
              outletFilter == null || entry.outletId == outletFilter,
        )
        .toList();

    return PageScaffold(
      leading: const AppBackButton(label: 'Reports'),
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(stockLedgerProvider.future),
      ]),
      filters: <Widget>[
        FilterGroup(
          label: 'Period',
          child: ChoiceChips<ReportPeriod>(
            values: ReportPeriod.values,
            selected: period,
            labelOf: (ReportPeriod value) => value.label,
            onChoose: (ReportPeriod value) =>
                ref.read(ledgerPeriodProvider.notifier).choose(value),
          ),
        ),
        FilterGroup(
          label: 'Direction',
          child: ChoiceChips<LedgerDirection>(
            values: LedgerDirection.values,
            selected: _direction,
            labelOf: (LedgerDirection value) => value.label,
            onChoose: (LedgerDirection value) =>
                setState(() => _direction = value),
          ),
        ),
        if (outlets.length > 1)
          FilterGroup(
            label: 'Outlet',
            child: ChoiceChips<String>(
              values: <String>['', ...outlets.keys],
              selected: outletFilter ?? '',
              labelOf: (String id) => id.isEmpty ? 'All outlets' : outlets[id]!,
              onChoose: (String id) =>
                  setState(() => _outletId = id.isEmpty ? null : id),
            ),
          ),
      ],
      children: <Widget>[
        AsyncContent<List<StockLedgerEntry>>(
          value: ledger,
          height: 320,
          loading: 'Reading the ledger',
          onRetry: () => ref.invalidate(stockLedgerProvider),
          builder: (List<StockLedgerEntry> all) {
            if (all.isEmpty) {
              return EmptyState(
                title: 'Nothing moved in ${period.label.toLowerCase()}',
                body:
                    'A sale, a delivery or an adjustment will appear here as '
                    'soon as it is recorded.',
                icon: LucideIcons.clipboardList,
              );
            }
            if (shown.isEmpty) {
              return EmptyState(
                title: 'No movements match these filters',
                body: 'Clear the direction or outlet filter to see the rest.',
                icon: LucideIcons.filterX,
                action: ShadButton.outline(
                  height: 48,
                  leading: const Icon(LucideIcons.x, size: 15),
                  onPressed: _clearFilters,
                  child: const ButtonLabel('Clear filters'),
                ),
              );
            }
            final List<StockLedgerDay> days = groupLedgerByDay(shown);
            return Column(
              children: <Widget>[
                for (final StockLedgerDay day in days)
                  LedgerDayGroup(day: day, today: DateTime.now()),
              ],
            );
          },
        ),
      ],
    );
  }
}
