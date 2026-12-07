import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../auth/session.dart';
import '../greeting.dart';
import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/dashboard/activity_feed.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/dashboard/restock_list.dart';
import '../widgets/dashboard/sales_chart.dart';
import '../widgets/inventory/product_detail_page.dart';
import '../widgets/ui/app_page_route.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_pressable.dart';
import '../widgets/ui/app_surface.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/data_table.dart';
import '../widgets/ui/loading_trace.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/stat_tile.dart';
import 'restock_screen.dart';

/// The business at a glance: what is on the shelf, what it took, what it made,
/// where it sold, and what is running out.
///
/// The page opens with the value of the stock at list price - the money the
/// business is already holding - then answers today, this month, and this
/// week's work in that order, so it is read top to bottom rather than scanned
/// card by card. Every number comes from an aggregate function, so an employee
/// reads the same totals as an owner without being able to open a colleague's
/// sale.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Session? session = ref.watch(sessionProvider).value;
    final Membership? member = ref.watch(currentMembershipProvider);
    final AsyncValue<DashboardData> data = ref.watch(dashboardProvider);
    final AsyncValue<StockAtList> atList = ref.watch(
      expectedStockRevenueProvider,
    );
    final DateTime now = DateTime.now();
    final String firstName = session == null
        ? ''
        : session.fullName.trim().split(RegExp(r'\s+')).first;

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(dashboardProvider.future),
      ]),
      eyebrow: DateFormat('EEEE, d MMMM').format(now),
      title: firstName.isEmpty
          ? greetingFor(now)
          : '${greetingFor(now)}, $firstName',
      subtitle: member == null
          ? null
          : "Here's what's moving at ${member.businessName}.",
      children: <Widget>[
        AsyncContent<DashboardData>(
          value: data,
          height: 420,
          loading: "Reading today's numbers",
          onRetry: () => ref.invalidate(dashboardProvider),
          builder: (DashboardData dashboard) {
            return _Content(
              data: dashboard,
              owner: member?.role == BusinessRole.owner,
              atList: atList,
            );
          },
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

class _Content extends StatelessWidget {
  const _Content({
    required this.data,
    required this.owner,
    required this.atList,
  });

  final DashboardData data;
  final bool owner;
  final AsyncValue<StockAtList> atList;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 1000;
        final double gap = wide ? Space.lg + 4 : Space.md;

        final Widget trend = _RevenuePanel(data: data, wide: wide);
        final Widget side = owner
            ? _ActivityPanel(data: data)
            : _MySalesPanel(data: data);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _StockHero(value: atList),
            SizedBox(height: gap),
            if (owner && data.pendingApprovals > 0) ...<Widget>[
              _PendingPanel(fallbackCount: data.pendingApprovals),
              SizedBox(height: gap),
            ],
            _TodayStrip(data: data),
            SizedBox(height: gap),
            // Two independent stacks rather than one row of two cards: the
            // chart and the activity list rarely have the same height, and a
            // shared row would leave a card-shaped hole under the shorter one.
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    flex: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        trend,
                        SizedBox(height: gap),
                        _OutletsPanel(data: data),
                      ],
                    ),
                  ),
                  SizedBox(width: gap),
                  Expanded(
                    flex: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        side,
                        SizedBox(height: gap),
                        _RestockPanel(data: data),
                      ],
                    ),
                  ),
                ],
              )
            else ...<Widget>[
              trend,
              SizedBox(height: gap),
              side,
              SizedBox(height: gap),
              _OutletsPanel(data: data),
              SizedBox(height: gap),
              _RestockPanel(data: data),
            ],
          ],
        );
      },
    );
  }
}

