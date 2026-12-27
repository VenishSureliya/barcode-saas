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
import '../ui/app_dialog.dart';
import '../ui/app_surface.dart';
import '../ui/app_text_field.dart';
import '../ui/app_toast.dart';
import '../ui/button_label.dart';
import '../ui/choice_chips.dart';
import '../ui/choice_field.dart';
import '../ui/leave_guard.dart';
import '../ui/name_prompt.dart';
import '../ui/page_scaffold.dart';
import '../ui/qty_stepper.dart';
import 'barcode_prompt.dart';
import 'barcode_scan_button.dart';
import 'barcode_scanner_page.dart';
import 'product_prefs.dart';
import 'stock_by_outlet.dart';

/// The full page around [ProductForm].
class ProductFormPage extends StatefulWidget {
  const ProductFormPage({this.product, super.key});

  /// Null adds a product; a product edits it.
  final Product? product;

  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<ProductFormPage> {
  final GlobalKey<_ProductFormState> _formKey = GlobalKey<_ProductFormState>();

  late final Future<bool> Function() _leaveGuard = _confirmLeave;

  Future<bool> _confirmLeave() async {
    final _ProductFormState? form = _formKey.currentState;
    return form == null || await form.confirmDiscard();
  }

  @override
  void initState() {
    super.initState();
    LeaveGuard.register(_leaveGuard);
  }

  @override
  void dispose() {
    LeaveGuard.unregister(_leaveGuard);
    super.dispose();
  }

  Future<void> _back() async {
    final _ProductFormState? form = _formKey.currentState;
    if (form != null && !await form.confirmDiscard()) return;
    if (!mounted) return;
    goBack(context);
  }

  @override
  Widget build(BuildContext context) {
    return PageScaffold(
      leading: _GuardedBackButton(onPressed: _back),
      gutter: Space.xl,
      children: <Widget>[ProductForm(key: _formKey, product: widget.product)],
    );
  }
}

/// The page's Back control, held to the same discard question as Cancel.
class _GuardedBackButton extends StatelessWidget {
  const _GuardedBackButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    return Align(
      alignment: Alignment.centerLeft,
      heightFactor: 1,
      child: ShadButton.ghost(
        height: AppTheme.controlHeight,
        crossAxisAlignment: CrossAxisAlignment.center,
        textStyle: theme.bodyStrong.copyWith(height: 1.15),
        leading: const Icon(LucideIcons.arrowLeft, size: 17),
        onPressed: onPressed,
        child: const ButtonLabel('Back'),
      ),
    );
  }
}

/// The keys the form's controls answer to, so a test names a field without
/// depending on what its label happens to say this month.
const Key productNameKey = Key('product-name');
const Key productCategoryKey = Key('product-category');
const Key productPricingMethodKey = Key('product-pricing-method');
const Key productMrpKey = Key('product-mrp');
const Key productGstKey = Key('product-gst');
const Key productMarginKey = Key('product-margin');
const Key productSellingDiscountKey = Key('product-selling-discount');
const Key productPurchasingDiscountKey = Key('product-purchasing-discount');
const Key productSellingPriceKey = Key('product-selling-price');
const Key productPurchaseCostKey = Key('product-purchase-cost');
const Key productPurchasePreviewKey = Key('product-purchase-preview');
const Key productUnitKey = Key('product-unit');
const Key productReorderPointKey = Key('product-reorder-point');
const Key productBarcodeKey = Key('product-barcode');

/// The opening-stock row for one shop. The form has a row per outlet, so the
/// key needs to say which one.
Key productOpeningStockKey(String outletId) => StockByOutlet.rowKey(outletId);

