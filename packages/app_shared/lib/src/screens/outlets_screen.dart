import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_row_button.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/data_table.dart';
import '../widgets/ui/dialog_close_button.dart';
import '../widgets/ui/field_semantics.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/skeleton.dart';

/// The shops in one business.
///
/// A business has one catalogue and one set of prices; an outlet is where the
/// stock and the takings are. Opening, renaming and closing a shop is an owner's
/// work, and so is moving stock between two of them.
class OutletsScreen extends ConsumerWidget {
  const OutletsScreen({required this.role, super.key});

  final BusinessRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Outlet>> outlets = ref.watch(outletsProvider);
    final bool owner = role == BusinessRole.owner;

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(outletsProvider.future),
        () => ref.read(stockLevelsProvider.future),
      ]),
      title: 'Outlets',
      subtitle:
          'Each outlet holds its own stock and takes its own sales. Prices are '
          'business-wide.',
      eyebrow: owner ? 'Owner' : 'Read only',
      actions: <Widget>[
        if (owner)
          ShadButton(
            height: 48,
            leading: const Icon(LucideIcons.plus, size: 15),
            onPressed: () => _openOutletForm(context),
            child: const ButtonLabel('Add outlet'),
          ),
      ],
      children: <Widget>[
        AsyncContent<List<Outlet>>(
          value: outlets,
          height: 260,
          skeleton: _OutletsLoading(owner: owner),
          onRetry: () => ref.invalidate(outletsProvider),
          builder: (List<Outlet> all) {
            if (all.isEmpty) {
              return const EmptyState(
                title: 'No outlets yet',
                body: 'Open the first shop in this business.',
                icon: LucideIcons.store,
              );
            }
            return _OutletList(outlets: all, owner: owner);
          },
        ),
      ],
    );
  }

  Future<void> _openOutletForm(BuildContext context, [Outlet? outlet]) {
    return showShadDialog<void>(
      context: context,
      builder: (BuildContext context) => _OutletFormDialog(outlet: outlet),
    );
  }
}

/// The shops panel before the outlet read answers.
///
/// The panel keeps its static title; the outlet rows take the same two shapes
/// as the real screen - a four-column table, or stacked rows when the width
/// cannot hold it.
class _OutletsLoading extends StatelessWidget {
  const _OutletsLoading({required this.owner});

  final bool owner;

  @override
  Widget build(BuildContext context) {
    return AppPanel(
      title: 'Shops in this business',
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          if (constraints.maxWidth < 720) {
            return Column(
              children: <Widget>[
                for (int i = 0; i < 3; i++) ...<Widget>[
                  if (i > 0)
                    const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                  _StackedOutletSkeleton(owner: owner),
                ],
              ],
            );
          }

          return AppTableSkeleton(
            minWidth: 720,
            rows: 3,
            columns: <AppColumn>[
              const AppColumn('Outlet', flex: 5),
              const AppColumn('Stock value', flex: 3, numeric: true),
              const AppColumn('Below reorder', flex: 3, numeric: true),
              if (owner) const AppColumn('', width: 168),
            ],
          );
        },
      ),
    );
  }
}

class _StackedOutletSkeleton extends StatelessWidget {
  const _StackedOutletSkeleton({required this.owner});

  final bool owner;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              const Expanded(child: SkeletonLine(width: 0.46, height: 12)),
              const SizedBox(width: Space.sm),
              if (owner) ...const <Widget>[
                SkeletonBox(width: 48, height: 48),
                SkeletonBox(width: 48, height: 48),
              ],
            ],
          ),
          const SizedBox(height: 2),
          const SkeletonLine(width: 0.34, height: 9),
          const SizedBox(height: 2),
          const SkeletonLine(width: 0.24, height: 9),
        ],
      ),
    );
  }
}

class _OutletList extends ConsumerWidget {
  const _OutletList({required this.outlets, required this.owner});

  final List<Outlet> outlets;
  final bool owner;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<OutletSnapshot> snapshots =
        ref.watch(outletComparisonProvider).value ?? const <OutletSnapshot>[];
    final Map<String, OutletSnapshot> byId = <String, OutletSnapshot>{
      for (final OutletSnapshot snapshot in snapshots)
        snapshot.outletId: snapshot,
    };