/// Today, in four numbers. The one strip a person should be able to read from
/// across the room, and the reason the dashboard does not open with a chart.
class _TodayStrip extends StatelessWidget {
  const _TodayStrip({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final BusinessSummary today = data.today;

    return StatStrip(
      tiles: <Widget>[
        StatTile(
          label: 'Revenue · today',
          value: formatPaise(today.revenuePaise),
          memo: today.saleCount == 1
              ? 'from 1 sale'
              : 'from ${today.saleCount} sales',
          lead: true,
        ),
        StatTile(
          label: 'Gross profit · today',
          value: formatPaise(today.profitPaise),
          memo: '${formatPaise(today.cogsPaise)} cost of goods',
        ),
        StatTile(
          label: 'Items sold · today',
          value: formatQty(today.itemsSold),
          memo:
              'across ${today.outletCount} '
              '${today.outletCount == 1 ? 'outlet' : 'outlets'}',
        ),
        StatTile(
          label: 'Stock value',
          value: compactPaise(today.stockValuePaise),
          memo: today.productCount == 1
              ? '1 product at cost'
              : '${today.productCount} products at cost',
        ),
      ],
    );
  }
}

/// The number the page opens with: everything on the shelf, valued at the
/// price it is meant to sell for.
///
/// Cost value answers "what have I spent"; this answers "what is waiting to be
/// earned", which is what an owner can act on. It is deliberately the largest
/// thing on the dashboard: bigger than the greeting, bigger than today's
/// takings, because it is the whole business's next move in one figure.
class _StockHero extends StatelessWidget {
  const _StockHero({required this.value});

  final AsyncValue<StockAtList> value;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool wide = constraints.maxWidth >= 640;
        final EdgeInsets padding = EdgeInsets.fromLTRB(
          wide ? 30 : 22,
          wide ? 26 : 20,
          wide ? 30 : 22,
          wide ? 28 : 22,
        );
        final Widget lead = Row(
          children: <Widget>[
            Expanded(
              child: Text('Stock on hand · list price', style: theme.eyebrow),
            ),
            Icon(
              LucideIcons.packageCheck,
              size: 18,
              color: theme.colorScheme.primary,
            ),
          ],
        );
        final StockAtList? stock = value.hasValue ? value.value : null;

        if (stock == null) {
          return AppSurface(
            color: theme.colorScheme.background,
            padding: padding,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                lead,
                if (value.hasError)
                  Padding(
                    padding: const EdgeInsets.only(top: Space.lg),
                    child: Text(
                      'The stock value could not be read. Pull down to try '
                      'again.',
                      style: theme.body.copyWith(
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ),
                  )
                else
                  const LoadingTrace(
                    label: 'Valuing the stock on hand',
                    minHeight: 124,
                  ),
              ],
            ),
          );
        }

        final String detail = stock.items <= 0
            ? 'Nothing is on the shelf yet. Record stock from Inventory to '
                  'see what it could earn.'
            : '${formatPaise(stock.paise)} if every unit sells at list price.';

