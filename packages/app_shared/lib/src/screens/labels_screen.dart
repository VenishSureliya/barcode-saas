import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../labels/label_sheet_preview.dart';
import '../labels/label_sheets.dart';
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

/// Printing shelf labels for the products that have actually reached a shelf.
///
/// The choices are an outlet and a category, because that is how a person
/// thinks about the shelves in front of them. The sheet geometry and the
/// refusal rules live in core; this page only draws the answer.
class LabelsScreen extends ConsumerStatefulWidget {
  const LabelsScreen({super.key});

  @override
  ConsumerState<LabelsScreen> createState() => _LabelsScreenState();
}

class _LabelsScreenState extends ConsumerState<LabelsScreen> {
  String? _outletId;
  String? _category;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<Product>> products = ref.watch(productsProvider);
    final List<Outlet> outlets = ref.watch(outletsProvider).value ?? const [];

    // A removed outlet or category falls back to the whole business instead of
    // leaving a chip selected that no longer exists.
    final String? outletId = outlets.any((Outlet o) => o.id == _outletId)
        ? _outletId
        : null;
    final List<String> categories = _categories(products.value);
    final String? category = categories.contains(_category) ? _category : null;
    final AsyncValue<Set<String>> stocked = ref.watch(
      stockedProductIdsProvider(outletId),
    );

    final LabelPlan plan = planLabels(
      products: products.value ?? const <Product>[],
      stockedProductIds: stocked.value ?? const <String>{},
      category: category,
    );
    final bool ready = products.hasValue && stocked.hasValue;

    return PageScaffold(
      leading: const AppBackButton(label: 'Inventory'),
      title: 'Barcode labels',
      subtitle:
          'An A4 sheet you can print or save. Products that never reached a '
          'shelf are left out.',
      actions: <Widget>[
        ShadButton(
          height: 48,
          enabled: ready && !plan.isEmpty && !_busy,
          leading: const Icon(LucideIcons.download, size: 15),
          onPressed: ready && !plan.isEmpty && !_busy
              ? () => _export(plan)
              : null,
          child: ButtonLabel(_busy ? 'Preparing…' : 'Export PDF'),
        ),
      ],
      children: <Widget>[
        AsyncContent<List<Product>>(
          value: products,
          loading: 'Reading the catalogue',
          height: 220,
          onRetry: () => ref.invalidate(productsProvider),
          builder: (List<Product> _) => AsyncContent<Set<String>>(
            value: stocked,
            loading: 'Checking what has moved',
            height: 220,
            onRetry: () => ref.invalidate(stockedProductIdsProvider(outletId)),
            builder: (Set<String> _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AppPanel(
                  title: 'Choose',
                  subtitle: 'Outlet and category decide what is on the sheet.',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Text('Outlet', style: theme.eyebrow),
                      const SizedBox(height: Space.sm),
                      ChoiceChips<String?>(
                        values: <String?>[
                          null,
                          for (final Outlet outlet in outlets) outlet.id,
                        ],
                        selected: outletId,
                        labelOf: (String? id) => id == null
                            ? 'All outlets'
                            : outlets.firstWhere((Outlet o) => o.id == id).name,
                        onChoose: (String? id) =>
                            setState(() => _outletId = id),
                      ),
                      if (categories.isNotEmpty) ...<Widget>[
                        const SizedBox(height: Space.lg),
                        Text('Category', style: theme.eyebrow),
                        const SizedBox(height: Space.sm),
                        ChoiceChips<String?>(
                          values: <String?>[null, ...categories],
                          selected: category,
                          labelOf: (String? value) => value ?? 'All categories',
                          onChoose: (String? value) =>
                              setState(() => _category = value),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: Space.lg),
                _Summary(plan: plan),
                const SizedBox(height: Space.lg),
                if (plan.isEmpty)
                  EmptyState(
                    title: 'Nothing to label yet',
                    body:
                        'No product here has a printable barcode and a stock '
                        'movement. Record a purchase or add a barcode, then '
                        'come back.',
                    icon: LucideIcons.tag,
                  )
                else
                  AppPanel(
                    title: 'Preview',
                    subtitle: plan.sheets == 1
                        ? 'A4 · ${plan.count} '
                              '${plan.count == 1 ? 'label' : 'labels'} on one '
                              'sheet.'
                        : 'A4 · the first of ${plan.sheets} sheets, '
                              '${plan.count} labels in all.',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: Space.md),
                      child: LabelSheetPreview(
                        products: plan.pages.first,
                        pageCount: plan.sheets,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<String> _categories(List<Product>? products) {
    final Set<String> seen = <String>{};
    for (final Product product in products ?? const <Product>[]) {
      final String? category = product.category?.trim();
      if (category != null && category.isNotEmpty) seen.add(category);
    }
    return seen.toList()..sort();
  }

  Future<void> _export(LabelPlan plan) async {
    setState(() => _busy = true);
    try {
      await shareLabels(
        plan: plan,
        businessName: ref.read(currentMembershipProvider)?.businessName,
      );
    } on Object catch (error) {
      if (!mounted) return;
      showAppToast(
        context,
        title: 'The sheet was not exported',
        description: '$error',
        destructive: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.plan});

  final LabelPlan plan;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'The sheet',
      subtitle: plan.isEmpty
          ? 'Nothing passes the rules above.'
          : 'One label per product, in name order.',
      child: MetricLedger(
        entries: <LedgerEntry>[
          LedgerEntry(
            label: 'Labels',
            value: '${plan.count}',
            memo: plan.count == 1 ? 'one product' : 'products',
          ),
          LedgerEntry(
            label: 'Sheets',
            value: '${plan.sheets}',
            memo: 'A4, $labelsPerSheet to a sheet',
          ),
          if (plan.notStocked > 0)
            LedgerEntry(
              label: 'Not stocked',
              value: '${plan.notStocked}',
              memo: 'never moved at this outlet',
            ),
          if (plan.noBarcode > 0)
            LedgerEntry(
              label: 'No barcode',
              value: '${plan.noBarcode}',
              memo: 'nothing a scanner could read',
            ),
          if (plan.inactive > 0)
            LedgerEntry(
              label: 'Inactive',
              value: '${plan.inactive}',
              memo: 'removed from the catalogue',
            ),
        ],
      ),
    );
  }
}
