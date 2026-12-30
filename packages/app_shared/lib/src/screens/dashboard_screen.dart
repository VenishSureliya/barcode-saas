import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../navigation/app_paths.dart';
import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/dashboard/product_search.dart';
import '../widgets/dashboard/sales_activity_feed.dart';
import '../widgets/dashboard/sales_chart.dart';
import '../widgets/ui/app_pressable.dart';
import '../widgets/ui/app_row_button.dart';
import '../widgets/ui/app_surface.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/page_scaffold.dart';

/// The business at a glance: what it took, what is on the shelf, how the
/// revenue moved and who sold what.
///
/// The page is deliberately four things only - a giant total-sales figure with
/// a period dropdown, the current stock value, the revenue chart with Today /
/// Week / Month filters, and the latest sales as tappable activity. Search
/// stays at the top as the direct sell path; searching still takes over the
/// page below it.
///
/// Like the reference this follows, the dashboard sits directly on the paper.
/// Sections are separated by space and typography, not wrapped in cards or
/// bordered boxes; the only surfaces are the controls themselves, a small icon
/// chip and the chart's value tooltip.
class DashboardScreen extends ConsumerStatefulWidget {
  const DashboardScreen({super.key});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  ReportPeriod _salesPeriod = ReportPeriod.today;
  ReportPeriod _revenuePeriod = ReportPeriod.month;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<DashboardData> data = ref.watch(dashboardProvider);

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(dashboardProvider.future),
        () => ref.read(productsProvider.future),
        () => ref.read(stockLevelsProvider.future),
        () => ref.read(outletsProvider.future),
        () => ref.read(customersProvider.future),
        () => ref.read(supplierBalancesProvider.future),
      ]),
      children: <Widget>[
        ProductSearch(
          child: AsyncContent<DashboardData>(
            value: data,
            height: 520,
            loading: 'Reading your sales',
            onRetry: () => ref.invalidate(dashboardProvider),
            builder: (DashboardData dashboard) => _DashboardBody(
              data: dashboard,
              salesPeriod: _salesPeriod,
              revenuePeriod: _revenuePeriod,
              onSalesPeriod: (ReportPeriod period) =>
                  setState(() => _salesPeriod = period),
              onRevenuePeriod: (ReportPeriod period) =>
                  setState(() => _revenuePeriod = period),
            ),
          ),
        ),
        const SizedBox(height: Space.xl),
        Text(
          'All amounts in INR · prices are business-wide, stock is per outlet',
          textAlign: TextAlign.center,
          style: theme.tiny,
        ),
      ],
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({
    required this.data,
    required this.salesPeriod,
    required this.revenuePeriod,
    required this.onSalesPeriod,
    required this.onRevenuePeriod,
  });

  final DashboardData data;
  final ReportPeriod salesPeriod;
  final ReportPeriod revenuePeriod;
  final ValueChanged<ReportPeriod> onSalesPeriod;
  final ValueChanged<ReportPeriod> onRevenuePeriod;

  BusinessSummary get _salesSummary => switch (salesPeriod) {
    ReportPeriod.today => data.today,
    ReportPeriod.week => data.week,
    ReportPeriod.month => data.month,
  };

  List<SalesPoint> get _revenueSeries => switch (revenuePeriod) {
    ReportPeriod.today => data.todaySeries,
    ReportPeriod.week => data.weekSeries,
    ReportPeriod.month => data.monthSeries,
  };

  BusinessSummary get _revenueSummary => switch (revenuePeriod) {
    ReportPeriod.today => data.today,
    ReportPeriod.week => data.week,
    ReportPeriod.month => data.month,
  };

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 1000;
        const double gap = Space.huge;

        final Widget sales = _TotalSalesSection(
          summary: _salesSummary,
          period: salesPeriod,
          onPeriod: onSalesPeriod,
          wide: wide,
        );
        final Widget stock = _StockValueSection(
          summary: data.today,
          wide: wide,
        );
        final Widget chart = _RevenueSection(
          series: _revenueSeries,
          summary: _revenueSummary,
          period: revenuePeriod,
          onPeriod: onRevenuePeriod,
          wide: wide,
          sectionWidth: wide
              ? (constraints.maxWidth - gap) * 8 / 13
              : constraints.maxWidth,
        );
        final Widget activity = _SalesActivitySection(
          activities: data.salesActivity,
        );

        if (wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 3, child: sales),
                  const SizedBox(width: gap),
                  Expanded(flex: 2, child: stock),
                ],
              ),
              const SizedBox(height: Space.huge),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 8, child: chart),
                  const SizedBox(width: gap),
                  Expanded(flex: 5, child: activity),
                ],
              ),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            sales,
            const SizedBox(height: Space.xxl),
            stock,
            const SizedBox(height: Space.xxl),
            chart,
            const SizedBox(height: Space.xxl),
            activity,
          ],
        );
      },
    );
  }
}