        // The figure is the page's one solid block of brand blue: about a
        // tenth of the frame, which is the accent budget of a 60-30-10 page.
        // Everything around it stays paper or card, so the colour reads as
        // emphasis instead of as a background.
        final Color onAccent = theme.colorScheme.primaryForeground;
        final Color quietOnAccent = onAccent.withValues(alpha: .74);
        final Widget figure = ColoredBox(
          color: theme.colorScheme.primary,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              wide ? 30 : 22,
              wide ? 26 : 20,
              wide ? 30 : 22,
              wide ? 28 : 22,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Stock on hand · list price',
                        style: theme.eyebrow.copyWith(color: quietOnAccent),
                      ),
                    ),
                    Icon(
                      LucideIcons.packageCheck,
                      size: 18,
                      color: quietOnAccent,
                    ),
                  ],
                ),
                SizedBox(height: wide ? Space.md : Space.sm),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    compactPaise(stock.paise),
                    maxLines: 1,
                    style: theme.hero.copyWith(
                      fontSize: wide ? 78 : 54,
                      letterSpacing: wide ? -3.4 : -2,
                      color: onAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );

        final Widget facts = Padding(
          padding: EdgeInsets.fromLTRB(
            wide ? 30 : 22,
            wide ? 24 : 20,
            wide ? 30 : 22,
            wide ? 28 : 22,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Text(
                  detail,
                  style: theme.body.copyWith(
                    color: theme.colorScheme.mutedForeground,
                  ),
                ),
              ),
              if (stock.items > 0) ...<Widget>[
                SizedBox(height: Space.lg),
                Wrap(
                  spacing: Space.xl,
                  runSpacing: Space.sm,
                  children: <Widget>[
                    _HeroFact(
                      label: 'Items on hand',
                      value: formatQty(stock.items),
                    ),
                    _HeroFact(label: 'Products', value: '${stock.products}'),
                    _HeroFact(
                      label: stock.outlets == 1 ? 'Outlet' : 'Outlets',
                      value: '${stock.outlets}',
                    ),
                  ],
                ),
              ],
            ],
          ),
        );

        return Semantics(
          header: true,
          label: stock.items <= 0
              ? 'Stock on hand, nothing recorded'
              : 'Stock on hand, ${formatPaise(stock.paise)} expected at list '
                    'price, ${formatQty(stock.items)} items across '
                    '${stock.outlets} '
                    '${stock.outlets == 1 ? 'outlet' : 'outlets'}',
          child: ExcludeSemantics(
            child: AppSurface(
              color: theme.colorScheme.background,
              padding: EdgeInsets.zero,
              clip: true,
              child: wide
                  ? IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          Expanded(flex: 46, child: figure),
                          Expanded(flex: 54, child: facts),
                        ],
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[figure, facts],
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _HeroFact extends StatelessWidget {
  const _HeroFact({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Text(label, style: theme.eyebrow),
        const SizedBox(height: 2),
        Text(value, style: theme.metric.copyWith(fontSize: 18)),
      ],
    );
  }
}

/// The owner's approval queue, folded into the dashboard.
///
/// It opens where it stands: a request is decided in one tap, without walking
/// to Team and finding the same card again. A catalogue proposal that names an
/// existing product opens that product's page, so the owner can read the stock
/// and history behind the change before saying yes.
class _PendingPanel extends ConsumerStatefulWidget {
  const _PendingPanel({required this.fallbackCount});

  /// The aggregate count, used until the two queues have loaded.
  final int fallbackCount;

  @override
  ConsumerState<_PendingPanel> createState() => _PendingPanelState();
}

class _PendingPanelState extends ConsumerState<_PendingPanel> {
  bool _open = false;
  final Set<String> _busy = <String>{};

  Future<void> _decideJoin(JoinRequest request, bool approve) async {
    if (_busy.contains(request.id)) return;
    setState(() => _busy.add(request.id));
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .decideJoin(request.id, approve: approve);
      ref.invalidate(sessionProvider);
      _settle();
      if (!mounted) return;
      showAppToast(
        context,
        title: approve ? 'Approved' : 'Declined',
        description: approve
            ? '${request.memberName} can now work in this business.'
            : '${request.memberName} was not added.',
      );
    } on TenancyFailure catch (failure) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'The decision was not saved',
        description: failure.message,
        destructive: true,
      );
    } finally {
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }

  Future<void> _decideChange(ChangeRequest request, bool approve) async {
    if (_busy.contains(request.id)) return;
    setState(() => _busy.add(request.id));
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .decideChange(request.id, approve: approve);
      _settle();
      if (!mounted) return;
      showAppToast(
        context,
        title: approve ? 'Change applied' : 'Change declined',
        description: approve
            ? 'The catalogue is updated for every outlet.'
            : 'The catalogue was left as it was.',
      );
    } on TenancyFailure catch (failure) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'The decision was not saved',
        description: failure.message,
        destructive: true,
      );
    } finally {
      if (mounted) setState(() => _busy.remove(request.id));
    }
  }

  void _settle() => refreshBusiness(ref);

  void _openProduct(Product product) {
    Navigator.of(
      context,
    ).push(appPageRoute<void>(ProductDetailPage(product: product)));
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<JoinRequest>> joins = ref.watch(
      joinRequestsProvider,
    );
    final AsyncValue<List<ChangeRequest>> changes = ref.watch(
      changeRequestsProvider,
    );
    final List<JoinRequest> pendingJoins =
        joins.value ?? const <JoinRequest>[];
    final List<ChangeRequest> pendingChanges =
        changes.value ?? const <ChangeRequest>[];
    final int loaded = pendingJoins.length + pendingChanges.length;
    final int count = loaded > 0 ? loaded : widget.fallbackCount;
    final bool reading = joins.isLoading || changes.isLoading;

    return AppSurface(
      padding: EdgeInsets.zero,
      color: theme.colorScheme.card,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppPressable(
            onTap: () => setState(() => _open = !_open),
            label: 'Approvals, $count waiting',
            value: _open ? 'Expanded' : 'Collapsed',
            excludeSemantics: true,
            builder: (BuildContext context, PressableState state) {
              return AnimatedContainer(
                duration: Motion.of(context, Motion.fast),
                curve: Motion.standard,
                color: state.hovered
                    ? theme.colorScheme.accent
                    : const Color(0x00000000),
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.lg,
                  vertical: Space.md,
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      LucideIcons.clipboardCheck,
                      size: 18,
                      color: theme.link,
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Semantics(
                        liveRegion: true,
                        child: Text(
                          count == 1
                              ? '1 request is waiting for an owner'
                              : '$count requests are waiting for an owner',
                          style: theme.bodyStrong,
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    AnimatedRotation(
                      duration: Motion.of(context, Motion.fast),
                      curve: Motion.standard,
                      turns: _open ? 0.5 : 0,
                      child: Icon(
                        LucideIcons.chevronDown,
                        size: 18,
                        color: theme.colorScheme.mutedForeground,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          AnimatedSize(
            duration: Motion.of(context, Motion.base),
            curve: Motion.standard,
            alignment: Alignment.topCenter,
            child: _open
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      if (reading && loaded == 0) ...<Widget>[
                        Container(
                          height: 1,
                          color: theme.colorScheme.border,
                        ),
                        const LoadingTrace(
                          label: 'Reading the requests',
                          minHeight: 84,
                        ),
                      ] else if (loaded == 0) ...<Widget>[
                        Container(
                          height: 1,
                          color: theme.colorScheme.border,
                        ),
                        Padding(
                          padding: const EdgeInsets.all(Space.lg),
                          child: Text(
                            'Nothing is waiting for an answer.',
                            style: theme.muted,
                          ),
                        ),
                      ] else ...[
                        for (final JoinRequest request in pendingJoins)
                          _ApprovalRow(
                            busy: _busy.contains(request.id),
                            onApprove: () => _decideJoin(request, true),
                            onDecline: () => _decideJoin(request, false),
                            children: <Widget>[
                              Row(
                                children: <Widget>[
                                  Expanded(
                                    child: Text(
                                      request.memberName,
                                      style: theme.bodyStrong,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  ShadBadge.secondary(
                                    child: Text(request.role.label),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Wants to join · redeemed a key on '
                                '${DateFormat('d MMM, HH:mm').format(request.requestedAt)}',
                                style: theme.tiny,
                              ),
                            ],
                          ),
                        for (final ChangeRequest request in pendingChanges)
                          _ChangeApprovalRow(
                            request: request,
                            busy: _busy.contains(request.id),
                            onApprove: () => _decideChange(request, true),
                            onDecline: () => _decideChange(request, false),
                            onOpen: () {
                              for (final Product product
                                  in ref.read(productsProvider).value ??
                                      const <Product>[]) {
                                if (product.id == request.productId) {
                                  _openProduct(product);
                                  return;
                                }
                              }
                            },
                          ),
                      ],
                    ],
                  )
                : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }
}

/// One decision in the queue: the facts on the left, the two answers on the
/// right. A narrow card stacks the buttons under the facts, right-aligned, so
/// they stay 48 px targets instead of shrinking into the text.
class _ApprovalRow extends StatelessWidget {
  const _ApprovalRow({
    required this.children,
    required this.busy,
    required this.onApprove,
    required this.onDecline,
    this.onOpen,
  });

  final List<Widget> children;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onDecline;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Widget actions = Wrap(
      alignment: WrapAlignment.end,
      spacing: Space.sm,
      runSpacing: Space.xs,
      children: <Widget>[
        ShadButton(
          height: 48,
          onPressed: busy ? null : onApprove,
          child: const ButtonLabel('Approve'),
        ),
        ShadButton.outline(
          height: 48,
          onPressed: busy ? null : onDecline,
          child: const ButtonLabel('Decline'),
        ),
      ],
    );

    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg,
        vertical: Space.md,
      ),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final bool wide = constraints.maxWidth >= 560;
          final Widget details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: children,
          );

          return wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: _maybeOpen(context, details)),
                    const SizedBox(width: Space.md),
                    actions,
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _maybeOpen(context, details),
                    const SizedBox(height: Space.sm),
                    actions,
                  ],
                );
        },
      ),
    );
  }

  /// Wraps the fact block in a tap target when there is a page behind it.
  Widget _maybeOpen(BuildContext context, Widget details) {
    final VoidCallback? open = onOpen;
    if (open == null) return details;

    final ShadThemeData theme = ShadTheme.of(context);
    return AppPressable(
      onTap: open,
      builder: (BuildContext context, PressableState state) {
        return AnimatedContainer(
          duration: Motion.of(context, Motion.fast),
          curve: Motion.standard,
          decoration: ShapeDecoration(
            color: state.hovered
                ? theme.colorScheme.accent
                : const Color(0x00000000),
            shape: AppTheme.squircle(radius: const BorderRadius.all(Radius.circular(8))),
          ),
          child: details,
        );
      },
    );
  }
}

/// A catalogue proposal. When it points at a product that already exists the
/// whole fact block opens that product's page; a new-product request has no
/// page yet, so it stays plain until an owner approves it.
class _ChangeApprovalRow extends ConsumerWidget {
  const _ChangeApprovalRow({
    required this.request,
    required this.busy,
    required this.onApprove,
    required this.onDecline,
    required this.onOpen,
  });

  final ChangeRequest request;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onDecline;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String name = '${request.payload['name'] ?? 'a product'}';
    final Object? price = request.payload['price_paise'];
    final Object? openingQty = request.payload['opening_qty'];
    final Object? openingOutlet = request.payload['opening_outlet'];
    final Object? unit = request.payload['unit'];
    String? outletName;
    for (final Outlet outlet
        in ref.watch(outletsProvider).value ?? const <Outlet>[]) {
      if (outlet.id == openingOutlet) {
        outletName = outlet.name;
        break;
      }
    }

    final bool hasProduct = request.productId != null;
    final List<Widget> facts = <Widget>[
      Row(
        children: <Widget>[
          Expanded(
            child: Text(
              '${request.kind.label} $name',
              style: theme.bodyStrong,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (hasProduct) ...<Widget>[
            const SizedBox(width: Space.sm),
            Text('Open', style: theme.tiny.copyWith(color: theme.link)),
            const SizedBox(width: 2),
            Icon(LucideIcons.chevronRight, size: 14, color: theme.link),
          ],
        ],
      ),
      const SizedBox(height: 2),
      Text(
        'Proposed by ${request.requesterName ?? 'an employee'} · '
        '${DateFormat('d MMM, HH:mm').format(request.requestedAt)}',
        style: theme.tiny,
      ),
      if (price is num) ...<Widget>[
        const SizedBox(height: 2),
        Text('New price ${formatPaise(price.toInt())}', style: theme.tiny),
      ],
      if (openingQty is num && openingQty > 0) ...<Widget>[
        const SizedBox(height: 2),
        Text(
          'Opening stock ${formatQty(openingQty.toDouble())} '
          '${unit is String && unit.isNotEmpty ? unit : 'units'}'
          '${outletName == null ? '' : ' at $outletName'}',
          style: theme.tiny,
        ),
      ],
    ];

    if (!hasProduct) {
      return _ApprovalRow(
        busy: busy,
        onApprove: onApprove,
        onDecline: onDecline,
        children: facts,
      );
    }

    return _ApprovalRow(
      busy: busy,
      onApprove: onApprove,
      onDecline: onDecline,
      onOpen: onOpen,
      children: facts,
    );
  }
}

class _RevenuePanel extends StatelessWidget {
  const _RevenuePanel({required this.data, required this.wide});

  final DashboardData data;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final BusinessSummary month = data.month;

    return AppPanel(
      title: 'Revenue',
      eyebrow: 'This month',
      trailing: Text(
        month.saleCount == 1 ? '1 sale' : '${month.saleCount} sales',
        style: theme.eyebrow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: Space.md,
            runSpacing: Space.xs,
            children: <Widget>[
              Text(compactPaise(month.revenuePaise), style: theme.hero),
              Padding(
                padding: const EdgeInsets.only(bottom: 5),
                child: Text(
                  '${formatPaise(month.profitPaise)} gross profit · '
                  '${formatQty(month.itemsSold)} items',
                  style: theme.tiny,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          SalesChart(points: data.trend, plotHeight: wide ? 220 : 170),
        ],
      ),
    );
  }
}

/// The owner's answer to "what changed while I was away".
class _ActivityPanel extends StatelessWidget {
  const _ActivityPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Recent activity',
      subtitle: 'Sales, stock and decisions',
      child: ActivityFeed(events: data.activity, limit: 6),
    );
  }
}

/// An employee's own month, not the business's: what they rang up, and what it
/// kept. It sits beside the business chart so the comparison is immediate.
class _MySalesPanel extends StatelessWidget {
  const _MySalesPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final PersonSummary? mine = data.mineMonth;

    return AppPanel(
      title: 'Your sales',
      eyebrow: 'This month',
      subtitle: mine?.saleCount == 1
          ? '1 sale at any outlet'
          : '${mine?.saleCount ?? 0} sales at any outlet',
      child: MetricLedger(
        entries: <LedgerEntry>[
          LedgerEntry(
            label: 'Revenue',
            value: formatPaise(mine?.revenuePaise ?? 0),
            memo: 'what you rang up',
          ),
          LedgerEntry(
            label: 'Gross profit',
            value: formatPaise(mine?.profitPaise ?? 0),
            memo: '${formatPaise(mine?.cogsPaise ?? 0)} cost of goods',
          ),
          LedgerEntry(
            label: 'Items sold',
            value: formatQty(mine?.itemsSold ?? 0),
            memo: 'by you, at any outlet',
          ),
        ],
      ),
    );
  }
}