    return AppPanel(
      title: 'Shops in this business',
      eyebrow: outlets.length == 1 ? '1 outlet' : '${outlets.length} outlets',
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // Four columns do not fit a phone, and below the table's own minimum
          // a sideways scroll would hide the edit and transfer buttons, so the
          // row stacks instead.
          if (constraints.maxWidth < 720) {
            return Column(
              children: <Widget>[
                for (int i = 0; i < outlets.length; i++) ...<Widget>[
                  if (i > 0)
                    const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                  _stackedRow(
                    context: context,
                    theme: theme,
                    outlet: outlets[i],
                    data: byId[outlets[i].id],
                  ),
                ],
              ],
            );
          }

          return AppTable(
            minWidth: 720,
            columns: const <AppColumn>[
              AppColumn('Outlet', flex: 5),
              AppColumn('Stock value', flex: 3, numeric: true),
              AppColumn('Below reorder', flex: 3, numeric: true),
              AppColumn('', width: 168),
            ],
            rows: <List<Widget>>[
              for (final Outlet outlet in outlets)
                _row(
                  context: context,
                  theme: theme,
                  outlet: outlet,
                  data: byId[outlet.id],
                ),
            ],
          );
        },
      ),
    );
  }

  /// The same shop as a stacked row, for phones.
  Widget _stackedRow({
    required BuildContext context,
    required ShadThemeData theme,
    required Outlet outlet,
    required OutletSnapshot? data,
  }) {
    final bool low = (data?.lowStockCount ?? 0) > 0;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Flexible(
                child: Text(
                  outlet.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.bodyStrong,
                ),
              ),
              const SizedBox(width: Space.sm),
              if (!outlet.active)
                ShadBadge.secondary(child: const Text('Closed')),
              const Spacer(),
              if (owner && outlet.active) ...<Widget>[
                Semantics(
                  label: 'Move stock from ${outlet.name}',
                  child: ShadIconButton.ghost(
                    width: 48,
                    height: 48,
                    icon: Icon(
                      LucideIcons.arrowLeftRight,
                      size: 16,
                      color: theme.colorScheme.mutedForeground,
                    ),
                    onPressed: () => _openTransfer(context, outlet),
                  ),
                ),
                Semantics(
                  label: 'Edit ${outlet.name}',
                  child: ShadIconButton.ghost(
                    width: 48,
                    height: 48,
                    icon: Icon(
                      LucideIcons.pencil,
                      size: 16,
                      color: theme.colorScheme.mutedForeground,
                    ),
                    onPressed: () => _openForm(context, outlet),
                  ),
                ),
              ],
            ],
          ),
          Text(
            data == null
                ? 'Stock value unavailable'
                : '${formatPaise(data.stockValuePaise)} stock',
            style: theme.tiny,
          ),
          if (low) ...<Widget>[
            const SizedBox(height: 2),
            Text(
              '${data!.lowStockCount} below reorder',
              style: theme.tiny.copyWith(color: theme.dangerText),
            ),
          ],
        ],
      ),
    );
  }

  /// One table row: the shop, what the stock is worth, what is running low,
  /// then the two things an owner can do with it.
  List<Widget> _row({
    required BuildContext context,
    required ShadThemeData theme,
    required Outlet outlet,
    required OutletSnapshot? data,
  }) {
    final bool low = (data?.lowStockCount ?? 0) > 0;

    return <Widget>[
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Flexible(
                child: Text(
                  outlet.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.bodyStrong,
                ),
              ),
              const SizedBox(width: Space.sm),
              if (!outlet.active)
                ShadBadge.secondary(child: const Text('Closed')),
            ],
          ),
          if (outlet.address case final String address)
            Text(
              address,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.tiny,
            ),
        ],
      ),
      Text(
        data == null ? '—' : formatPaise(data.stockValuePaise),
        style: theme.figure,
      ),
      Text(
        data == null ? '—' : '${data.lowStockCount}',
        style: low
            ? theme.figure.copyWith(color: theme.dangerText)
            : theme.figure,
      ),
      if (owner && outlet.active)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ShadButton.outline(
              height: 40,
              leading: const Icon(LucideIcons.arrowLeftRight, size: 15),
              onPressed: () => _openTransfer(context, outlet),
              child: const ButtonLabel('Transfer'),
            ),
            const SizedBox(width: Space.xs),
            Semantics(
              label: 'Edit ${outlet.name}',
              child: ShadIconButton.ghost(
                width: 40,
                height: 40,
                icon: Icon(
                  LucideIcons.pencil,
                  size: 16,
                  color: theme.colorScheme.mutedForeground,
                ),
                onPressed: () => _openForm(context, outlet),
              ),
            ),
          ],
        )
      else
        const SizedBox.shrink(),
    ];
  }

  Future<void> _openForm(BuildContext context, Outlet outlet) {
    return showShadDialog<void>(
      context: context,
      builder: (BuildContext context) => _OutletFormDialog(outlet: outlet),
    );
  }

  Future<void> _openTransfer(BuildContext context, Outlet from) {
    return showShadDialog<void>(
      context: context,
      builder: (BuildContext context) => _TransferDialog(from: from),
    );
  }
}

