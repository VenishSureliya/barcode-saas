import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../feedback.dart';
import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../theme/motion.dart';
import '../widgets/ui/app_dialog.dart';
import '../widgets/ui/app_field.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_row_button.dart';
import '../widgets/ui/app_text_field.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/data_table.dart';
import '../widgets/ui/field_semantics.dart';
import '../widgets/ui/loading_trace.dart';

/// The shops section of Manage.
///
/// A business has one catalogue and one set of prices; an outlet is where the
/// stock and the takings are. Opening, renaming and closing a shop is an owner's
/// work, and so is moving stock between two of them.
class OutletsSection extends ConsumerWidget {
  const OutletsSection({required this.role, super.key});

  final BusinessRole role;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<Outlet>> outlets = ref.watch(outletsProvider);
    final bool owner = role == BusinessRole.owner;

    return AsyncContent<List<Outlet>>(
      value: outlets,
      height: 260,
      loading: 'Reading your outlets',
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
    );
  }
}

/// Opens the form that creates or edits an outlet. Shared by the Manage page's
/// Add outlet action and the row controls.
Future<void> openOutletForm(BuildContext context, [Outlet? outlet]) {
  return showAppDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (BuildContext context) =>
        PopScope(canPop: false, child: _OutletFormDialog(outlet: outlet)),
  );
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
                    Container(height: 1, color: theme.colorScheme.border),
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
        // The track is fixed, but the label is not: at large text the two
        // controls wrap onto a second line instead of running past the cell.
        Wrap(
          spacing: Space.xs,
          runSpacing: Space.xs,
          children: <Widget>[
            ShadButton.outline(
              height: AppTheme.controlHeight,
              leading: const Icon(LucideIcons.arrowLeftRight, size: 15),
              onPressed: () => _openTransfer(context, outlet),
              child: const ButtonLabel('Transfer'),
            ),
            Semantics(
              label: 'Edit ${outlet.name}',
              child: ShadIconButton.ghost(
                width: AppTheme.controlHeight,
                height: AppTheme.controlHeight,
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

  Future<void> _openForm(BuildContext context, Outlet outlet) =>
      openOutletForm(context, outlet);

  Future<void> _openTransfer(BuildContext context, Outlet from) {
    return showAppDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) =>
          PopScope(canPop: false, child: _TransferDialog(from: from)),
    );
  }
}

/// A button label with a quiet pulse while the action is in flight.
class _BusyButtonLabel extends StatelessWidget {
  const _BusyButtonLabel({
    required this.busy,
    required this.label,
    required this.color,
  });

  final bool busy;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Flexible(
      fit: FlexFit.loose,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.center,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (busy) ...<Widget>[
              BusyDots(size: 4, color: color),
              const SizedBox(width: Space.sm),
            ],
            Text(label, maxLines: 1, softWrap: false),
          ],
        ),
      ),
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
  final FocusNode _nameFocus = FocusNode();
  bool _active = true;
  bool _busy = false;
  String? _nameError;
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
    _nameFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() {
        _nameError = 'Give the outlet a name.';
        _error = null;
      });
      _nameFocus.requestFocus();
      return;
    }

    final String? businessId = ref.read(businessIdProvider);
    if (businessId == null) return;

    setState(() {
      _busy = true;
      _nameError = null;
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
      if (!mounted) return;
      showAppToast(
        context,
        title: widget.outlet == null ? 'Outlet added' : 'Outlet saved',
        description: widget.outlet == null
            ? '$name is ready for stock and sales.'
            : '$name is updated.',
        tone: AppToastTone.success,
      );
      Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool creating = widget.outlet == null;

    return AppDialog(
      title: Semantics(
        header: true,
        child: Text(creating ? 'Add an outlet' : 'Edit outlet'),
      ),
      description: Text(
        creating
            ? 'Stock and sales are counted here from the first day.'
            : 'Closing an outlet keeps its history and hides it from the till.',
      ),
      maxWidth: 420,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          enabled: !_busy,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
        ShadButton(
          height: 48,
          enabled: !_busy,
          onPressed: _busy ? null : _submit,
          child: _BusyButtonLabel(
            busy: _busy,
            label: _busy
                ? (creating ? 'Opening outlet…' : 'Saving…')
                : (creating ? 'Open outlet' : 'Save'),
            color: theme.colorScheme.primaryForeground,
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppTextField(
            label: 'Outlet name',
            controller: _name,
            focusNode: _nameFocus,
            error: _nameError,
            placeholder: 'e.g. Main Road',
            enabled: !_busy,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_nameError != null || _error != null) {
                setState(() {
                  _nameError = null;
                  _error = null;
                });
              }
            },
          ),
          const SizedBox(height: Space.md),
          AppTextField(
            label: 'Address (optional)',
            controller: _address,
            placeholder: 'e.g. 12 Main Road',
            enabled: !_busy,
            textInputAction: TextInputAction.done,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
          ),
          if (!creating) ...<Widget>[
            const SizedBox(height: Space.md),
            MergeSemantics(
              child: Semantics(
                label: 'Outlet is open',
                child: ShadSwitch(
                  value: _active,
                  duration: Motion.of(context, Motion.fast),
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
  final FocusNode _productFocus = FocusNode();
  final FocusNode _qtyFocus = FocusNode();
  String _query = '';
  Product? _product;
  String? _toOutletId;
  bool _busy = false;
  String? _productError;
  String? _toError;
  String? _qtyError;
  String? _error;

  @override
  void dispose() {
    _search.dispose();
    _qty.dispose();
    _note.dispose();
    _productFocus.dispose();
    _qtyFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    if (_product == null) {
      setState(() {
        _productError = 'Pick the product to move.';
        _toError = null;
        _qtyError = null;
        _error = null;
      });
      _productFocus.requestFocus();
      return;
    }
    if (_toOutletId == null) {
      setState(() {
        _productError = null;
        _toError = 'Pick the outlet it is going to.';
        _qtyError = null;
        _error = null;
      });
      return;
    }
    final double? qty = double.tryParse(_qty.text.trim());
    if (qty == null || qty <= 0) {
      setState(() {
        _productError = null;
        _toError = null;
        _qtyError = 'Enter a quantity above zero.';
        _error = null;
      });
      _qtyFocus.requestFocus();
      return;
    }

    setState(() {
      _busy = true;
      _productError = null;
      _toError = null;
      _qtyError = null;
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
      if (!mounted) return;
      showAppToast(
        context,
        title: 'Stock moved',
        description:
            '${formatQty(qty)} ${_product!.unit} of ${_product!.name} went to '
            'the other outlet.',
        tone: AppToastTone.success,
      );
      Navigator.of(context).pop();
    } on Object catch (error) {
      if (mounted) setState(() => _error = failureMessage(error));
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
                    (product.barcode?.toLowerCase().contains(_query) ?? false),
              )
              .toList())
          ..sort(
            (Product a, Product b) =>
                (here[b.id] ?? 0).compareTo(here[a.id] ?? 0),
          );

    return AppDialog(
      title: Semantics(header: true, child: const Text('Move stock')),
      description: Text('From ${widget.from.name} to another outlet.'),
      maxWidth: 520,
      actions: <Widget>[
        ShadButton.outline(
          height: 48,
          enabled: !_busy,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const ButtonLabel('Cancel'),
        ),
        ShadButton(
          height: 48,
          enabled: !_busy && targets.isNotEmpty,
          onPressed: _busy || targets.isEmpty ? null : _submit,
          child: _BusyButtonLabel(
            busy: _busy,
            label: _busy ? 'Moving stock…' : 'Move stock',
            color: theme.colorScheme.primaryForeground,
          ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          AppField(
            label: 'Product search',
            error: _productError,
            child: FieldSemantics(
              label: 'Product search',
              child: ShadInput(
                controller: _search,
                focusNode: _productFocus,
                enabled: !_busy,
                leading: const Icon(LucideIcons.search, size: 15),
                placeholder: const ExcludeSemantics(
                  child: Text('Search name or barcode'),
                ),
                decoration: _productError == null
                    ? null
                    : const ShadDecoration(hasError: true),
                onChanged: (String value) => setState(() {
                  _query = value.trim().toLowerCase();
                  _productError = null;
                  _error = null;
                }),
              ),
            ),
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
                          : () => setState(() {
                              _product = product;
                              _productError = null;
                              _error = null;
                            }),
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
          AppField(
            label: 'To',
            error: _toError,
            child: targets.isEmpty
                ? Text(
                    'Open a second outlet first: stock moves between two shops '
                    'in the same business.',
                    style: theme.muted,
                  )
                : Semantics(
                    container: true,
                    label: 'To',
                    explicitChildNodes: true,
                    child: ChoiceChips<String>(
                      values: <String>[
                        for (final Outlet outlet in targets) outlet.id,
                      ],
                      selected: _toOutletId ?? '',
                      labelOf: (String id) => targets
                          .firstWhere((Outlet outlet) => outlet.id == id)
                          .name,
                      onChoose: _busy
                          ? (String _) {}
                          : (String id) => setState(() {
                              _toOutletId = id;
                              _toError = null;
                              _error = null;
                            }),
                    ),
                  ),
          ),
          if (targets.isNotEmpty) ...<Widget>[
            const SizedBox(height: Space.md),
            LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool stacked =
                    constraints.maxWidth < 420 ||
                    MediaQuery.textScalerOf(context).scale(14) > 19;
                final Widget qty = AppTextField(
                  label: 'Quantity',
                  controller: _qty,
                  focusNode: _qtyFocus,
                  error: _qtyError,
                  placeholder: 'e.g. 1',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                  enabled: !_busy,
                  onChanged: (_) {
                    if (_qtyError != null || _error != null) {
                      setState(() {
                        _qtyError = null;
                        _error = null;
                      });
                    }
                  },
                );
                final Widget note = AppTextField(
                  label: 'Note (optional)',
                  controller: _note,
                  placeholder: 'e.g. Morning transfer',
                  enabled: !_busy,
                );
                if (stacked) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      qty,
                      const SizedBox(height: Space.md),
                      note,
                    ],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(child: qty),
                    const SizedBox(width: Space.md),
                    Expanded(flex: 2, child: note),
                  ],
                );
              },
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