class _OutletsPanel extends StatelessWidget {
  const _OutletsPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: 'Outlets this month',
      subtitle: 'Revenue, sales and margin, outlet by outlet',
      child: data.outlets.isEmpty
          ? const EmptyState(
              title: 'No outlets yet',
              body: 'Open one from the Outlets screen.',
              icon: LucideIcons.store,
            )
          : AppTable(
              minWidth: 620,
              columns: const <AppColumn>[
                AppColumn('Outlet', flex: 4),
                AppColumn('Revenue', flex: 3, numeric: true),
                AppColumn('Sales', flex: 2, numeric: true),
                AppColumn('Gross margin', flex: 3, numeric: true),
                AppColumn('Stock value', flex: 3, numeric: true),
              ],
              rows: <List<Widget>>[
                for (final OutletSnapshot outlet in data.outlets)
                  <Widget>[
                    Text(outlet.name, style: theme.bodyStrong),
                    Text(formatPaise(outlet.revenuePaise), style: theme.figure),
                    Text('${outlet.saleCount}', style: theme.figure),
                    Text(
                      formatPaise(outlet.grossMarginPaise),
                      style: theme.figure,
                    ),
                    Text(
                      formatPaise(outlet.stockValuePaise),
                      style: theme.figure,
                    ),
                  ],
              ],
            ),
    );
  }
}

class _RestockPanel extends StatelessWidget {
  const _RestockPanel({required this.data});

  final DashboardData data;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Needs restocking',
      subtitle: 'At or below the reorder point, across every outlet',
      trailing: data.today.lowStockCount == 0
          ? null
          : ShadBadge.destructive(
              child: Text(
                data.today.lowStockCount == 1
                    ? '1 product'
                    : '${data.today.lowStockCount} products',
              ),
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          RestockList(items: data.lowStock),
          const SizedBox(height: Space.lg),
          Align(
            alignment: Alignment.centerLeft,
            child: ShadButton.outline(
              height: 48,
              leading: const Icon(LucideIcons.clipboardList, size: 15),
              onPressed: () => Navigator.of(
                context,
              ).push(appPageRoute<void>(const RestockScreen())),
              child: const ButtonLabel('Plan a restock'),
            ),
          ),
        ],
      ),
    );
  }
}