/// Which input on the product form a validation message belongs under.
enum _ProductField {
  name,
  mrp,
  gst,
  margin,
  cost,
  sellingDiscount,
  purchasingDiscount,
}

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
  late PricingMethod _method =
      widget.product?.pricingConfig.method ?? PricingMethod.margin;
  late final TextEditingController _mrp = TextEditingController(
    text: widget.product == null
        ? ''
        : _rupees(widget.product!.pricingConfig.mrpPaise),
  );
  late final TextEditingController _gst = TextEditingController(
    text: _percentText(
      widget.product?.pricingConfig.gstPercentage ??
          PricingConfig.defaultGstPercentage,
    ),
  );
  late final TextEditingController _margin = TextEditingController(
    text: _percentText(widget.product?.pricingConfig.marginPercentage ?? 0),
  );
  late final TextEditingController _sellingDiscount = TextEditingController(
    text: _percentText(
      widget.product?.pricingConfig.sellingDiscountPercentage ?? 0,
    ),
  );
  late final TextEditingController _purchasingDiscount = TextEditingController(
    text: _percentText(
      widget.product?.pricingConfig.purchasingDiscountPercentage ?? 0,
    ),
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

  TextEditingController _openingFor(String outletId) => _opening.putIfAbsent(
    outletId,
    () {
      final TextEditingController controller = TextEditingController(text: '0');
      controller.addListener(() {
        _markDirty();
        if (_openingError != null && mounted) {
          setState(() => _openingError = null);
        }
      });
      return controller;
    },
  );

  /// The unit is chosen, not typed, so it is a value rather than a controller.
  late String _unit = widget.product?.unit ?? 'pc';
  late String? _category = widget.product?.category;
  String? _createdProductId;
  final Map<_ProductField, FocusNode> _focus = <_ProductField, FocusNode>{
    for (final _ProductField field in _ProductField.values) field: FocusNode(),
  };
  final Map<_ProductField, String> _fieldErrors = <_ProductField, String>{};
  bool _dirty = false;
  bool _busy = false;
  String? _reorderError;
  String? _openingError;
  String? _error;

  static String _rupees(int paise) =>
      paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

  static String _percentText(double value) {
    if (value == value.roundToDouble()) return value.toStringAsFixed(0);
    return value
        .toStringAsFixed(3)
        .replaceFirst(RegExp(r'0+$'), '')
        .replaceFirst(RegExp(r'\.$'), '');
  }

  @override
  void initState() {
    super.initState();
    for (final TextEditingController controller in <TextEditingController>[
      _name,
      _mrp,
      _gst,
      _margin,
      _sellingDiscount,
      _purchasingDiscount,
      _cost,
      _reorder,
      _barcode,
    ]) {
      controller.addListener(_markDirty);
    }
    _reorder.addListener(_clearReorderError);
  }

  void _clearReorderError() {
    if (_reorderError == null || !mounted) return;
    setState(() => _reorderError = null);
  }

  @override
  void dispose() {
    _name.dispose();
    _mrp.dispose();
    _gst.dispose();
    _margin.dispose();
    _sellingDiscount.dispose();
    _purchasingDiscount.dispose();
    _cost.dispose();
    _reorder.dispose();
    _barcode.dispose();
    for (final FocusNode node in _focus.values) {
      node.dispose();
    }
    for (final TextEditingController controller in _opening.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _markDirty() {
    if (_dirty) return;
    if (mounted) {
      setState(() => _dirty = true);
    } else {
      _dirty = true;
    }
  }

  /// Re-runs the price preview and clears the error under a field being fixed.
  void _onPriceChanged(_ProductField field) {
    setState(() => _fieldErrors.remove(field));
  }

  /// Clears the inline error on [field] as soon as the value is edited.
  void _clearFieldError(_ProductField field) {
    if (!_fieldErrors.containsKey(field)) return;
    setState(() => _fieldErrors.remove(field));
  }

  Future<bool> confirmDiscard() async {
    if (_busy) return false;
    if (!_dirty) return true;
    return confirmDiscardChanges(
      context,
      title: 'Discard product changes?',
      message: widget.product == null
          ? 'The product you started has not been saved.'
          : 'Your edits to this product have not been saved.',
    );
  }

  Future<void> _cancel() async {
    if (!await confirmDiscard()) return;
    if (!mounted) return;
    _dirty = false;
    context.go(
      widget.product == null
          ? AppPath.inventory
          : AppPath.product(widget.product!.id),
    );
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
    setState(() {
      _dirty = true;
      _category = answer.word;
    });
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
    setState(() {
      _dirty = true;
      _unit = answer.word;
    });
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

    final Map<_ProductField, String> errors = <_ProductField, String>{};
    final String name = _name.text.trim();
    if (name.isEmpty) {
      errors[_ProductField.name] = 'Give the product a name.';
    }

    final int? mrp = _paise(_mrp.text);
    if (mrp == null) {
      errors[_ProductField.mrp] = 'Enter the MRP.';
    }

    final double? gst = _percentage(_gst.text);
    final bool validGst =
        gst != null &&
        gst >= 0 &&
        gst <= PricingConfig.maxPercentage &&
        gst.isFinite;
    if (!validGst) {
      errors[_ProductField.gst] = 'GST must be between 0 and 100.';
    }

    PricingConfig? pricing;
    int? manualCost;
    switch (_method) {
      case PricingMethod.margin:
        final double? margin = _percentage(_margin.text);
        final bool validMargin =
            margin != null && margin >= 0 && margin.isFinite;
        if (!validMargin) {
          errors[_ProductField.margin] =
              'Margin percentage must be zero or more.';
        }
        final int? cost = _paise(_cost.text);
        if (cost == null) {
          errors[_ProductField.cost] = 'Enter what you paid for it.';
        }
        if (mrp != null && validGst && validMargin && cost != null) {
          pricing = PricingConfig.margin(
            mrpPaise: mrp,
            gstPercentage: gst,
            marginPercentage: margin,
          );
          manualCost = cost;
        }
      case PricingMethod.discount:
        final double? selling = _percentage(_sellingDiscount.text);
        final bool validSelling =
            selling != null &&
            selling >= 0 &&
            selling <= PricingConfig.maxPercentage &&
            selling.isFinite;
        if (!validSelling) {
          errors[_ProductField.sellingDiscount] =
              'Selling discount must be between 0 and 100.';
        }
        final double? purchasing = _percentage(_purchasingDiscount.text);
        final bool validPurchasing =
            purchasing != null &&
            purchasing >= 0 &&
            purchasing <= PricingConfig.maxPercentage &&
            purchasing.isFinite;
        if (!validPurchasing) {
          errors[_ProductField.purchasingDiscount] =
              'Purchasing discount must be between 0 and 100.';
        }
        if (mrp != null && validGst && validSelling && validPurchasing) {
          pricing = PricingConfig.discount(
            mrpPaise: mrp,
            gstPercentage: gst,
            sellingDiscountPercentage: selling,
            purchasingDiscountPercentage: purchasing,
          );
          manualCost = 0;
        }
    }

    if (errors.isNotEmpty) {
      setState(() {
        _fieldErrors
          ..clear()
          ..addAll(errors);
        _reorderError = null;
        _openingError = null;
        _error = null;
      });
      final _ProductField? first = _ProductField.values
          .where(errors.containsKey)
          .firstOrNull;
      if (first != null) _focus[first]?.requestFocus();
      return;
    }

    final PricingConfig config = pricing!;
    final int paid = manualCost!;
    final String? pricingError = config.validationError(
      manualPurchaseCostPaise: paid,
    );
    if (pricingError != null) {
      setState(() => _error = pricingError);
      return;
    }

    final double? reorder = double.tryParse(_reorder.text.trim());
    if (reorder == null || reorder < 0) {
      setState(() {
        _fieldErrors.clear();
        _openingError = null;
        _error = null;
        _reorderError = 'The reorder point must be zero or more.';
      });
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
          setState(() {
            _fieldErrors.clear();
            _reorderError = null;
            _error = null;
            _openingError = 'Opening stock must be zero or more.';
          });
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
      setState(() {
        _fieldErrors.clear();
        _reorderError = null;
        _error = null;
        _openingError =
            'A request carries one shop\'s opening stock. Add the other '
            'shops\' stock once an owner has approved this product.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _fieldErrors.clear();
      _reorderError = null;
      _openingError = null;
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
        pricing: config,
        manualPurchaseCostPaise: paid,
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
    if (rupees == null || rupees < 0 || !rupees.isFinite) return null;
    return (rupees * 100).round();
  }

  static double? _percentage(String raw) {
    final String text = raw.trim();
    if (text.isEmpty) return null;
    final double? value = double.tryParse(text);
    if (value == null || !value.isFinite) return null;
    return value;
  }

  /// The configuration currently typed in, or null while a field it needs is
  /// empty or outside its range.
  PricingConfig? _previewConfig() {
    final int? mrp = _paise(_mrp.text);
    final double? gst = _percentage(_gst.text);
    if (mrp == null || gst == null || gst < 0 || gst > 100) return null;
    switch (_method) {
      case PricingMethod.margin:
        final double? margin = _percentage(_margin.text);
        if (margin == null || margin < 0) return null;
        return PricingConfig.margin(
          mrpPaise: mrp,
          gstPercentage: gst,
          marginPercentage: margin,
        );
      case PricingMethod.discount:
        final double? selling = _percentage(_sellingDiscount.text);
        final double? purchasing = _percentage(_purchasingDiscount.text);
        if (selling == null ||
            selling < 0 ||
            selling > 100 ||
            purchasing == null ||
            purchasing < 0 ||
            purchasing > 100) {
          return null;
        }
        return PricingConfig.discount(
          mrpPaise: mrp,
          gstPercentage: gst,
          sellingDiscountPercentage: selling,
          purchasingDiscountPercentage: purchasing,
        );
    }
  }

  int? _previewSellingPaisa() {
    final PricingConfig? config = _previewConfig();
    if (config == null) return null;
    // The selling formula does not depend on a margin product's purchase cost,
    // so a shopkeeper sees the price update before they type that figure.
    return calculateProductPrices(
      pricing: config,
      manualPurchaseCostPaise: 0,
    ).sellingPricePaise;
  }

  int? _previewPurchasingPaisa() {
    final PricingConfig? config = _previewConfig();
    if (config == null) return null;
    if (config.method == PricingMethod.margin) return _paise(_cost.text);
    return calculateProductPrices(
      pricing: config,
      manualPurchaseCostPaise: 0,
    ).purchasingPricePaise;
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
    final int? previewSelling = _previewSellingPaisa();
    final int? previewPurchasing = _previewPurchasingPaisa();

    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (didPop || _busy || !_dirty || RouteLeaveGuard.isManaged(context)) {
          return;
        }
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          if (!mounted) return;
          final ModalRoute<dynamic>? route = ModalRoute.of(context);
          if (route != null && !route.isCurrent) return;
          if (!await confirmDiscard()) return;
          if (!context.mounted) return;
          _dirty = false;
          final GoRouter? router = GoRouter.maybeOf(context);
          if (router != null) {
            context.go(
              widget.product == null
                  ? AppPath.inventory
                  : AppPath.product(widget.product!.id),
            );
          } else {
            Navigator.of(context).pop();
          }
        });
      },
      child: Align(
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
                    focusNode: _focus[_ProductField.name],
                    error: _fieldErrors[_ProductField.name],
                    enabled: !_busy,
                    placeholder: 'e.g. Surf Excel Easy Wash 1 kg',
                    hint: 'The name your staff and customers will say.',
                    onChanged: (_) => _clearFieldError(_ProductField.name),
                  ),
                  ChoiceField(
                    key: productCategoryKey,
                    label: 'Category',
                    value: _category,
                    options: categories,
                    placeholder: 'Choose a category',
                    enabled: !_busy,
                    hint:
                        'A group or a brand, so the catalogue stays sortable.',
                    addNewLabel: 'Add a category',
                    onAddNew: _busy ? null : _addCategory,
                    onSelected: (String value) => setState(() {
                      _dirty = true;
                      _category = value;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: Space.xl),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text('Pricing method', style: theme.bodyStrong),
                  const SizedBox(height: Space.sm),
                  ChoiceChips<PricingMethod>(
                    key: productPricingMethodKey,
                    values: PricingMethod.values,
                    selected: _method,
                    labelOf: (PricingMethod method) => method.label,
                    onChoose: (PricingMethod method) {
                      if (_busy) return;
                      setState(() {
                        _dirty = true;
                        _method = method;
                      });
                    },
                  ),
                  const SizedBox(height: Space.xs + 2),
                  Text(
                    _method == PricingMethod.margin
                        ? 'MRP plus margin, then GST, gives the selling price. '
                              'Purchase cost stays what you paid.'
                        : 'MRP less selling discount, plus GST, gives the '
                              'selling price. Purchasing discount gives the '
                              'purchase cost the same way.',
                    style: theme.tiny,
                  ),
                ],
              ),
              const SizedBox(height: Space.xl),
              _columns(
                breakpoint: 780,
                fields: <Widget>[
                  AppTextField(
                    key: productMrpKey,
                    label: 'MRP',
                    controller: _mrp,
                    focusNode: _focus[_ProductField.mrp],
                    error: _fieldErrors[_ProductField.mrp],
                    prefix: '₹',
                    enabled: !_busy,
                    placeholder: '0.00',
                    hint: 'List price before margin or discount, per unit.',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    onChanged: (_) => _onPriceChanged(_ProductField.mrp),
                  ),
                  AppTextField(
                    key: productGstKey,
                    label: 'GST (%)',
                    controller: _gst,
                    focusNode: _focus[_ProductField.gst],
                    error: _fieldErrors[_ProductField.gst],
                    enabled: !_busy,
                    placeholder: '18',
                    hint: '0 to 100. Added after margin or discount.',
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    inputFormatters: <TextInputFormatter>[
                      FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                    ],
                    onChanged: (_) => _onPriceChanged(_ProductField.gst),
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
                    onSelected: (String value) => setState(() {
                      _dirty = true;
                      _unit = value;
                    }),
                  ),
                ],
              ),
              const SizedBox(height: Space.xl),
              if (_method == PricingMethod.margin)
                _columns(
                  breakpoint: 560,
                  fields: <Widget>[
                    AppTextField(
                      key: productMarginKey,
                      label: 'Margin (%)',
                      controller: _margin,
                      focusNode: _focus[_ProductField.margin],
                      error: _fieldErrors[_ProductField.margin],
                      enabled: !_busy,
                      placeholder: '0',
                      hint: 'Zero or more. Added on top of MRP before GST.',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      onChanged: (_) => _onPriceChanged(_ProductField.margin),
                    ),
                    AppTextField(
                      key: productPurchaseCostKey,
                      label: 'Purchase cost',
                      controller: _cost,
                      focusNode: _focus[_ProductField.cost],
                      error: _fieldErrors[_ProductField.cost],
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
                      onChanged: (_) => _onPriceChanged(_ProductField.cost),
                    ),
                  ],
                )
              else
                _columns(
                  breakpoint: 560,
                  fields: <Widget>[
                    AppTextField(
                      key: productSellingDiscountKey,
                      label: 'Selling discount (%)',
                      controller: _sellingDiscount,
                      focusNode: _focus[_ProductField.sellingDiscount],
                      error: _fieldErrors[_ProductField.sellingDiscount],
                      enabled: !_busy,
                      placeholder: '0',
                      hint: 'Between 0 and 100. Taken off MRP before GST.',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      onChanged: (_) =>
                          _onPriceChanged(_ProductField.sellingDiscount),
                    ),
                    AppTextField(
                      key: productPurchasingDiscountKey,
                      label: 'Purchasing discount (%)',
                      controller: _purchasingDiscount,
                      focusNode: _focus[_ProductField.purchasingDiscount],
                      error: _fieldErrors[_ProductField.purchasingDiscount],
                      enabled: !_busy,
                      placeholder: '0',
                      hint: 'Between 0 and 100. Gives the purchase cost.',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: <TextInputFormatter>[
                        FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                      ],
                      onChanged: (_) =>
                          _onPriceChanged(_ProductField.purchasingDiscount),
                    ),
                  ],
                ),
              const SizedBox(height: Space.lg),
              _PricePreview(
                sellingPricePaise: previewSelling,
                purchasingPricePaise: previewPurchasing,
                method: _method,
              ),
              const SizedBox(height: Space.xl),
              if (creating) ...<Widget>[
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Semantics(
                      container: true,
                      label: 'Opening stock',
                      explicitChildNodes: true,
                      child: StockByOutlet(
                        outlets: outlets,
                        controllerFor: _openingFor,
                        enabled: !_busy,
                      ),
                    ),
                    if (_openingError case final String error) ...<Widget>[
                      const SizedBox(height: Space.xs),
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          error,
                          style: theme.body.copyWith(color: theme.dangerText),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: Space.xl),
              ],
              Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 340),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      QtyStepper(
                        key: productReorderPointKey,
                        controller: _reorder,
                        label: 'Reorder point',
                        enabled: !_busy,
                        hint:
                            'GStock warns you when stock falls to this number.',
                      ),
                      if (_reorderError case final String error) ...<Widget>[
                        const SizedBox(height: Space.xs),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            error,
                            style: theme.body.copyWith(color: theme.dangerText),
                          ),
                        ),
                      ],
                    ],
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
                    onPressed: _busy ? null : _cancel,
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
      ),
    );
  }
}

