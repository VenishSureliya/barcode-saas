import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../tenancy/tenancy_repository.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui/app_panel.dart';
import '../../widgets/ui/button_label.dart';
import '../../widgets/ui/choice_chips.dart';
import '../../widgets/ui/page_scaffold.dart';
import '../../widgets/ui/stat_tile.dart';
import '../../widgets/ui/wrapping_button.dart';
import 'expenses_tab.dart';
import 'payables_tab.dart';
import 'udhaar_tab.dart';

/// The sections of Money. An owner sees all five; an employee sees only their
/// own expenses and Reports, so owner-only khatas and supplier bills never
/// become dead links.
enum FinanceTab {
  overview('Overview'),
  udhaar('Customers'),
  payables('Suppliers'),
  expenses('Expenses'),
  reports('Reports');

  const FinanceTab(this.label);

  final String label;

  /// Reads the `?tab=` value used by links from Reports and the dashboard.
  /// Unknown values fall back to the first tab rather than an error page.
  static FinanceTab? parse(Object? raw) {
    final String value = '${raw ?? ''}'.trim().toLowerCase();
    return switch (value) {
      'overview' => FinanceTab.overview,
      'udhaar' || 'customers' || 'khata' => FinanceTab.udhaar,
      'payables' || 'to-pay' || 'to_pay' || 'suppliers' => FinanceTab.payables,
      'expenses' || 'my-expenses' || 'my_expenses' => FinanceTab.expenses,
      _ => null,
    };
  }
}

/// The shop's money page: what was earned, who owes you, whom you owe and what
/// was spent. It is the top-level Money destination; Reports is one of its
/// tabs and opens its own full page at `/reports`.
class FinanceScreen extends ConsumerStatefulWidget {
  const FinanceScreen({this.initialTab, this.opener, super.key});

  /// The `?tab=` value when the page was opened from a link or a dashboard
  /// prompt. Null opens Overview for an owner and My expenses for an employee.
  final String? initialTab;

  /// The address of the page that opened Money, kept for callers that pass a
  /// return hint. Money is a top-level destination, so it no longer draws a
  /// Back control of its own.
  final String? opener;

  @override
  ConsumerState<FinanceScreen> createState() => _FinanceScreenState();
}

class _FinanceScreenState extends ConsumerState<FinanceScreen> {
  FinanceTab? _chosen;

  @override
  void initState() {
    super.initState();
    _chosen = FinanceTab.parse(widget.initialTab);
  }

  @override
  void didUpdateWidget(covariant FinanceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialTab != widget.initialTab) {
      _chosen = FinanceTab.parse(widget.initialTab);
    }
  }

  void _choose(FinanceTab tab) {
    if (tab == FinanceTab.reports) {
      final GoRouter? router = GoRouter.maybeOf(context);
      router?.go(AppPath.reports, extra: AppPath.finance);
      return;
    }
    if (_chosen == tab) return;
    setState(() => _chosen = tab);
  }

  @override
  Widget build(BuildContext context) {
    final bool owner = ref.watch(roleProvider) == BusinessRole.owner;
    final List<FinanceTab> tabs = owner
        ? FinanceTab.values
        : const <FinanceTab>[FinanceTab.expenses, FinanceTab.reports];
    FinanceTab active = owner ? (_chosen ?? FinanceTab.overview) : tabs.first;
    if (!tabs.contains(active) || active == FinanceTab.reports) {
      active = tabs.first;
    }

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(expensesProvider.future),
        if (owner) ...<PageRead>[
          () => ref.read(dashboardProvider.future),
          () => ref.read(customersProvider.future),
          () => ref.read(supplierBalancesProvider.future),
          () => ref.read(purchaseBalancesProvider.future),
        ],
      ]),
      filters: <Widget>[
        _FinanceTabStrip(
          tabs: tabs,
          active: active,
          owner: owner,
          onChoose: _choose,
        ),
      ],
      children: <Widget>[
        switch (active) {
          FinanceTab.overview => _OverviewTab(onOpenTab: _choose),
          FinanceTab.udhaar => const UdhaarTab(),
          FinanceTab.payables => const PayablesTab(),
          FinanceTab.expenses => const ExpensesTab(),
          FinanceTab.reports => const SizedBox.shrink(),
        },
      ],
    );
  }
}

/// The section tabs. ChoiceChips sits inside a loose Wrap so five words wrap
/// onto a second line on a small phone or at 200 % text instead of squeezing
/// each pill into a single word.
class _FinanceTabStrip extends StatelessWidget {
  const _FinanceTabStrip({
    required this.tabs,
    required this.active,
    required this.owner,
    required this.onChoose,
  });