/// The giant number the page opens with: total sales for the chosen period.
///
/// When udhaar or supplier balances are known and not zero, a quiet line under
/// the total links to that list in Finance. It is supporting text inside the
/// Total sales section, never a fifth dashboard module; while those reads are
/// loading or failed the line stays hidden rather than showing a fake zero.
class _TotalSalesSection extends ConsumerWidget {
  const _TotalSalesSection({
    required this.summary,
    required this.period,
    required this.onPeriod,
    required this.wide,
  });

  final BusinessSummary summary;
  final ReportPeriod period;
  final ValueChanged<ReportPeriod> onPeriod;
  final bool wide;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool owner = ref.watch(roleProvider) == BusinessRole.owner;
    final AsyncValue<List<Customer>> customers = ref.watch(customersProvider);
    final AsyncValue<List<SupplierBalance>> suppliers = ref.watch(
      supplierBalancesProvider,
    );
    final int? receivables = owner && customers.hasValue
        ? ref.watch(outstandingReceivablesProvider)
        : null;
    final int? payables = owner && suppliers.hasValue
        ? ref.watch(payablesTotalProvider)
        : null;
    final bool showUdhaar = owner && receivables != null && receivables > 0;
    final bool showPayables = owner && payables != null && payables > 0;
    final String periodName = switch (period) {
      ReportPeriod.today => 'today',
      ReportPeriod.week => 'this week',
      ReportPeriod.month => 'this month',
    };
    final String label =
        'Total sales $periodName, ${formatPaise(summary.revenuePaise)}, '
        '${summary.saleCount} ${summary.saleCount == 1 ? 'sale' : 'sales'}, '
        '${formatQty(summary.itemsSold)} items sold';
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget titleRow = Text(
      'Total sales',
      style: theme.eyebrow,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    final Widget periodButton = _PeriodDropdown(
      value: period,
      onChanged: onPeriod,
    );
    final Widget header;
    if (wide) {
      header = Row(
        children: <Widget>[
          Expanded(
            child: Align(alignment: Alignment.centerLeft, child: titleRow),
          ),
          const SizedBox(width: Space.sm),
          periodButton,
        ],
      );
    } else if (largeText) {
      header = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Align(alignment: Alignment.center, child: titleRow),
          const SizedBox(height: Space.xs),
          Align(alignment: Alignment.centerRight, child: periodButton),
        ],
      );
    } else {
      header = SizedBox(
        height: AppTheme.controlHeight,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            titleRow,
            Positioned(right: 0, child: periodButton),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        header,
        SizedBox(height: wide ? Space.lg : Space.md),
        Semantics(
          container: true,
          label: label,
          child: ExcludeSemantics(
            child: Column(
              crossAxisAlignment: wide
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.center,
              children: <Widget>[
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: wide ? Alignment.centerLeft : Alignment.center,
                  child: Text(
                    formatPaise(summary.revenuePaise),
                    maxLines: 1,
                    style: theme.hero.copyWith(
                      fontSize: wide ? 86 : 64,
                      fontWeight: FontWeight.w600,
                      letterSpacing: wide ? -3.8 : -2.8,
                      height: 0.95,
                      color: theme.fg,
                    ),
                  ),
                ),
                const SizedBox(height: Space.md),
                Wrap(
                  alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                  spacing: Space.sm,
                  runSpacing: 2,
                  children: <Widget>[
                    Text(
                      summary.saleCount == 1
                          ? '1 sale'
                          : '${summary.saleCount} sales',
                      style: theme.tiny.copyWith(
                        color: theme.fg,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text('·', style: theme.tiny),
                    Text(
                      '${formatQty(summary.itemsSold)} items sold',
                      style: theme.tiny,
                    ),
                    Text('·', style: theme.tiny),
                    Text(
                      '${formatPaise(summary.profitPaise)} gross profit',
                      style: theme.tiny,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (showUdhaar || showPayables) ...<Widget>[
          const SizedBox(height: Space.md),
          Wrap(
            alignment: wide ? WrapAlignment.start : WrapAlignment.center,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: Space.md,
            runSpacing: 0,
            children: <Widget>[
              if (showUdhaar)
                Wrap(
                  alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.xs,
                  runSpacing: 0,
                  children: <Widget>[
                    Text(
                      'Customers owe you ${formatPaise(receivables)}',
                      style: theme.tiny,
                    ),
                    Text('·', style: theme.tiny),
                    _QuietFinanceLink(
                      label: 'Open',
                      semanticsLabel:
                          'Open customers and udhaar, Customers owe you '
                          '${formatPaise(receivables)}',
                      onTap: () => context.go(
                        AppPath.financeTab('udhaar'),
                        extra: AppPath.dashboard,
                      ),
                    ),
                  ],
                ),
              if (showPayables)
                Wrap(
                  alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.xs,
                  runSpacing: 0,
                  children: <Widget>[
                    Text(
                      'You owe suppliers ${formatPaise(payables)}',
                      style: theme.tiny,
                    ),
                    Text('·', style: theme.tiny),
                    _QuietFinanceLink(
                      label: 'Open',
                      semanticsLabel:
                          'Open suppliers to pay, You owe suppliers '
                          '${formatPaise(payables)}',
                      onTap: () => context.go(
                        AppPath.financeTab('payables'),
                        extra: AppPath.dashboard,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ],
    );
  }
}

/// A quiet blue text link with a full 48 px target and visible focus ring.
class _QuietFinanceLink extends StatelessWidget {
  const _QuietFinanceLink({
    required this.label,
    required this.semanticsLabel,
    required this.onTap,
  });

  final String label;
  final String semanticsLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return AppPressable(
      onTap: onTap,
      label: semanticsLabel,
      excludeSemantics: true,
      builder: (BuildContext context, PressableState state) {
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Center(
            widthFactor: 1,
            child: Text(
              label,
              style: theme.bodyStrong.copyWith(
                color: theme.link,
                decoration: state.hovered
                    ? TextDecoration.underline
                    : TextDecoration.none,
              ),
            ),
          ),
        );
      },
    );
  }
}

/// The compact pill at the corner of the total-sales section.
class _PeriodDropdown extends StatefulWidget {
  const _PeriodDropdown({required this.value, required this.onChanged});

  final ReportPeriod value;
  final ValueChanged<ReportPeriod> onChanged;

  @override
  State<_PeriodDropdown> createState() => _PeriodDropdownState();
}

class _PeriodDropdownState extends State<_PeriodDropdown> {
  final ShadPopoverController _popover = ShadPopoverController();

  @override
  void dispose() {
    _popover.dispose();
    super.dispose();
  }

  void _choose(ReportPeriod period) {
    _popover.hide();
    if (period != widget.value) widget.onChanged(period);
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final bool reduced = Motion.reduced(context);

    return ShadPopover(
      controller: _popover,
      effects: reduced
          ? const <AnimateEffect<dynamic>>[]
          : const <AnimateEffect<dynamic>>[
              FadeEffect(duration: Motion.base, curve: Motion.standard),
            ],
      reverseDuration: Motion.of(context, Motion.fast),
      padding: EdgeInsets.zero,
      decoration: const ShadDecoration(
        canMerge: false,
        border: ShadBorder.none,
        focusedBorder: ShadBorder.none,
        errorBorder: ShadBorder.none,
        secondaryBorder: ShadBorder.none,
        secondaryFocusedBorder: ShadBorder.none,
        secondaryErrorBorder: ShadBorder.none,
        disableSecondaryBorder: true,
        color: Color(0x00000000),
      ),
      shadows: const <BoxShadow>[],
      anchor: const ShadAnchorAuto(
        offset: Offset(0, 4),
        fallback: ShadAnchorAuto(
          offset: Offset(0, -4),
          followerAnchor: Alignment.topRight,
          targetAnchor: Alignment.bottomRight,
        ),
      ),
      popover: (BuildContext context) => SizedBox(
        width: 168,
        child: AppSurface(
          color: scheme.background,
          padding: const EdgeInsets.all(Space.xs),
          radius: AppTheme.radius,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final ReportPeriod period in ReportPeriod.values)
                AppRowButton(
                  onPressed: () => _choose(period),
                  selected: period == widget.value,
                  label: '${period.shortLabel} period',
                  excludeSemantics: true,
                  hoverColor: scheme.border,
                  selectedColor: theme.wash,
                  minHeight: 44,
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(period.shortLabel, style: theme.body),
                      ),
                      if (period == widget.value)
                        Icon(LucideIcons.check, size: 16, color: theme.link),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      child: AppPressable(
        onTap: _popover.toggle,
        label: 'Total sales period, ${widget.value.shortLabel}',
        value: widget.value.label,
        excludeSemantics: true,
        builder: (BuildContext context, PressableState state) {
          return SizedBox(
            height: AppTheme.controlHeight,
            child: Center(
              child: AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.standard,
                height: 38,
                padding: const EdgeInsets.only(left: Space.md, right: Space.sm),
                decoration: ShapeDecoration(
                  color: state.hovered ? scheme.card : scheme.background,
                  shape: AppTheme.squircle(
                    radius: BorderRadius.circular(999),
                    color: state.focused ? scheme.ring : scheme.border,
                    width: state.focused ? 2 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      widget.value.shortLabel,
                      style: theme.body.copyWith(
                        fontWeight: FontWeight.w500,
                        fontSize: 13.5,
                      ),
                    ),
                    const SizedBox(width: Space.xs),
                    Icon(
                      LucideIcons.chevronDown,
                      size: 15,
                      color: scheme.mutedForeground,
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// The second headline figure: what is on the shelf at cost right now.
class _StockValueSection extends StatelessWidget {
  const _StockValueSection({required this.summary, required this.wide});

  final BusinessSummary summary;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String products = summary.productCount == 1
        ? '1 active product'
        : '${summary.productCount} active products';
    final String outlets = summary.outletCount == 1
        ? '1 outlet'
        : '${summary.outletCount} outlets';
    final String memo = 'At cost · $products · $outlets';

    return Semantics(
      container: true,
      label:
          'Current stock value, ${formatPaise(summary.stockValuePaise)}, $memo',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(
              height: wide ? AppTheme.controlHeight : null,
              child: Align(
                alignment: wide ? Alignment.centerLeft : Alignment.center,
                child: Text(
                  'Current stock value',
                  style: theme.eyebrow,
                  maxLines: 2,
                ),
              ),
            ),
            const SizedBox(height: Space.lg),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: wide ? Alignment.centerLeft : Alignment.center,
              child: Text(
                formatPaise(summary.stockValuePaise),
                maxLines: 1,
                style: theme.metric.copyWith(
                  fontSize: wide ? 46 : 38,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -1.6,
                  height: 1,
                ),
              ),
            ),
            const SizedBox(height: Space.sm),
            Text(
              memo,
              textAlign: wide ? TextAlign.start : TextAlign.center,
              style: theme.tiny,
            ),
          ],
        ),
      ),
    );
  }
}

/// Revenue over the selected period, with its own Today / Week / Month tabs.
class _RevenueSection extends StatelessWidget {
  const _RevenueSection({
    required this.series,
    required this.summary,
    required this.period,
    required this.onPeriod,
    required this.wide,
    required this.sectionWidth,
  });

  final List<SalesPoint> series;
  final BusinessSummary summary;
  final ReportPeriod period;
  final ValueChanged<ReportPeriod> onPeriod;
  final bool wide;

  /// Used only to choose the compact vs side-by-side header.
  final double sectionWidth;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool inlineTabs = wide && sectionWidth >= 620;
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget title = Semantics(
      header: true,
      child: Text('Revenue', style: theme.cardTitle),
    );
    final Widget total = Text(
      '${formatPaise(summary.revenuePaise)} · '
      '${summary.saleCount == 1 ? '1 sale' : '${summary.saleCount} sales'}',
      maxLines: largeText ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.end,
      style: theme.tiny,
    );
    final Widget header;
    if (largeText) {
      header = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          title,
          const SizedBox(height: Space.xs),
          total,
        ],
      );
    } else {
      header = Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: <Widget>[
          title,
          const SizedBox(width: Space.sm),
          Expanded(child: total),
        ],
      );
    }

    final Widget tabs = ChoiceChips<ReportPeriod>(
      values: ReportPeriod.values,
      selected: period,
      labelOf: (ReportPeriod value) => value.shortLabel,
      onChoose: onPeriod,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (inlineTabs)
          Row(
            children: <Widget>[
              Expanded(child: header),
              const SizedBox(width: Space.md),
              SizedBox(width: 260, child: tabs),
            ],
          )
        else ...<Widget>[header, const SizedBox(height: Space.md), tabs],
        SizedBox(height: wide ? Space.lg : Space.md),
        SalesChart(
          points: series,
          period: period,
          plotHeight: wide ? 240 : 196,
        ),
      ],
    );
  }
}

/// Latest sales and cancellations: the dashboard's tappable activity list.
class _SalesActivitySection extends StatelessWidget {
  const _SalesActivitySection({required this.activities});

  final List<SaleActivity> activities;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text('Sales activity', style: theme.cardTitle),
        ),
        const SizedBox(height: Space.xs),
        Text('Latest sales and cancellations, newest first', style: theme.tiny),
        const SizedBox(height: Space.md),
        SalesActivityFeed(activities: activities.take(6).toList()),
      ],
    );
  }
}
