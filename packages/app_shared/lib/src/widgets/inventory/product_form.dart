import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../tenancy/tenancy_repository.dart';
import '../../theme/app_theme.dart';
import '../ui/app_back_button.dart';
import '../ui/app_surface.dart';
import '../ui/app_toast.dart';
import '../ui/button_label.dart';
import '../ui/field_semantics.dart';
import '../ui/page_scaffold.dart';
import 'barcode_scan_button.dart';
import 'outlet_choice.dart';

/// The full page around [ProductForm].
class ProductFormPage extends StatelessWidget {
  const ProductFormPage({this.product, super.key});

  /// Null adds a product; a product edits it.
  final Product? product;

  @override
  Widget build(BuildContext context) {
    final bool creating = product == null;

    return PageScaffold(
      leading: const AppBackButton(),
      title: creating ? 'Add a product' : 'Edit product',
      subtitle:
          'One price for every outlet. Stock is counted outlet by outlet, so '
          'the opening count asks where the goods are.',
      children: <Widget>[ProductForm(product: product)],
    );
  }
}

/// The fields for one product, and the one button that saves them.
///
/// An owner writes straight to the catalogue. An employee sends the same
/// values as a change request; when the product is new, the opening stock rides
/// along in that request so one approval creates the product and its first
/// movement together.
class ProductForm extends ConsumerStatefulWidget {
  const ProductForm({this.product, super.key});

  final Product? product;

  @override
  ConsumerState<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends ConsumerState<ProductForm> {
  late final TextEditingController _name = TextEditingController(
    text: widget.product?.name ?? '',
  );
  late final TextEditingController _unit = TextEditingController(
    text: widget.product?.unit ?? 'pc',
  );
  late final TextEditingController _price = TextEditingController(
    text: widget.product == null ? '' : _rupees(widget.product!.pricePaise),
  );
  late final TextEditingController _cost = TextEditingController(
    text: widget.product == null ? '' : _rupees(widget.product!.costPaise),
  );
  late final TextEditingController _reorder = TextEditingController(
    text: widget.product == null
        ? '0'
        : formatQty(widget.product!.reorderPoint),
  );
  late final TextEditingController _category = TextEditingController(
    text: widget.product?.category ?? '',
  );
  late final TextEditingController _barcode = TextEditingController(
    text: widget.product?.barcode ?? '',
  );
  final TextEditingController _opening = TextEditingController();
  String? _openingOutletId;
  String? _createdProductId;
  bool _busy = false;
  String? _error;

  static String _rupees(int paise) =>
      paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

  @override
  void dispose() {
    _name.dispose();
    _unit.dispose();
    _price.dispose();
    _cost.dispose();
    _reorder.dispose();
    _category.dispose();
    _barcode.dispose();
    _opening.dispose();
    super.dispose();
  }

  List<Outlet> _activeOutlets(AsyncValue<List<Outlet>> value) =>
      (value.value ?? const <Outlet>[])
          .where((Outlet outlet) => outlet.active)
          .toList();

  String? _chosenOutlet(List<Outlet> outlets) =>
      _openingOutletId ?? (outlets.length == 1 ? outlets.first.id : null);

  Future<void> _submit() async {
    if (_busy) return;

    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'A product needs a name.');
      return;
    }

    final int? price = _paise(_price.text);
    final int? cost = _paise(_cost.text);
    final double? reorder = double.tryParse(_reorder.text.trim());
    if (price == null || cost == null) {
      setState(() => _error = 'Enter the selling price and the cost price.');
      return;
    }
    if (reorder == null || reorder < 0) {
      setState(() => _error = 'The reorder point must be zero or more.');
      return;
    }

    final bool creating = widget.product == null;
    final List<Outlet> outlets = _activeOutlets(ref.read(outletsProvider));
    final String? openingOutlet = _chosenOutlet(outlets);
    double opening = 0;
    if (creating && _opening.text.trim().isNotEmpty) {
      final double? parsed = double.tryParse(_opening.text.trim());
      if (parsed == null || parsed < 0) {
        setState(() => _error = 'Opening stock must be zero or more.');
        return;
      }
      opening = parsed;
      if (opening > 0 && openingOutlet == null) {
        setState(() => _error = 'Pick the outlet the opening stock is at.');
        return;
      }
    }

    final String? businessId = ref.read(businessIdProvider);
    final bool owner = ref.read(roleProvider) == BusinessRole.owner;
    if (businessId == null) return;

    final ProductDraft draft = ProductDraft(
      name: name,
      unit: _unit.text.trim().isEmpty ? 'pc' : _unit.text.trim(),
      costPaise: cost,
      pricePaise: price,
      reorderPoint: reorder,
      category: _category.text.trim().isEmpty ? null : _category.text.trim(),
      barcode: _barcode.text.trim().isEmpty ? null : _barcode.text.trim(),
    );

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final TenancyRepository repo = ref.read(tenancyRepositoryProvider);
      final Product? existing = widget.product;