  final List<FinanceTab> tabs;
  final FinanceTab active;
  final bool owner;
  final ValueChanged<FinanceTab> onChoose;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Money sections',
      explicitChildNodes: true,
      child: Wrap(
        alignment: WrapAlignment.start,
        children: <Widget>[
          ChoiceChips<FinanceTab>(
            values: tabs,
            selected: active,
            labelOf: (FinanceTab tab) => !owner && tab == FinanceTab.expenses
                ? 'My expenses'
                : tab.label,
            onChoose: onChoose,
          ),
        ],
      ),
    );
  }
}

/// The owner's plain-language period summary.
///
/// Revenue and gross profit come from the dashboard summary for the selected
/// period; expenses are the approved shop expenses dated inside the same
/// window; net profit is gross profit minus those expenses. Every figure
/// shows a dash while its read is still loading and never a made-up zero.
class _OverviewTab extends ConsumerWidget {
  const _OverviewTab({required this.onOpenTab});

  final ValueChanged<FinanceTab> onOpenTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ReportPeriod period = ref.watch(reportPeriodProvider);
    final AsyncValue<DashboardData> dashboard = ref.watch(dashboardProvider);
    final AsyncValue<List<Expense>> expenses = ref.watch(expensesProvider);

    final DashboardData? dashboardData = dashboard.hasValue
        ? dashboard.value
        : null;
    final BusinessSummary? summary = dashboardData == null
        ? null
        : switch (period) {
            ReportPeriod.today => dashboardData.today,
            ReportPeriod.week => dashboardData.week,
            ReportPeriod.month => dashboardData.month,
          };
    final List<Expense>? approvedList = expenses.hasValue
        ? (expenses.value ?? const <Expense>[])
              .where(
                (Expense expense) =>
                    expense.status == ExpenseStatus.approved &&
                    _fallsIn(expense.incurredOn, period),
              )
              .toList()
        : null;
    final int? approvedPaise = approvedList?.fold<int>(
      0,
      (int sum, Expense expense) => sum + expense.amountPaise,
    );
    final int? grossProfit = summary?.profitPaise;
    final int? netProfit = grossProfit != null && approvedPaise != null
        ? grossProfit - approvedPaise
        : null;
    final bool loss = netProfit != null && netProfit < 0;

    final bool salesError = dashboard.hasError;
    final bool expensesError = expenses.hasError;
    final String? readError = salesError
        ? readFailureMessage(dashboard.error!)
        : expensesError
        ? readFailureMessage(expenses.error!)
        : null;

    final String salesPendingMemo = salesError
        ? 'Could not read sales'
        : 'Reading sales…';
    final String expensesPendingMemo = expensesError
        ? 'Could not read expenses'
        : 'Reading expenses…';

    final Widget revenueTile = StatTile(
      label: 'Revenue',
      value: summary == null ? '—' : formatPaise(summary.revenuePaise),
      memo: summary == null
          ? salesPendingMemo
          : '${summary.saleCount == 1 ? '1 sale' : '${summary.saleCount} sales'} '
                '${period.label.toLowerCase()}',
      lead: true,
    );
    final Widget grossTile = StatTile(
      label: 'Gross profit',
      value: grossProfit == null ? '—' : formatPaise(grossProfit),
      memo: grossProfit == null
          ? salesPendingMemo
          : 'Revenue minus cost of goods',
    );
    final Widget expensesTile = StatTile(
      label: 'Expenses',
      value: approvedPaise == null ? '—' : formatPaise(approvedPaise),
      memo: approvedPaise == null
          ? expensesPendingMemo
          : approvedList == null || approvedList.isEmpty
          ? 'No approved expenses ${period.label.toLowerCase()}'
          : '${approvedList.length == 1 ? '1 approved expense' : '${approvedList.length} approved expenses'} '
                '${period.label.toLowerCase()}',
    );
    final Widget netTile = StatTile(
      label: loss ? 'Loss' : 'Net profit',
      value: netProfit == null ? '—' : formatPaise(netProfit),
      memo: netProfit == null
          ? (salesError || expensesError
                ? 'Needs both sales and expenses'
                : 'Reading the period…')
          : loss
          ? 'Expenses are more than gross profit'
          : 'Gross profit minus expenses',
      alert: loss,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text('Money home', style: theme.cardTitle),
        ),
        const SizedBox(height: Space.xs),
        Text(
          'Sales, expenses, customer udhaar and supplier bills all live in '
          'Money. Start with a quick action below.',
          style: theme.tiny,
        ),
        const SizedBox(height: Space.lg),
        _QuickActionsPanel(onOpenTab: onOpenTab),
        const SizedBox(height: Space.lg),
        FilterGroup(
          label: 'Period',
          child: Wrap(
            alignment: WrapAlignment.start,
            children: <Widget>[
              ChoiceChips<ReportPeriod>(
                values: ReportPeriod.values,
                selected: period,
                labelOf: (ReportPeriod value) => value.shortLabel,
                onChoose: (ReportPeriod value) =>
                    ref.read(reportPeriodProvider.notifier).choose(value),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        if (readError != null) ...<Widget>[
          _LoadErrorNotice(
            message: readError,
            onRetry: () {
              if (salesError) ref.invalidate(dashboardProvider);
              if (expensesError) ref.invalidate(expensesProvider);
            },
          ),
          const SizedBox(height: Space.lg),
        ],
        StatStrip(
          tiles: <Widget>[revenueTile, grossTile, expensesTile, netTile],
        ),
        const SizedBox(height: Space.xl),
        _MoneyOwedPanel(onOpenTab: onOpenTab),
        const SizedBox(height: Space.md),
        Text(
          'Net profit is gross profit minus approved shop expenses in the '
          'same period. Udhaar and supplier balances are today’s totals.',
          style: theme.tiny,
        ),
      ],
    );
  }

  /// Whether a date-only expense falls inside the selected report window.
  static bool _fallsIn(DateTime day, ReportPeriod period) {
    final ({DateTime since, DateTime until}) range = period.range;
    final DateTime date = DateTime(day.year, day.month, day.day);
    return !date.isBefore(range.since) && date.isBefore(range.until);
  }
}

/// The owner's shortest path to every money action: add an expense, customer
/// or supplier, or jump straight to a Money section. Every control is a
/// labelled 48 px button; no icon-only shortcuts.
class _QuickActionsPanel extends ConsumerWidget {
  const _QuickActionsPanel({required this.onOpenTab});

