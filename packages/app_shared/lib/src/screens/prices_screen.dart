import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../feedback.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/app_field.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/field_semantics.dart';
import '../widgets/ui/page_scaffold.dart';

/// List prices, what they used to be, and one place to move them together.
///
/// An owner sees the bulk change above the history, because that is the order
/// the work happens in: decide the move, then read what moved. An employee sees
/// only the history; a price change waits for an owner exactly as a stock
/// adjustment does.
class PricesScreen extends ConsumerStatefulWidget {
  const PricesScreen({super.key});

  @override
  ConsumerState<PricesScreen> createState() => _PricesScreenState();
}

class _PricesScreenState extends ConsumerState<PricesScreen> {
  final TextEditingController _percent = TextEditingController();
  String? _category;
  int _roundToPaise = 100;
  bool _busy = false;

  static const List<int> _steps = <int>[100, 500, 1000];

  @override
  void dispose() {
    _percent.dispose();
    super.dispose();
  }

  /// The typed change, or null when nothing usable has been typed.
  int? get _change {
    final String text = _percent.text.trim();
    if (text.isEmpty || text == '-') return null;
    final num? value = num.tryParse(text);
    if (value == null) return null;
    return value.round();
  }

  /// The database refuses a move below −90 % or above 500 %. The screen says so
  /// beside the field rather than letting the preview promise a price that the
  /// transaction will reject.
  bool get _outOfRange {
    final int? change = _change;
    return change != null && (change < -90 || change > 500);
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final BusinessRole? role = ref.watch(roleProvider);
    final bool owner = role == BusinessRole.owner;
    final ReportPeriod period = ref.watch(pricePeriodProvider);
    final AsyncValue<List<Product>> products = ref.watch(productsProvider);
    final AsyncValue<List<PriceChange>> changes = ref.watch(
      priceChangesProvider,
    );

    final List<Product> catalogue = products.value ?? const <Product>[];
    final Set<String> categories = <String>{
      for (final Product product in catalogue)
        if (product.category case final String category) category,
    };
    final String? category = _category != null && categories.contains(_category)
        ? _category
        : null;

    final PricePlan plan = planPriceChange(
      products: catalogue,
      percent: _change ?? 0,
      roundToPaise: _roundToPaise,
      category: category,
    );

    return PageScaffold(
      leading: const AppBackButton(label: 'Inventory'),
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(priceChangesProvider.future),
        () => ref.read(productsProvider.future),
      ]),
      filters: <Widget>[
        ChoiceChips<ReportPeriod>(
          values: ReportPeriod.values,
          selected: period,
          labelOf: (ReportPeriod value) => value.label,
          onChoose: (ReportPeriod value) =>
              ref.read(pricePeriodProvider.notifier).choose(value),
        ),
      ],
      children: <Widget>[
        if (owner) ...<Widget>[
          AppPanel(
            title: 'Change list prices',
            subtitle: _change == null
                ? 'Type a percentage. Everything below is a preview; nothing '
                      'is written until you apply it.'
                : plan.isEmpty
                ? 'No active product in scope would change price by this much.'
                : 'The preview and the update use the same arithmetic, so what '
                      'you see is what will be written.',
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final Widget field = AppField(
                  label: 'Change %',
                  child: FieldSemantics(
                    label: 'Percentage change to list prices',
                    child: ShadInput(
                      controller: _percent,
                      placeholder: const Text('e.g. 5 or -10'),
                      keyboardType: const TextInputType.numberWithOptions(
                        signed: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9-]')),
                      ],
                      enabled: !_busy,
                      onChanged: (String _) => setState(() {}),
                    ),
                  ),
                );
                final Widget step = Wrap(
                  spacing: Space.sm,
                  runSpacing: Space.sm,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Text('Round to', style: theme.tiny),
                    ChoiceChips<int>(
                      values: _steps,
                      selected: _roundToPaise,
                      labelOf: (int value) => formatPaise(value),
                      onChoose: (int value) =>
                          setState(() => _roundToPaise = value),
                    ),
                  ],
                );

                if (constraints.maxWidth < 620) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      field,
                      const SizedBox(height: Space.md),
                      step,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Expanded(child: field),
                    const SizedBox(width: Space.lg),
                    step,
                  ],
                );
              },
            ),
          ),
          if (categories.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.lg),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: <Widget>[
                Text('Scope', style: theme.tiny),
                ChoiceChips<String>(
                  values: <String>['', ...categories.toList()..sort()],
                  selected: category ?? '',
                  labelOf: (String value) =>
                      value.isEmpty ? 'Every category' : value,
                  onChoose: (String value) =>
                      setState(() => _category = value.isEmpty ? null : value),
                ),
              ],
            ),
          ],
          if (_change != null) ...<Widget>[
            const SizedBox(height: Space.lg),
            _PlanPanel(plan: plan),
            if (_outOfRange) ...<Widget>[
              const SizedBox(height: Space.sm),
              Text(
                'A change has to stay between −90 % and 500 %. A shelf price of '
                'nothing is a mistake, not a decision.',
                style: theme.tiny.copyWith(color: theme.dangerText),
              ),
            ],
            const SizedBox(height: Space.md),
            Align(
              alignment: Alignment.centerLeft,
              child: ShadButton(
                height: 48,
                enabled: !_busy && plan.lines.isNotEmpty && !_outOfRange,
                leading: const Icon(LucideIcons.percent, size: 15),
                onPressed: _busy || plan.lines.isEmpty || _outOfRange
                    ? null
                    : _apply,
                child: ButtonLabel(
                  _busy
                      ? 'Applying…'
                      : 'Apply to ${plan.changed} '
                            '${plan.changed == 1 ? 'product' : 'products'}',
                ),
              ),
            ),
          ],
          const SizedBox(height: Space.xl),
        ],
        AppPanel(
          title: 'Price history',
          eyebrow: period.label,
          subtitle:
              'Newest first. A row appears when a list price or a cost price '
              'actually moves, never when a name is edited.',
          child: AsyncContent<List<PriceChange>>(
            value: changes,
            height: 300,
            loading: 'Reading price changes',
            onRetry: () => ref.invalidate(priceChangesProvider),
            builder: (List<PriceChange> all) {
              if (all.isEmpty) {
                return EmptyState(
                  title: 'No price moved in ${period.label.toLowerCase()}',
                  body: owner
                      ? 'Change a price above, or from a product page, and it '
                            'will be recorded here with who did it.'
                      : 'An owner changing a price will appear here with the '
                            'old and new figure.',
                  icon: LucideIcons.history,
                );
              }
              final List<PriceChangeDay> days = groupPriceChangesByDay(all);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  for (final PriceChangeDay day in days) _ChangeDay(day: day),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<void> _apply() async {
    final String? businessId = ref.read(businessIdProvider);
    final int? change = _change;
    if (businessId == null || change == null) return;
    setState(() => _busy = true);
    try {
      final int moved = await ref
          .read(tenancyRepositoryProvider)
          .bulkUpdatePrices(
            businessId: businessId,
            percent: change,
            roundToPaise: _roundToPaise,
            category: _category,
          );
      refreshBusiness(ref);
      if (!mounted) return;
      _percent.clear();
      showAppToast(
        context,
        title: 'Moved $moved ${moved == 1 ? 'price' : 'prices'}',
        description: 'Every change is in the history below, with your name.',
        tone: AppToastTone.success,
      );
      setState(() {});
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'No price was changed',
        description: failureMessage(error),
        tone: AppToastTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

/// The preview: how many products move, how many stay, and the first few old
/// and new figures.
class _PlanPanel extends StatelessWidget {
  const _PlanPanel({required this.plan});

  final PricePlan plan;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<PricePlanLine> shown = plan.lines.take(8).toList();

    return AppPanel(
      title: 'What will change',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MetricLedger(
            entries: <LedgerEntry>[
              LedgerEntry(
                label: 'Prices moving',
                value: '${plan.changed}',
                memo: 'list prices that change',
              ),
              LedgerEntry(
                label: 'Left alone',
                value: '${plan.skipped}',
                memo: 'already at this price after rounding',
              ),
            ],
          ),
          if (plan.lines.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.xl),
            for (final PricePlanLine line in shown)
              _PlanRow(line: line, theme: theme),
            if (plan.lines.length > shown.length)
              Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: Text(
                  'And ${plan.lines.length - shown.length} more. All '
                  '${plan.changed} move in one transaction.',
                  style: theme.tiny,
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class _PlanRow extends StatelessWidget {
  const _PlanRow({required this.line, required this.theme});

  final PricePlanLine line;
  final ShadThemeData theme;

  @override
  Widget build(BuildContext context) {
    final int? percent = line.percentChange;
    final TextStyle figureStyle = theme.figure.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final TextStyle tinyStyle = theme.tiny.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final Widget price = Text(
      '${formatPaise(line.oldPricePaise)} → ${formatPaise(line.newPricePaise)}',
      style: figureStyle,
    );
    final Widget? change = percent == null
        ? null
        : Text(_signed(percent), style: tinyStyle);

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool largeText =
                MediaQuery.textScalerOf(context).scale(14) > 19;
            if (constraints.maxWidth < 480 || largeText) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(line.product.name, style: theme.body),
                  const SizedBox(height: Space.xs),
                  Wrap(
                    spacing: Space.sm,
                    runSpacing: Space.xs,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: <Widget>[price, ?change],
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Text(
                    line.product.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.body,
                  ),
                ),
                const SizedBox(width: Space.md),
                price,
                if (change != null) ...<Widget>[
                  const SizedBox(width: Space.sm),
                  change,
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  String _signed(int value) => value > 0 ? '+$value%' : '$value%';
}

/// One day of recorded changes.
class _ChangeDay extends StatelessWidget {
  const _ChangeDay({required this.day});

  final PriceChangeDay day;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String moves = day.priceMoves == 1
        ? '1 price move'
        : '${day.priceMoves} price moves';
    final String summary = day.priceMoves == 0
        ? 'cost only'
        : day.hasCostMoves
        ? '$moves · cost too'
        : moves;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.only(top: Space.lg, bottom: Space.sm),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool stack =
                  constraints.maxWidth < 480 ||
                  MediaQuery.textScalerOf(context).scale(14) > 19;
              final Widget date = Text(
                DateFormat('EEE d MMM').format(day.day),
                style: theme.eyebrow,
              );
              final Widget count = Text(summary, style: theme.tiny);
              if (stack) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    date,
                    const SizedBox(height: Space.xxs),
                    count,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: date),
                  count,
                ],
              );
            },
          ),
        ),
        for (final PriceChange change in day.changes)
          _ChangeRow(change: change),
      ],
    );
  }
}

class _ChangeRow extends StatelessWidget {
  const _ChangeRow({required this.change});

  final PriceChange change;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final int? percent = change.pricePercent;
    final String actor = change.actorName ?? '—';
    final TextStyle figureStyle = theme.figure.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final TextStyle tinyStyle = theme.tiny.copyWith(
      fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
    );
    final Widget when = Text(
      '${DateFormat('h:mm a').format(change.changedAt)} · by $actor',
      style: tinyStyle,
    );
    final Widget? price = change.priceChanged
        ? Text(
            '${formatPaise(change.oldPricePaise)} → '
            '${formatPaise(change.newPricePaise)}',
            style: figureStyle,
          )
        : null;
    final Widget? cost = change.costChanged
        ? Text(
            'cost ${formatPaise(change.oldCostPaise)} → '
            '${formatPaise(change.newCostPaise)}',
            style: theme.tiny,
          )
        : null;
    final Widget? delta = percent != null && percent != 0
        ? Text(percent > 0 ? '+$percent%' : '$percent%', style: tinyStyle)
        : null;

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: LayoutBuilder(
          builder: (BuildContext context, BoxConstraints constraints) {
            final bool largeText =
                MediaQuery.textScalerOf(context).scale(14) > 19;
            if (constraints.maxWidth < 480 || largeText) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(change.productName, style: theme.body),
                  const SizedBox(height: 2),
                  when,
                  if (price != null ||
                      cost != null ||
                      delta != null) ...<Widget>[
                    const SizedBox(height: Space.xs),
                    Wrap(
                      spacing: Space.sm,
                      runSpacing: Space.xs,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[?price, ?cost, ?delta],
                    ),
                  ],
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        change.productName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.body,
                      ),
                      const SizedBox(height: 2),
                      when,
                    ],
                  ),
                ),
                const SizedBox(width: Space.md),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[?price, ?cost, ?delta],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