      if (owner) {
        if (existing == null) {
          // If the product was created before the stock call failed, the retry
          // only records the stock: inserting again would duplicate the item.
          _createdProductId ??= await repo.createProduct(
            businessId: businessId,
            draft: draft,
          );
          if (opening > 0 && openingOutlet != null) {
            await repo.recordStock(
              businessId: businessId,
              outletId: openingOutlet,
              productId: _createdProductId!,
              kind: 'purchase',
              qty: opening,
              note: 'Opening stock',
            );
          }
        } else {
          await repo.updateProduct(existing.id, draft);
        }
      } else {
        await repo.requestProductChange(
          businessId: businessId,
          kind: creating ? ChangeKind.add : ChangeKind.edit,
          productId: creating ? null : existing?.id,
          draft: draft,
          openingStock: creating && opening > 0 && openingOutlet != null
              ? OpeningStock(outletId: openingOutlet, qty: opening)
              : null,
        );
      }

      refreshBusiness(ref);
      if (!mounted) return;
      showAppToast(
        context,
        title: owner ? 'Saved' : 'Sent for approval',
        description: owner
            ? creating
                  ? '$name is in the catalogue.'
                  : '$name is updated.'
            : 'An owner will decide on $name.',
      );
      // A new product has no page of its own yet, so saving returns to the
      // catalogue; an edit returns to the product it changed.
      context.go(
        widget.product == null
            ? AppPath.inventory
            : AppPath.product(widget.product!.id),
      );
    } on TenancyFailure catch (failure) {
      if (!mounted) return;
      setState(
        () => _error = _createdProductId == null
            ? failure.message
            : 'The product is saved, but its stock was not recorded: '
                  '${failure.message} Save again to retry the stock.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static int? _paise(String raw) {
    final double? rupees = double.tryParse(raw.trim());
    if (rupees == null || rupees < 0) return null;
    return (rupees * 100).round();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool owner = ref.watch(roleProvider) == BusinessRole.owner;
    final bool creating = widget.product == null;
    final List<Outlet> outlets = _activeOutlets(ref.watch(outletsProvider));
    final String? openingOutlet = _chosenOutlet(outlets);

    return AppSurface(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          FieldSemantics(
            label: 'Product name',
            child: ShadInput(
              controller: _name,
              placeholder: const Text('Product name'),
              enabled: !_busy,
            ),
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: FieldSemantics(
                  label: 'Selling price in rupees',
                  child: ShadInput(
                    controller: _price,
                    placeholder: const Text('Price ₹'),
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
                child: FieldSemantics(
                  label: 'Cost price in rupees',
                  child: ShadInput(
                    controller: _cost,
                    placeholder: const Text('Cost ₹'),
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
            ],
          ),
          const SizedBox(height: Space.sm),
          Row(
            children: <Widget>[
              Expanded(
                child: FieldSemantics(
                  label: 'Unit',
                  child: ShadInput(
                    controller: _unit,
                    placeholder: const Text('Unit (pc, kg)'),
                    enabled: !_busy,
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: FieldSemantics(
                  label: 'Reorder point',
                  child: ShadInput(
                    controller: _reorder,
                    placeholder: const Text('Reorder at'),
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    enabled: !_busy,
                  ),
                ),
              ),
            ],
          ),
          if (creating) ...<Widget>[
            const SizedBox(height: Space.lg),
            Text('Opening stock', style: theme.eyebrow),
            const SizedBox(height: Space.sm),
            OutletChoice(
              outlets: outlets,
              selectedId: openingOutlet,
              enabled: !_busy,
              onSelected: (String id) => setState(() => _openingOutletId = id),
            ),
            const SizedBox(height: Space.sm),
            FieldSemantics(
              label: 'Opening stock quantity',
              child: ShadInput(
                controller: _opening,
                placeholder: const Text('Opening stock'),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                enabled: !_busy,
              ),
            ),
            const SizedBox(height: Space.xs),
            Text(
              owner
                  ? 'How many are on the shelf right now. Leave it blank to '
                        'record stock later.'
                  : 'The opening stock travels with this proposal, so one '
                        'approval adds the product and its first stock.',
              style: theme.tiny,
            ),
          ],
          const SizedBox(height: Space.sm),
          FieldSemantics(
            label: 'Category',
            child: ShadInput(
              controller: _category,
              placeholder: const Text('Category (optional)'),
              enabled: !_busy,
            ),
          ),
          const SizedBox(height: Space.sm),
          BarcodeField(controller: _barcode, enabled: !_busy),
          if (_error != null) ...<Widget>[
            const SizedBox(height: Space.md),
            Semantics(
              liveRegion: true,
              child: Text(
                _error!,
                style: theme.body.copyWith(color: theme.dangerText),
              ),
            ),
          ],
          const SizedBox(height: Space.lg),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            alignment: WrapAlignment.end,
            children: <Widget>[
              ShadButton.outline(
                height: 48,
                onPressed: _busy
                    ? null
                    : () => context.go(
                        widget.product == null
                            ? AppPath.inventory
                            : AppPath.product(widget.product!.id),
                      ),
                child: const ButtonLabel('Cancel'),
              ),
              ShadButton(
                height: 48,
                onPressed: _busy ? null : _submit,
                child: ButtonLabel(
                  _busy
                      ? 'Saving…'
                      : owner
                      ? 'Save'
                      : 'Send for approval',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