/// The calculated selling price and purchase cost, updating as the pricing
/// fields change. The figures are read-only: the percentages and MRP above are
/// the only inputs, so a saved product always agrees with its formula.
class _PricePreview extends StatelessWidget {
  const _PricePreview({
    required this.sellingPricePaise,
    required this.purchasingPricePaise,
    required this.method,
  });

  final int? sellingPricePaise;
  final int? purchasingPricePaise;
  final PricingMethod method;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final int? sellingPaise = sellingPricePaise;
    final int? purchasingPaise = purchasingPricePaise;
    final String selling = sellingPaise == null
        ? '—'
        : formatPaise(sellingPaise);
    final String purchasing = purchasingPaise == null
        ? '—'
        : formatPaise(purchasingPaise);
    final Widget sellingBlock = _PreviewFigure(
      label: 'Selling price',
      value: selling,
      valueKey: productSellingPriceKey,
      hint: 'What you charge the customer, per unit.',
    );
    final Widget purchaseBlock = _PreviewFigure(
      label: 'Purchase cost',
      value: purchasing,
      valueKey: productPurchasePreviewKey,
      hint: method == PricingMethod.discount
          ? 'MRP less purchasing discount, plus GST.'
          : 'What you paid your supplier, per unit.',
    );

    final String summary = switch ((sellingPaise, purchasingPaise)) {
      (null, null) => 'Calculated prices are waiting for complete inputs',
      (final int selling, null) =>
        'Selling price ${formatPaise(selling)}, purchase cost not complete',
      (null, final int purchasing) =>
        'Purchase cost ${formatPaise(purchasing)}, selling price not complete',
      (final int selling, final int purchasing) =>
        'Selling price ${formatPaise(selling)}, purchase cost '
            '${formatPaise(purchasing)}',
    };

    return Semantics(
      container: true,
      label: summary,
      child: ExcludeSemantics(
        child: AppSurface(
          color: theme.quiet,
          padding: const EdgeInsets.all(Space.lg),
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints constraints) {
              final bool largeText =
                  MediaQuery.textScalerOf(context).scale(14) > 19;
              if (largeText || constraints.maxWidth < 360) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    sellingBlock,
                    const SizedBox(height: Space.md),
                    purchaseBlock,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(child: sellingBlock),
                  const SizedBox(width: Space.lg),
                  Expanded(child: purchaseBlock),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _PreviewFigure extends StatelessWidget {
  const _PreviewFigure({
    required this.label,
    required this.value,
    required this.valueKey,
    required this.hint,
  });

  final String label;
  final String value;
  final Key valueKey;
  final String hint;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(label, style: theme.eyebrow),
        const SizedBox(height: Space.xs + 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            key: valueKey,
            maxLines: 1,
            style: theme.metric.copyWith(fontSize: 24),
          ),
        ),
        const SizedBox(height: Space.xs),
        Text(hint, style: theme.tiny),
      ],
    );
  }
}
