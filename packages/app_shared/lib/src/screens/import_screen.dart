import 'package:app_core/app_core.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../navigation/app_paths.dart';
import '../tenancy/tenancy_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/dashboard/metric_ledger.dart';
import '../widgets/ui/app_back_button.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/page_scaffold.dart';

/// Loading a catalogue from a CSV file.
///
/// The file is parsed and shown before anything is written: how many products
/// are new, how many change, which rows cannot be used. Applying is one
/// database call, so a bad row rolls the whole import back instead of leaving
/// half a catalogue behind.
class ImportScreen extends ConsumerStatefulWidget {
  const ImportScreen({super.key});

  @override
  ConsumerState<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends ConsumerState<ImportScreen> {
  final TextEditingController _text = TextEditingController();
  ImportPlan? _plan;
  String? _error;
  String? _outletId;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final BusinessRole? role = ref.watch(roleProvider);
    final bool owner = role == BusinessRole.owner;
    final List<Product> products =
        ref.watch(productsProvider).value ?? const <Product>[];
    final List<Outlet> outlets =
        ref.watch(outletsProvider).value ?? const <Outlet>[];
    final ImportPlan? plan = _plan;
    final Outlet? outlet = _selectedOutlet(outlets);

    if (!owner) {
      return const PageScaffold(
        leading: AppBackButton(label: 'Inventory'),
        title: 'Import catalogue',
        subtitle: 'Bring a spreadsheet in as products and opening stock.',
        children: <Widget>[
          EmptyState(
            title: 'An owner does the import',
            body:
                'Adding hundreds of products at once changes the whole '
                'catalogue, so ask an owner to run it.',
            icon: LucideIcons.lock,
          ),
        ],
      );
    }

    return PageScaffold(
      leading: const AppBackButton(label: 'Inventory'),
      title: 'Import catalogue',
      subtitle:
          'Paste a CSV file or open one. Nothing is written until you review '
          'it and apply.',
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          enabled: !_busy,
          leading: const Icon(LucideIcons.fileUp, size: 15),
          onPressed: _busy ? null : _openFile,
          child: const ButtonLabel('Open file'),
        ),
        ShadButton(
          height: 48,
          // `onPressed: null` alone still paints a filled button; `enabled`
          // is what dims it, so Review cannot look ready on an empty form.
          enabled: !_busy && _text.text.trim().isNotEmpty,
          onPressed: _busy || _text.text.trim().isEmpty
              ? null
              : () => _review(products, outlets),
          child: const ButtonLabel('Review'),
        ),
      ],
      children: <Widget>[
        AppPanel(
          title: 'The file',
          subtitle:
              'Columns: name, unit, barcode, category, cost, price, reorder, '
              'opening_qty, outlet. Only name is required.',
          trailing: ShadButton.ghost(
            height: 48,
            onPressed: _busy ? null : _useTemplate,
            child: const ButtonLabel('Use template'),
          ),
          stackTrailing: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Semantics(
                label: 'Catalogue CSV',
                textField: true,
                child: ShadInput(
                  controller: _text,
                  minLines: 6,
                  maxLines: 12,
                  placeholder: const Text(
                    'name,unit,cost,price\nMug,pc,120,250',
                  ),
                  onChanged: (String _) {
                    // A review is about one version of the file, so any edit
                    // discards it. The rebuild also re-evaluates whether
                    // Review can be pressed: the button reads the controller
                    // directly and would otherwise stay disabled on an empty
                    // form.
                    setState(() {
                      _plan = null;
                      _error = null;
                    });
                  },
                ),
              ),
              if (_error case final String message) ...<Widget>[
                const SizedBox(height: Space.md),
                Text(
                  message,
                  style: theme.body.copyWith(color: theme.dangerText),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        AppPanel(
          title: 'Opening stock outlet',
          subtitle: 'Used for rows that bring stock but do not name an outlet.',
          child: outlet == null
              ? Text('The outlets are still loading…', style: theme.tiny)
              : ChoiceChips<Outlet>(
                  values: outlets,
                  selected: outlet,
                  labelOf: (Outlet outlet) => outlet.name,
                  onChoose: (Outlet outlet) {
                    setState(() {
                      _outletId = outlet.id;
                      _plan = null;
                    });
                  },
                ),
        ),
        if (plan != null) ...<Widget>[
          const SizedBox(height: Space.lg),
          _PlanSummary(plan: plan),
          if (plan.problems.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.lg),
            _Problems(problems: plan.problems),
          ],
          if (plan.lines.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.lg),
            _Lines(plan: plan, outlets: outlets),
          ],
          const SizedBox(height: Space.lg),
          Align(
            alignment: Alignment.centerLeft,
            child: ShadButton(
              height: 48,
              enabled: !_busy && plan.canApply,
              leading: const Icon(LucideIcons.upload, size: 15),
              onPressed: _busy || !plan.canApply ? null : () => _apply(plan),
              child: ButtonLabel(
                _busy
                    ? 'Importing…'
                    : 'Apply ${plan.creates + plan.updates} '
                          '${plan.creates + plan.updates == 1 ? 'product' : 'products'}',
              ),
            ),
          ),
        ],
      ],
    );
  }

  Outlet? _selectedOutlet(List<Outlet> outlets) {
    if (outlets.isEmpty) return null;
    for (final Outlet outlet in outlets) {
      if (outlet.id == _outletId) return outlet;
    }
    return outlets.first;
  }

  void _useTemplate() {
    setState(() {
      _text.text = catalogueCsvTemplate;
      _plan = null;
      _error = null;
    });
  }

  Future<void> _openFile() async {
    try {
      final XFile? file = await openFile(
        acceptedTypeGroups: const <XTypeGroup>[
          XTypeGroup(label: 'CSV', extensions: <String>['csv', 'txt']),
        ],
      );
      if (file == null) return;
      final String csv = await file.readAsString();
      if (!mounted) return;
      setState(() {
        _text.text = csv;
        _plan = null;
        _error = null;
      });
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'Could not open the file',
        description: '$error',
        destructive: true,
      );
    }
  }

  void _review(List<Product> products, List<Outlet> outlets) {
    try {
      final CsvSheet sheet = parseCsv(_text.text);
      setState(() {
        _plan = planImport(
          sheet: sheet,
          products: products,
          outlets: outlets,
          defaultOutletId: _selectedOutlet(outlets)?.id,
        );
        _error = null;
      });
    } on FormatException catch (error) {
      setState(() {
        _plan = null;
        _error = error.message;
      });
    }
  }

  Future<void> _apply(ImportPlan plan) async {
    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) return;
    setState(() => _busy = true);
    try {
      final ImportOutcome outcome = await ref
          .read(tenancyRepositoryProvider)
          .importCatalogue(businessId: businessId, rows: plan.applyRows);
      refreshBusiness(ref);
      ref.invalidate(stockLedgerProvider);
      if (!mounted) return;
      showAppToast(
        context,
        title: 'Imported ${outcome.products} products',
        description:
            '${outcome.created} new, ${outcome.updated} updated, '
            '${outcome.movements} opening movements.',
      );
      context.go(AppPath.inventory);
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'The import was not applied',
        description: '$error',
        destructive: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _PlanSummary extends StatelessWidget {
  const _PlanSummary({required this.plan});

  final ImportPlan plan;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'What will happen',
      subtitle: plan.canApply
          ? 'One transaction. A failure leaves the catalogue untouched.'
          : 'Fix every problem below before this can be applied.',
      child: MetricLedger(
        entries: <LedgerEntry>[
          LedgerEntry(
            label: 'New products',
            value: '${plan.creates}',
            memo: 'added to the catalogue',
          ),
          LedgerEntry(
            label: 'Updates',
            value: '${plan.updates}',
            memo: 'matched by barcode, then name',
          ),
          LedgerEntry(
            label: 'Opening stock',
            value: formatQty(plan.openingUnits),
            memo: plan.stockMoves == 1
                ? '1 movement for a new product'
                : '${plan.stockMoves} movements for new products',
          ),
          if (plan.unchanged > 0)
            LedgerEntry(
              label: 'No change',
              value: '${plan.unchanged}',
              memo: 'already match the file',
            ),
        ],
      ),
    );
  }
}

