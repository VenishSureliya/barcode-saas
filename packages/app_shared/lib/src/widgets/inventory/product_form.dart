import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../feedback.dart';
import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../../tenancy/tenancy_repository.dart';
import '../../theme/app_theme.dart';
import '../ui/app_back_button.dart';
import '../ui/app_text_field.dart';
import '../ui/app_toast.dart';
import '../ui/button_label.dart';
import '../ui/choice_field.dart';
import '../ui/name_prompt.dart';
import '../ui/page_scaffold.dart';
import '../ui/qty_stepper.dart';
import 'barcode_prompt.dart';
import 'barcode_scan_button.dart';
import 'barcode_scanner_page.dart';
import 'product_prefs.dart';
import 'stock_by_outlet.dart';

/// The full page around [ProductForm].
class ProductFormPage extends StatelessWidget {
  const ProductFormPage({this.product, super.key});

  /// Null adds a product; a product edits it.
  final Product? product;

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      leading: const AppBackButton(),
      gutter: Space.xl,
      children: <Widget>[ProductForm(product: product)],
    );
  }
}

/// The keys the form's controls answer to, so a test names a field without
/// depending on what its label happens to say this month.
const Key productNameKey = Key('product-name');
const Key productCategoryKey = Key('product-category');
const Key productSellingPriceKey = Key('product-selling-price');
const Key productPurchaseCostKey = Key('product-purchase-cost');
const Key productUnitKey = Key('product-unit');
const Key productReorderPointKey = Key('product-reorder-point');
const Key productBarcodeKey = Key('product-barcode');

/// The opening-stock row for one shop. The form has a row per outlet, so the
/// key needs to say which one.
Key productOpeningStockKey(String outletId) => StockByOutlet.rowKey(outletId);

