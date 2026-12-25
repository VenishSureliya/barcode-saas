import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/dashboard/product_search.dart';
import '../widgets/dashboard/sales_activity_feed.dart';
import '../widgets/dashboard/sales_chart.dart';
import '../widgets/ui/app_panel.dart';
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
        final double gap = wide ? Space.xl : Space.lg;

        final Widget sales = _TotalSalesCard(
          summary: _salesSummary,
          period: salesPeriod,
          onPeriod: onSalesPeriod,
          wide: wide,
        );
        final Widget stock = _StockValueCard(summary: data.today, wide: wide);
        final Widget chart = _RevenueCard(
          series: _revenueSeries,
          summary: _revenueSummary,
          period: revenuePeriod,
          onPeriod: onRevenuePeriod,
          wide: wide,
          cardWidth: wide ? (constraints.maxWidth * 8 / 13) - gap / 2 : 0,
        );
        final Widget activity = _SalesActivityCard(
          activities: data.salesActivity,
        );

        if (wide) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Expanded(flex: 3, child: sales),
                    SizedBox(width: gap),
                    Expanded(flex: 2, child: stock),
                  ],
                ),
              ),
              SizedBox(height: gap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(flex: 8, child: chart),
                  SizedBox(width: gap),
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
            SizedBox(height: gap),
            stock,
            SizedBox(height: gap),
            chart,
            SizedBox(height: gap),
            activity,
          ],
        );
      },
    );
  }
}

/// The giant number the page opens with: total sales for the chosen period.
class _TotalSalesCard extends StatelessWidget {
  const _TotalSalesCard({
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
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
    final String periodName = switch (period) {
      ReportPeriod.today => 'today',
      ReportPeriod.week => 'this week',
      ReportPeriod.month => 'this month',
    };
    final String label =
        'Total sales $periodName, ${formatPaise(summary.revenuePaise)}, '
        '${summary.saleCount} ${summary.saleCount == 1 ? 'sale' : 'sales'}, '
        '${formatQty(summary.itemsSold)} items sold';

    return AppSurface(
      padding: EdgeInsets.fromLTRB(
        wide ? Space.xl : Space.lg + 2,
        Space.lg,
        wide ? Space.xl : Space.lg + 2,
        wide ? Space.xl : Space.lg + 2,
      ),
      radius: BorderRadius.circular(AppTheme.panelCorner),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Row(
                  children: <Widget>[
                    Container(
                      width: 24,
                      height: 3,
                      decoration: ShapeDecoration(
                        color: scheme.primary,
                        shape: const RoundedSuperellipseBorder(
                          borderRadius: BorderRadius.all(Radius.circular(2)),
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Flexible(
                      child: Text(
                        'Total sales',
                        style: theme.eyebrow,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              _PeriodDropdown(value: period, onChanged: onPeriod),
            ],
          ),
          SizedBox(height: wide ? Space.lg : Space.md),
          Semantics(
            container: true,
            label: label,
            child: ExcludeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatPaise(summary.revenuePaise),
                      maxLines: 1,
                      style: theme.hero.copyWith(
                        fontSize: wide ? 78 : 58,
                        fontWeight: FontWeight.w500,
                        letterSpacing: wide ? -3.2 : -2.4,
                        height: 0.98,
                        color: theme.fg,
                      ),
                    ),
                  ),
                  const SizedBox(height: Space.md),
                  Wrap(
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
        ],
      ),
    );
  }
}

/// The compact pill at the corner of the total-sales card.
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
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: Space.md),
                decoration: ShapeDecoration(
                  color: state.hovered ? scheme.accent : scheme.card,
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
class _StockValueCard extends StatelessWidget {
  const _StockValueCard({required this.summary, required this.wide});

  final BusinessSummary summary;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final ShadColorScheme scheme = theme.colorScheme;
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
        child: AppSurface(
          padding: const EdgeInsets.all(Space.lg + 2),
          radius: BorderRadius.circular(AppTheme.panelCorner),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Row(
                      children: <Widget>[
                        Container(
                          width: 24,
                          height: 3,
                          decoration: ShapeDecoration(
                            color: scheme.border,
                            shape: const RoundedSuperellipseBorder(
                              borderRadius: BorderRadius.all(
                                Radius.circular(2),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: Space.sm),
                        Flexible(
                          child: Text(
                            'Current stock value',
                            style: theme.eyebrow,
                            maxLines: 2,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.sm),
                  AppSurface(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    color: theme.wash,
                    borderColor: const Color(0x00000000),
                    radius: BorderRadius.circular(AppTheme.corner),
                    child: Icon(
                      LucideIcons.packageCheck,
                      size: 19,
                      color: theme.link,
                    ),
                  ),
                ],
              ),
              SizedBox(height: wide ? Space.xl : Space.lg),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatPaise(summary.stockValuePaise),
                  maxLines: 1,
                  style: theme.metric.copyWith(
                    fontSize: wide ? 44 : 38,
                    fontWeight: FontWeight.w500,
                    letterSpacing: -1.4,
                    height: 1,
                  ),
                ),
              ),
              const SizedBox(height: Space.sm),
              Text(memo, style: theme.tiny),
            ],
          ),
        ),
      ),
    );
  }
}

/// Revenue over the selected period, with its own Today / Week / Month tabs.
class _RevenueCard extends StatelessWidget {
  const _RevenueCard({
    required this.series,
    required this.summary,
    required this.period,
    required this.onPeriod,
    required this.wide,
    required this.cardWidth,
  });