class _Problems extends StatelessWidget {
  const _Problems({required this.problems});

  final List<ImportProblem> problems;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return AppPanel(
      title: 'Needs fixing',
      subtitle: 'These rows will not be imported.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (int i = 0; i < problems.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: Space.sm),
            Text.rich(
              TextSpan(
                children: <InlineSpan>[
                  TextSpan(
                    text: 'Line ${problems[i].line}  ',
                    style: theme.tiny.copyWith(color: theme.dangerText),
                  ),
                  TextSpan(text: problems[i].message),
                ],
              ),
              style: theme.body,
            ),
          ],
        ],
      ),
    );
  }
}

class _Lines extends StatelessWidget {
  const _Lines({required this.plan, required this.outlets});

  final ImportPlan plan;
  final List<Outlet> outlets;

  @override
  Widget build(BuildContext context) {
    final Map<String, String> outletNames = <String, String>{
      for (final Outlet outlet in outlets) outlet.id: outlet.name,
    };
    // A review is a sample plus a count, not a second catalogue table.
    final List<ImportLine> sample = plan.lines.take(12).toList();

    return AppPanel(
      title: 'The rows',
      subtitle: plan.lines.length == sample.length
          ? 'Every row in the file.'
          : 'The first ${sample.length} of ${plan.lines.length} rows.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          for (int i = 0; i < sample.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(height: Space.sm),
            _LineRow(line: sample[i], outletNames: outletNames),
          ],
        ],
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.outletNames});

  final ImportLine line;
  final Map<String, String> outletNames;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String action = switch (line.action) {
      ImportAction.create => 'New',
      ImportAction.update => 'Update',
      ImportAction.unchanged => 'Same',
    };
    final String money =
        '${formatPaise(line.costPaise)} → ${formatPaise(line.pricePaise)} '
        'per ${line.unit}';
    final String stock = line.isNew && line.openingQty > 0
        ? ' · ${formatQty(line.openingQty)} into '
              '${outletNames[line.outletId] ?? 'an outlet'}'
        : '';

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        SizedBox(
          width: 64,
          child: Text(
            action,
            style: theme.tiny.copyWith(
              color: line.action == ImportAction.unchanged
                  ? null
                  : theme.colorScheme.primary,
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(line.name, style: theme.bodyStrong),
              Text('$money$stock', style: theme.tiny),
            ],
          ),
        ),
      ],
    );
  }
}