class _OutletFormDialog extends ConsumerStatefulWidget {
  const _OutletFormDialog({this.outlet});

  final Outlet? outlet;

  @override
  ConsumerState<_OutletFormDialog> createState() => _OutletFormDialogState();
}

class _OutletFormDialogState extends ConsumerState<_OutletFormDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.outlet?.name ?? '',
  );
  late final TextEditingController _address = TextEditingController(
    text: widget.outlet?.address ?? '',
  );
  bool _active = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _active = widget.outlet?.active ?? true;
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the outlet a name.');
      return;
    }

    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final TenancyRepository repo = ref.read(tenancyRepositoryProvider);
      final String? address = _address.text.trim().isEmpty
          ? null
          : _address.text.trim();

      if (widget.outlet == null) {
        await repo.addOutlet(
          businessId: businessId,
          name: name,
          address: address,
        );
      } else {
        await repo.updateOutlet(
          widget.outlet!.id,
          name: name,
          address: address,
          active: _active,
        );
      }

      refreshBusiness(ref);
      if (mounted) Navigator.of(context).pop();
    } on TenancyFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool creating = widget.outlet == null;

    return ShadDialog(
      title: Semantics(
        header: true,
        child: Text(creating ? 'Add an outlet' : 'Edit outlet'),
      ),
      description: Text(
        creating
            ? 'Stock and sales are counted here from the first day.'
            : 'Closing an outlet keeps its history and hides it from the till.',
      ),
      constraints: const BoxConstraints(maxWidth: 420),
      closeIcon: const DialogCloseButton(),
      closeIconPosition: ShadPosition.directional(
        top: 8,
        end: 8,
        textDirection: Directionality.of(context),
      ),
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
        ShadButton(
          height: 48,
          onPressed: _busy ? null : _submit,
          child: ButtonLabel(creating ? 'Open outlet' : 'Save'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          FieldSemantics(
            label: 'Outlet name',
            child: ShadInput(
              controller: _name,
              placeholder: const Text('Outlet name'),
              enabled: !_busy,
            ),
          ),
          const SizedBox(height: Space.sm),
          FieldSemantics(
            label: 'Address',
            child: ShadInput(
              controller: _address,
              placeholder: const Text('Address (optional)'),
              enabled: !_busy,
              onSubmitted: (_) => _submit(),
            ),
          ),
          if (!creating) ...<Widget>[
            const SizedBox(height: Space.md),
            MergeSemantics(
              child: Semantics(
                label: 'Outlet is open',
                child: ShadSwitch(
                  value: _active,
                  onChanged: _busy
                      ? null
                      : (bool value) => setState(() => _active = value),
                ),
              ),
            ),
            const SizedBox(height: Space.xs),
            Text(
              _active
                  ? 'Open: it appears at the till and in reports.'
                  : 'Closed: history stays, but nobody can sell from it.',
              style: theme.tiny,
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _TransferDialog extends ConsumerStatefulWidget {
  const _TransferDialog({required this.from});

  final Outlet from;

  @override
  ConsumerState<_TransferDialog> createState() => _TransferDialogState();
}

class _TransferDialogState extends ConsumerState<_TransferDialog> {
  final TextEditingController _search = TextEditingController();
  final TextEditingController _qty = TextEditingController(text: '1');
  final TextEditingController _note = TextEditingController();
  String _query = '';
  Product? _product;
  String? _toOutletId;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_product == null) {
      setState(() => _error = 'Pick the product to move.');
      return;
    }
    if (_toOutletId == null) {
      setState(() => _error = 'Pick the outlet it is going to.');
      return;
    }
    final double? qty = double.tryParse(_qty.text.trim());
    if (qty == null || qty <= 0) {
      setState(() => _error = 'Enter a quantity above zero.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      await ref
          .read(tenancyRepositoryProvider)
          .transferStock(
            productId: _product!.id,
            fromOutlet: widget.from.id,
            toOutlet: _toOutletId!,
            qty: qty,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
          );
      refreshBusiness(ref);
      if (mounted) Navigator.of(context).pop();
    } on TenancyFailure catch (failure) {
      if (mounted) setState(() => _error = failure.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final List<Outlet> outlets =
        ref.watch(outletsProvider).value ?? const <Outlet>[];
    final List<Outlet> targets = outlets
        .where((Outlet outlet) => outlet.id != widget.from.id && outlet.active)
        .toList();
    final List<Product> products =
        ref.watch(productsProvider).value ?? const <Product>[];
    final List<StockLevel> stock =
        ref.watch(stockLevelsProvider).value ?? const <StockLevel>[];
    final Map<String, double> here = <String, double>{
      for (final StockLevel level in stock)
        if (level.outletId == widget.from.id) level.productId: level.qty,
    };
    final List<Product> shown =
        (products
              .where((Product product) => product.active)
              .where(
                (Product product) =>
                    _query.isEmpty ||
                    product.name.toLowerCase().contains(_query) ||
                    product.sku.toLowerCase().contains(_query),
              )
              .toList())
          ..sort(
            (Product a, Product b) =>
                (here[b.id] ?? 0).compareTo(here[a.id] ?? 0),
          );

    return ShadDialog(
      title: Semantics(header: true, child: const Text('Move stock')),
      description: Text('From ${widget.from.name} to another outlet.'),
      constraints: const BoxConstraints(maxWidth: 520),
      closeIcon: const DialogCloseButton(),
      closeIconPosition: ShadPosition.directional(
        top: 8,
        end: 8,
        textDirection: Directionality.of(context),
      ),
      scrollable: true,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
        ShadButton(
          height: 48,
          onPressed: _busy || targets.isEmpty ? null : _submit,
          child: ButtonLabel(_busy ? 'Moving…' : 'Move stock'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text('Product', style: theme.eyebrow),
          const SizedBox(height: Space.sm),
          ShadInput(
            controller: _search,
            leading: const Icon(LucideIcons.search, size: 15),
            placeholder: const Text('Search name or SKU'),
            onChanged: (String value) =>
                setState(() => _query = value.trim().toLowerCase()),
          ),
          const SizedBox(height: Space.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 200),
            child: SingleChildScrollView(
              child: Column(
                children: <Widget>[
                  for (final Product product in shown)
                    AppRowButton(
                      minHeight: 48,
                      selected: _product?.id == product.id,
                      onPressed: _busy
                          ? null
                          : () => setState(() => _product = product),
                      child: Row(
                        children: <Widget>[
                          Icon(
                            _product?.id == product.id
                                ? LucideIcons.circleCheck
                                : LucideIcons.circle,
                            size: 16,
                            color: _product?.id == product.id
                                ? theme.colorScheme.primary
                                : theme.colorScheme.mutedForeground,
                          ),
                          const SizedBox(width: Space.sm),
                          Expanded(
                            child: Text(
                              product.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.start,
                              style: theme.body,
                            ),
                          ),
                          Text(
                            '${formatQty(here[product.id] ?? 0)} here',
                            style: theme.tiny,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          Text('To', style: theme.eyebrow),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: <Widget>[
              for (final Outlet outlet in targets)
                outlet.id == _toOutletId
                    ? ShadButton.secondary(
                        height: 48,
                        onPressed: () {},
                        child: ButtonLabel(outlet.name),
                      )
                    : ShadButton.outline(
                        height: 48,
                        onPressed: _busy
                            ? null
                            : () => setState(() => _toOutletId = outlet.id),
                        child: ButtonLabel(outlet.name),
                      ),
            ],
          ),
          if (targets.isEmpty) ...<Widget>[
            const SizedBox(height: Space.sm),
            Text(
              'Open a second outlet first: stock moves between two shops in the '
              'same business.',
              style: theme.muted,
            ),
          ] else ...<Widget>[
            const SizedBox(height: Space.md),
            Row(
              children: <Widget>[
                Expanded(
                  child: FieldSemantics(
                    label: 'Quantity',
                    child: ShadInput(
                      controller: _qty,
                      placeholder: const Text('Quantity'),
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      enabled: !_busy,
                    ),
                  ),
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  flex: 2,
                  child: FieldSemantics(
                    label: 'Note',
                    child: ShadInput(
                      controller: _note,
                      placeholder: const Text('Note (optional)'),
                      enabled: !_busy,
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (_error != null) ...<Widget>[
            const SizedBox(height: Space.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