  final ValueChanged<FinanceTab> onOpenTab;

  void _openExpense(BuildContext context) {
    final GoRouter? router = GoRouter.maybeOf(context);
    router?.go(AppPath.newExpense, extra: AppPath.financeTab('expenses'));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AppPanel(
      title: 'Quick actions',
      subtitle: 'Add a money record or open a Money section.',
      child: Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: <Widget>[
          WrappingButton(
            label: 'Add expense',
            variant: AppButtonVariant.primary,
            leading: const Icon(LucideIcons.plus, size: 16),
            onPressed: () => _openExpense(context),
          ),
          WrappingButton(
            label: 'Add customer',
            variant: AppButtonVariant.outline,
            leading: const Icon(LucideIcons.userPlus, size: 16),
            onPressed: () async {
              await showAddCustomerDialog(context, ref);
            },
          ),
          WrappingButton(
            label: 'Add supplier',
            variant: AppButtonVariant.outline,
            leading: const Icon(LucideIcons.plus, size: 16),
            onPressed: () => showAddSupplierDialog(context),
          ),
          WrappingButton(
            label: 'Customers & udhaar',
            variant: AppButtonVariant.outline,
            leading: const Icon(LucideIcons.handCoins, size: 16),
            onPressed: () => onOpenTab(FinanceTab.udhaar),
          ),
          WrappingButton(
            label: 'Suppliers to pay',
            variant: AppButtonVariant.outline,
            leading: const Icon(LucideIcons.receiptText, size: 16),
            onPressed: () => onOpenTab(FinanceTab.payables),
          ),
          WrappingButton(
            label: 'Reports',
            variant: AppButtonVariant.outline,
            leading: const Icon(LucideIcons.chartColumn, size: 16),
            onPressed: () => onOpenTab(FinanceTab.reports),
          ),
        ],
      ),
    );
  }
}

/// What customers owe and what the shop owes suppliers, each with its own
/// loading and retry state so one slow read never hides the other.
class _MoneyOwedPanel extends ConsumerWidget {
  const _MoneyOwedPanel({required this.onOpenTab});

  final ValueChanged<FinanceTab> onOpenTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Customer>> customers = ref.watch(customersProvider);
    final AsyncValue<List<SupplierBalance>> suppliers = ref.watch(
      supplierBalancesProvider,
    );

    final Widget udhaar;
    if (customers.hasValue) {
      final List<Customer> all = customers.value ?? const <Customer>[];
      final int open = all.where((Customer c) => c.hasOutstanding).length;
      udhaar = _OwedFigure(
        label: 'Customers owe you',
        paise: ref.watch(outstandingReceivablesProvider),
        memo: open == 0
            ? 'All khatas are clear'
            : open == 1
            ? '1 customer has a balance'
            : '$open customers have a balance',
        actionLabel: 'Open customers',
        icon: LucideIcons.handCoins,
        onPressed: () => onOpenTab(FinanceTab.udhaar),
      );
    } else if (customers.hasError) {
      udhaar = _OwedError(
        label: 'Customers owe you',
        message: readFailureMessage(customers.error!),
        onRetry: () => ref.invalidate(customersProvider),
      );
    } else {
      udhaar = _OwedFigure(
        label: 'Customers owe you',
        paise: 0,
        amountOverride: '—',
        memo: 'Reading udhaar…',
        actionLabel: 'Open customers',
        icon: LucideIcons.handCoins,
        onPressed: () => onOpenTab(FinanceTab.udhaar),
      );
    }