/// The fields for one product, and the one button that saves them.
///
/// An owner writes straight to the catalogue. An employee sends the same
/// values as a change request; when the product is new, the opening stock rides
/// along in that request so one approval creates the product and its first
/// movement together.
///
/// The form is deliberately not a card. A product is eight answers, and a box
/// drawn around them only competes with the boxes the person is actually
/// filling in.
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
  late final TextEditingController _barcode = TextEditingController(
    text: widget.product?.barcode ?? '',
  );

  /// The count per shop, keyed by outlet id. Created on first use, because the
  /// outlets arrive with the page's data rather than with the widget.
  final Map<String, TextEditingController> _opening =
      <String, TextEditingController>{};

  /// Outlet ids whose opening stock is already recorded, so a retry after a
  /// half-finished save does not count the same shelf twice.
  final Set<String> _recordedOpening = <String>{};

  TextEditingController _openingFor(String outletId) =>
      _opening.putIfAbsent(outletId, () => TextEditingController(text: '0'));

  /// The unit is chosen, not typed, so it is a value rather than a controller.
  late String _unit = widget.product?.unit ?? 'pc';
  late String? _category = widget.product?.category;
  String? _createdProductId;
  bool _busy = false;
  String? _error;

  static String _rupees(int paise) =>
      paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    _cost.dispose();
    _reorder.dispose();
    _barcode.dispose();
    for (final TextEditingController controller in _opening.values) {
      controller.dispose();
    }
    super.dispose();
  }

  List<Outlet> _activeOutlets(AsyncValue<List<Outlet>> value) =>
      (value.value ?? const <Outlet>[])
          .where((Outlet outlet) => outlet.active)
          .toList();

  /// Every code already in the catalogue, so a new one cannot repeat it.
  Set<String> _takenBarcodes() => <String>{
    for (final Product product
        in ref.read(productsProvider).value ?? const <Product>[])
      if (product.barcode case final String barcode) barcode,
  };

  /// Adds the current value to a list the catalogue already suggests, so a
  /// word this form just added is also one it can show as chosen.
  List<String> _withChoice(List<String> options, String? choice) {
    if (choice == null || options.contains(choice)) return options;
    return <String>[
      ...options,
      choice,
    ]..sort((String a, String b) => a.toLowerCase().compareTo(b.toLowerCase()));
  }

  Future<void> _addCategory() async {
    final WordPromptResult? answer = await showWordPrompt(
      context,
      title: 'New category',
      label: 'Category name',
      confirmLabel: 'Add category',
      hint: 'A group or a brand, for example: Dairy, Stationery, Amul.',
      placeholder: 'e.g. Stationery',
    );
    if (answer == null || !mounted) return;
    setState(() => _category = answer.word);
  }

  Future<void> _addUnit() async {
    final WordPromptResult? answer = await showWordPrompt(
      context,
      title: 'New unit',
      label: 'Unit name',
      confirmLabel: 'Add unit',
      hint: 'How you sell it, for example: tray, roll, bundle.',
      placeholder: 'e.g. tray',
      offerConfigure: true,
    );
    if (answer == null || !mounted) return;
    setState(() => _unit = answer.word);
    if (answer.configure) {
      showAppToast(
        context,
        title: 'Unit added',
        description:
            'How many pieces a ${answer.word} holds can be set up later, '
            'once units get their own page.',
        tone: AppToastTone.info,
      );
    }
  }

  /// A barcode for a product that has none: made here, or read off the packet.
  ///
  /// Returns null when the person backed out, which cancels the save - the
  /// form does not quietly leave a product without a code.
  Future<String?> _settleBarcode(String name) async {
    final ProductPrefs prefs = ref.read(productPrefsProvider);
    final bool always = await prefs.autoBarcode();
    if (!mounted) return null;

    if (!always) {
      final BarcodePromptResult? answer = await showMissingBarcodePrompt(
        context,
        productName: name,
        always: always,
      );
      if (answer == null || !mounted) return null;

      await prefs.setAutoBarcode(answer.always);
      if (!mounted) return null;

      if (answer.answer == BarcodeAnswer.scan) {
        final String? code = await showBarcodeScanner(context);
        final String trimmed = code?.trim() ?? '';
        return trimmed.isEmpty ? null : trimmed;
      }
    }

    return generateBarcode(taken: _takenBarcodes());
  }

  Future<void> _submit() async {
    if (_busy) return;

    final String name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Give the product a name.');
      return;
    }

    final int? price = _paise(_price.text);
    if (price == null) {
      setState(() => _error = 'Enter how much you sell it for.');
      return;
    }

    final int? cost = _paise(_cost.text);
    if (cost == null) {
      setState(() => _error = 'Enter what you paid for it.');
      return;
    }

    final double? reorder = double.tryParse(_reorder.text.trim());
    if (reorder == null || reorder < 0) {
      setState(() => _error = 'The reorder point must be zero or more.');
      return;
    }

    final bool creating = widget.product == null;
    final List<Outlet> outlets = _activeOutlets(ref.read(outletsProvider));
    // Where the goods start out, one count per shop. Only counts above zero
    // become movements, so a form left at zero records nothing.
    final Map<String, double> opening = <String, double>{};
    if (creating) {
      for (final Outlet outlet in outlets) {
        final String raw = _openingFor(outlet.id).text.trim();
        if (raw.isEmpty) continue;
        final double? parsed = double.tryParse(raw);
        if (parsed == null || parsed < 0) {
          setState(() => _error = 'Opening stock must be zero or more.');
          return;
        }
        if (parsed > 0) opening[outlet.id] = parsed;
      }
    }

    final String? businessId = ref.read(businessIdProvider);
    final bool owner = ref.read(roleProvider) == BusinessRole.owner;
    if (businessId == null) return;

    // An approval applies one opening movement, so an employee's request can
    // carry one shop. Saying so is better than quietly dropping the other.
    if (!owner && opening.length > 1) {
      setState(
        () => _error =
            'A request carries one shop\'s opening stock. Add the other '
            'shops\' stock once an owner has approved this product.',
      );
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      // An edit keeps the code the product already has: clearing the box should
      // not wipe a label that is already stuck to a shelf.
      String? barcode = _barcode.text.trim().isEmpty
          ? widget.product?.barcode
          : _barcode.text.trim();

      if (creating && barcode == null) {
        barcode = await _settleBarcode(name);
        if (barcode == null) return;
        _barcode.text = barcode;
      }

      final ProductDraft draft = ProductDraft(
        name: name,
        unit: _unit,
        costPaise: cost,
        pricePaise: price,
        reorderPoint: reorder,
        category: _category,
        barcode: barcode,
      );

      final TenancyRepository repo = ref.read(tenancyRepositoryProvider);
      final Product? existing = widget.product;

      if (owner) {
        if (existing == null) {
          // If the product was created before the stock call failed, the retry
          // only records the shelves it had not reached: inserting again would
          // duplicate the item, and counting a shop twice would inflate it.
          _createdProductId ??= await repo.createProduct(
            businessId: businessId,
            draft: draft,
          );
          for (final MapEntry<String, double> shelf in opening.entries) {
            if (_recordedOpening.contains(shelf.key)) continue;
            await repo.recordStock(
              businessId: businessId,
              outletId: shelf.key,
              productId: _createdProductId!,
              kind: 'purchase',
              qty: shelf.value,
              note: 'Opening stock',
            );
            _recordedOpening.add(shelf.key);
          }
        } else {
          await repo.updateProduct(existing.id, draft);
        }
      } else {
        final MapEntry<String, double>? shelf = opening.entries.firstOrNull;
        await repo.requestProductChange(
          businessId: businessId,
          kind: creating ? ChangeKind.add : ChangeKind.edit,
          productId: creating ? null : existing?.id,
          draft: draft,
          openingStock: shelf == null
              ? null
              : OpeningStock(outletId: shelf.key, qty: shelf.value),
        );
      }

      refreshBusiness(ref);
      if (!mounted) return;
      showAppToast(
        context,
        title: owner ? 'Saved' : 'Sent for approval',
        description: owner
            ? creating
                  ? barcode == null
                        ? '$name is in the catalogue.'
                        : '$name is in the catalogue with barcode $barcode.'
                  : '$name is updated.'
            : 'An owner will decide on $name.',
        tone: AppToastTone.success,
      );
      // A new product has no page of its own yet, so saving returns to the
      // catalogue; an edit returns to the product it changed.
      context.go(
        widget.product == null
            ? AppPath.inventory
            : AppPath.product(widget.product!.id),
      );
    } on Object catch (error) {
      if (!mounted) return;
      final String message = failureMessage(error);
      setState(
        () => _error = _createdProductId == null
            ? message
            : 'The product is saved, but its stock was not recorded: '
                  '$message Save again to retry the stock.',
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

  /// Fields side by side on a desk, stacked on a phone.
  ///
  /// A product form has eight answers, not eight rows: the name and its
  /// category belong on one line, and the three numbers that price it belong on
  /// another. [flex] lets the name take more of the line than the category.
  Widget _columns({
    required List<Widget> fields,
    List<int> flex = const <int>[1, 1],
    double breakpoint = 560,
  }) => LayoutBuilder(
    builder: (BuildContext context, BoxConstraints constraints) {
      if (constraints.maxWidth < breakpoint) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            for (int i = 0; i < fields.length; i++) ...<Widget>[
              if (i > 0) const SizedBox(height: Space.lg),
              fields[i],
            ],
          ],
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          for (int i = 0; i < fields.length; i++) ...<Widget>[
            if (i > 0) const SizedBox(width: Space.lg),
            Expanded(flex: flex.length > i ? flex[i] : 1, child: fields[i]),
          ],
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool owner = ref.watch(roleProvider) == BusinessRole.owner;
    final bool creating = widget.product == null;
    final List<Product> products =
        ref.watch(productsProvider).value ?? const <Product>[];
    final List<Outlet> outlets = _activeOutlets(ref.watch(outletsProvider));

    final List<String> categories = _withChoice(
      categoryChoices(products),
      _category,
    );
    final List<String> units = _withChoice(unitChoices(products), _unit);

    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _columns(
              flex: const <int>[3, 2],
              breakpoint: 620,
              fields: <Widget>[
                AppTextField(
                  key: productNameKey,
                  label: 'Product name',
                  controller: _name,
                  enabled: !_busy,
                  placeholder: 'e.g. Surf Excel Easy Wash 1 kg',
                  hint: 'The name your staff and customers will say.',
                ),
                ChoiceField(
                  key: productCategoryKey,
                  label: 'Category',
                  value: _category,
                  options: categories,
                  placeholder: 'Choose a category',
                  enabled: !_busy,
                  hint: 'A group or a brand, so the catalogue stays sortable.',
                  addNewLabel: 'Add a category',
                  onAddNew: _busy ? null : _addCategory,
                  onSelected: (String value) =>
                      setState(() => _category = value),
                ),
              ],
            ),
            const SizedBox(height: Space.xl),
            _columns(
              breakpoint: 780,
              fields: <Widget>[
                AppTextField(
                  key: productSellingPriceKey,
                  label: 'Selling price',
                  controller: _price,
                  prefix: '₹',
                  enabled: !_busy,
                  placeholder: '0.00',
                  hint: 'What you charge the customer, per unit.',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                ),
                AppTextField(
                  key: productPurchaseCostKey,
                  label: 'Purchase cost',
                  controller: _cost,
                  prefix: '₹',
                  enabled: !_busy,
                  placeholder: '0.00',
                  hint: 'What you paid your supplier, per unit.',
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  inputFormatters: <TextInputFormatter>[
                    FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                  ],
                ),
                ChoiceField(
                  key: productUnitKey,
                  label: 'Unit',
                  value: _unit,
                  options: units,
                  placeholder: 'Choose a unit',
                  enabled: !_busy,
                  hint: 'How you sell it: one piece, a kilo, a pack.',
                  addNewLabel: 'Add a custom unit',
                  onAddNew: _busy ? null : _addUnit,
                  onSelected: (String value) => setState(() => _unit = value),
                ),
              ],
            ),
            const SizedBox(height: Space.xl),
            if (creating) ...<Widget>[
              StockByOutlet(
                outlets: outlets,
                controllerFor: _openingFor,
                enabled: !_busy,
              ),
              const SizedBox(height: Space.xl),
            ],
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 340),
                child: QtyStepper(
                  key: productReorderPointKey,
                  controller: _reorder,
                  label: 'Reorder point',
                  enabled: !_busy,
                  hint: 'GStock warns you when stock falls to this number.',
                ),
              ),
            ),
            const SizedBox(height: Space.xl),
            BarcodeField(
              key: productBarcodeKey,
              controller: _barcode,
              enabled: !_busy,
              hint: creating
                  ? 'Scan the packet, type the number, or leave it empty and '
                        'GStock creates a code.'
                  : 'A code lets the till add this product in one scan.',
            ),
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
            const SizedBox(height: Space.xl),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              alignment: WrapAlignment.end,
              children: <Widget>[
                ShadButton.outline(
                  height: 48,
                  enabled: !_busy,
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
                  enabled: !_busy,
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
      ),
    );
  }
}