  final List<SalesPoint> series;
  final BusinessSummary summary;
  final ReportPeriod period;
  final ValueChanged<ReportPeriod> onPeriod;
  final bool wide;

  /// Used only to choose the compact vs side-by-side header; zero on a phone.
  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool inlineTabs = wide && cardWidth >= 620;

    final Widget header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Semantics(header: true, child: Text('Revenue', style: theme.cardTitle)),
        const SizedBox(height: Space.xs),
        Text(
          '${formatPaise(summary.revenuePaise)} · '
          '${summary.saleCount == 1 ? '1 sale' : '${summary.saleCount} sales'}',
          style: theme.tiny,
        ),
      ],
    );

    final Widget tabs = ChoiceChips<ReportPeriod>(
      values: ReportPeriod.values,
      selected: period,
      labelOf: (ReportPeriod value) => value.shortLabel,
      onChoose: onPeriod,
    );

    return AppSurface(
      padding: EdgeInsets.all(wide ? Space.xl : Space.lg + 2),
      radius: BorderRadius.circular(AppTheme.panelCorner),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (inlineTabs)
            Row(
              children: <Widget>[
                Expanded(child: header),
                const SizedBox(width: Space.md),
                SizedBox(width: 300, child: tabs),
              ],
            )
          else ...<Widget>[header, const SizedBox(height: Space.md), tabs],
          SizedBox(height: wide ? Space.lg : Space.md),
          SalesChart(
            points: series,
            period: period,
            plotHeight: wide ? 220 : 176,
          ),
        ],
      ),
    );
  }
}

/// Who sold what: the latest sales as a tappable list.
class _SalesActivityCard extends StatelessWidget {
  const _SalesActivityCard({required this.activities});

  final List<SaleActivity> activities;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool wide = MediaQuery.sizeOf(context).width >= 1000;

    return AppPanel(
      title: 'Sales activity',
      subtitle: 'Who sold what, newest first',
      padding: EdgeInsets.all(wide ? Space.xl : Space.lg + 2),
      trailing: activities.isEmpty
          ? null
          : Text(
              activities.length == 1
                  ? 'Latest sale'
                  : 'Latest ${activities.length}',
              style: theme.eyebrow,
            ),
      child: SalesActivityFeed(activities: activities.take(6).toList()),
    );
  }
}