    final Widget payables;
    if (suppliers.hasValue) {
      final List<SupplierBalance> all =
          suppliers.value ?? const <SupplierBalance>[];
      final int open = all
          .where((SupplierBalance s) => s.hasOutstanding)
          .length;
      payables = _OwedFigure(
        label: 'You owe suppliers',
        paise: ref.watch(payablesTotalProvider),
        memo: open == 0
            ? 'Nothing to pay right now'
            : open == 1
            ? '1 supplier to pay'
            : '$open suppliers to pay',
        actionLabel: 'Open suppliers',
        icon: LucideIcons.receiptText,
        onPressed: () => onOpenTab(FinanceTab.payables),
      );
    } else if (suppliers.hasError) {
      payables = _OwedError(
        label: 'You owe suppliers',
        message: readFailureMessage(suppliers.error!),
        onRetry: () => ref.invalidate(supplierBalancesProvider),
      );
    } else {
      payables = _OwedFigure(
        label: 'You owe suppliers',
        paise: 0,
        amountOverride: '—',
        memo: 'Reading supplier bills…',
        actionLabel: 'Open suppliers',
        icon: LucideIcons.receiptText,
        onPressed: () => onOpenTab(FinanceTab.payables),
      );
    }

    return AppPanel(
      title: 'Money owed',
      subtitle: 'What customers still owe you, and what you still need to pay suppliers.',
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool largeText =
              MediaQuery.textScalerOf(context).scale(14) > 19;
          if (largeText || constraints.maxWidth < 560) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                udhaar,
                const SizedBox(height: Space.lg),
                Container(
                  height: 1,
                  color: ShadTheme.of(context).colorScheme.border,
                ),
                const SizedBox(height: Space.lg),
                payables,
              ],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: udhaar),
              const SizedBox(width: Space.xl),
              Expanded(child: payables),
            ],
          );
        },
      ),
    );
  }
}

class _OwedFigure extends StatelessWidget {
  const _OwedFigure({
    required this.label,
    required this.paise,
    required this.memo,
    required this.actionLabel,
    required this.icon,
    required this.onPressed,
    this.amountOverride,
  });

  final String label;
  final int paise;
  final String memo;
  final String actionLabel;
  final IconData icon;
  final VoidCallback onPressed;

  /// `—` while the read is still loading, so a zero is never invented.
  final String? amountOverride;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String amount = amountOverride ?? formatPaise(paise);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          container: true,
          label: '$label, $amount, $memo',
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(label, style: theme.eyebrow),
                const SizedBox(height: Space.sm),
                Text(
                  amount,
                  softWrap: true,
                  style: theme.metric.copyWith(
                    fontSize: 30,
                    fontWeight: FontWeight.w600,
                    letterSpacing: -1.1,
                    height: 1,
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(memo, style: theme.tiny),
              ],
            ),
          ),
        ),
        const SizedBox(height: Space.md),
        ShadButton.outline(
          height: AppTheme.controlHeight,
          leading: Icon(icon, size: 15),
          onPressed: onPressed,
          child: ButtonLabel(actionLabel),
        ),
      ],
    );
  }
}

class _OwedError extends StatelessWidget {
  const _OwedError({
    required this.label,
    required this.message,
    required this.onRetry,
  });

  final String label;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: theme.eyebrow),
        const SizedBox(height: Space.sm),
        _LoadErrorNotice(message: message, onRetry: onRetry),
      ],
    );
  }
}

/// A friendly retry line for one of the overview's own reads. The raw error is
/// never printed; [readFailureMessage] turns it into a sentence a shopkeeper
/// can act on.
class _LoadErrorNotice extends StatelessWidget {
  const _LoadErrorNotice({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final Widget text = Semantics(
      liveRegion: true,
      child: Text(message, style: theme.body.copyWith(color: theme.dangerText)),
    );
    final Widget retry = ShadButton.outline(
      height: AppTheme.controlHeight,
      onPressed: onRetry,
      child: const ButtonLabel('Try again'),
    );
    if (largeText) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          text,
          const SizedBox(height: Space.sm),
          retry,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(child: text),
        const SizedBox(width: Space.md),
        retry,
      ],
    );
  }
}

/// Opens Money from a link, preserving the opener hint for callers that still
/// pass one. Money is a top-level destination, so the default opener is the
/// dashboard.
void openFinance(BuildContext context, {String? tab, String? from}) {
  final String target = tab == null ? AppPath.finance : AppPath.financeTab(tab);
  context.go(target, extra: from ?? AppPath.dashboard);
}
