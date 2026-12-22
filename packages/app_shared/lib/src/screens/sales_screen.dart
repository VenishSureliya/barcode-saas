import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../feedback.dart';
import '../navigation/app_paths.dart';
import '../providers/app_providers.dart';
import '../providers/sale_providers.dart';
import '../tenancy/tenancy_providers.dart';
import '../tenancy/tenancy_repository.dart';
import '../theme/app_theme.dart';
import '../widgets/inventory/barcode_scan_button.dart';
import '../widgets/scan_field.dart';
import '../widgets/ui/app_panel.dart';
import '../widgets/ui/app_row_button.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/field_semantics.dart';
import '../widgets/ui/page_scaffold.dart';

/// Ringing a sale.
///
/// The employee picks the outlet here, every time, because they are not tied to
/// one. The price comes from the catalogue and is not editable at the till: one
/// price applies at every outlet, and a discount is a different decision than a
/// sale.
class SalesScreen extends ConsumerStatefulWidget {
  const SalesScreen({super.key});

  @override
  ConsumerState<SalesScreen> createState() => _SalesScreenState();
}

class _SalesScreenState extends ConsumerState<SalesScreen> {
  final TextEditingController _search = TextEditingController();
  String _query = '';
  bool _busy = false;

  /// A code that arrived at the till and is not in the catalogue, kept so the
  /// picker can offer the way to add it instead of only complaining.
  String? _unknown;

  /// Camera and gun both feed this one stream, so the till reads a barcode the
  /// same way whichever device produced it.
  StreamSubscription<ScanEvent>? _scans;

  /// Codes the bottom-bar scanner queued before this screen mounted, and the
  /// catalogue they wait on. The queue is drained into the basket as soon as
  /// the catalogue has arrived.
  late final ProviderSubscription<List<SaleScanIntent>> _pendingScans;
  late final ProviderSubscription<AsyncValue<List<Product>>> _catalogue;

  @override
  void initState() {
    super.initState();
    _scans = ref.read(scanServiceProvider).scans.listen(_onScan);
    _pendingScans = ref.listenManual<List<SaleScanIntent>>(
      pendingSaleScansProvider,
      (_, _) => _drainPendingScans(),
    );
    _catalogue = ref.listenManual<AsyncValue<List<Product>>>(productsProvider, (
      _,
      AsyncValue<List<Product>> next,
    ) {
      if (next.hasValue) _drainPendingScans();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _drainPendingScans());
  }

  @override
  void dispose() {
    _pendingScans.close();
    _catalogue.close();
    _scans?.cancel();
    _search.dispose();
    super.dispose();
  }

  /// The picked outlet, or the first open one so the till is never blocked by
  /// an empty selection.
  Outlet _chosen(List<Outlet> open, [String? selected]) {
    final String? id = selected ?? ref.read(selectedSaleOutletProvider);
    for (final Outlet outlet in open) {
      if (outlet.id == id) return outlet;
    }
    return open.first;
  }

  void _add(Product product) {
    if (ref
        .read(saleBasketProvider)
        .any((SaleBasketLine line) => line.product.id == product.id)) {
      _toast('Already in this sale', 'Change its quantity in the basket.');
      return;
    }
    ref.read(saleBasketProvider.notifier).add(product);
    setState(() => _query = '');
    _search.clear();
  }

  void _toast(
    String title,
    String message, {
    AppToastTone tone = AppToastTone.info,
  }) {
    showAppToast(context, title: title, description: message, tone: tone);
  }

  /// The outlet this sale is being rung up at, or null before the list arrives.
  Outlet? get _sellingFrom {
    final List<Outlet> open =
        (ref.read(outletsProvider).value ?? const <Outlet>[])
            .where((Outlet outlet) => outlet.active)
            .toList();
    return open.isEmpty ? null : _chosen(open);
  }

  /// How many of [productId] the chosen outlet holds, or null while the shelf is
  /// still loading, when the counter cannot be told a limit it does not know.
  double? _onShelf(String productId) {
    final AsyncValue<List<StockLevel>> stock = ref.read(stockLevelsProvider);
    final Outlet? outlet = _sellingFrom;
    if (!stock.hasValue || outlet == null) return null;
    for (final StockLevel level in stock.value!) {
      if (level.outletId == outlet.id && level.productId == productId) {
        return level.qty;
      }
    }
    return 0;
  }

  /// One scanned product into the basket.
  ///
  /// A scan is an increment, not a repeat of the tap: a counter scanning the
  /// same item four times wants four of it. The shelf is the ceiling, and the
  /// line says so rather than letting the basket go over and withholding Record
  /// afterwards.
  void _scan(Product product) {
    final double? onShelf = _onShelf(product.id);
    if (onShelf != null && onShelf <= 0) {
      _toast(
        'None at this outlet',
        '${product.name} has none here. Sell it from an outlet that holds it.',
        tone: AppToastTone.error,
      );
      return;
    }

    final List<SaleBasketLine> lines = ref.read(saleBasketProvider);
    final int index = lines.indexWhere(
      (SaleBasketLine line) => line.product.id == product.id,
    );
    if (index < 0) {
      ref.read(saleBasketProvider.notifier).add(product);
      setState(() {
        _query = '';
        _unknown = null;
      });
      _search.clear();
      return;
    }

    final SaleBasketLine line = lines[index];
    final double next = line.quantity + 1;
    if (onShelf != null && next > onShelf) {
      _toast(
        'Only ${formatQty(onShelf)} at this outlet',
        '${product.name} has ${formatQty(onShelf)} here, and all of it is in '
            'the basket.',
        tone: AppToastTone.error,
      );
      return;
    }

    ref.read(saleBasketProvider.notifier).setQuantity(product.id, next);
    setState(() {
      _query = '';
      _unknown = null;
    });
    _search.clear();
  }

  /// Moves any queued bottom-bar scan into the basket once the catalogue has
  /// loaded. Unknown and out-of-stock codes follow the same path as a gun scan.
  void _drainPendingScans() {
    if (!mounted) return;
    final List<SaleScanIntent> pending = ref.read(pendingSaleScansProvider);
    if (pending.isEmpty) return;
    final AsyncValue<List<Product>> catalogue = ref.read(productsProvider);
    if (!catalogue.hasValue) return;
    final List<SaleScanIntent> batch = pending;
    ref.read(pendingSaleScansProvider.notifier).clear();
    for (final SaleScanIntent intent in batch) {
      _routeScan(intent.value, catalogue.value!);
    }
  }

  /// A barcode from the camera or a gun.
  ///
  /// An unknown code is not an error about the sale: it means the shop has not
  /// catalogued the item yet, so the till offers the form that does.
  void _onScan(ScanEvent event) {
    if (!mounted) return;
    final AsyncValue<List<Product>> catalogue = ref.read(productsProvider);
    // While the catalogue is still arriving, a scan cannot be called unknown:
    // the next trigger will find it.
    if (!catalogue.hasValue) return;
    _routeScan(event.value, catalogue.value!);
  }

  /// Puts one scanned code through the catalogue: matches add or increment a
  /// basket line, misses stay visible with the way to add the product.
  void _routeScan(String value, List<Product> all) {
    // The text that produced this was a code, not a search: the catalogue goes
    // back to the whole list instead of staying filtered by a barcode.
    _search.clear();
    setState(() => _query = '');

    for (final Product product in all) {
      if (!product.active) continue;
      if (normaliseBarcode(product.barcode ?? '') != value) continue;
      _scan(product);
      return;
    }

    setState(() => _unknown = value);
    _toast(
      'Not in the catalogue',
      'Nothing here carries $value. Add the product, then scan it again.',
    );
  }

  Future<void> _record(Outlet outlet) async {
    if (_busy) return;

    final List<SaleBasketLine> lines = ref.read(saleBasketProvider);
    final List<SaleBasketLine> valid = lines
        .where((SaleBasketLine line) => line.quantity > 0)
        .toList();
    if (valid.isEmpty) {
      _toast('Nothing to sell', 'Add at least one item with a quantity.');
      return;
    }

    final int total = valid.fold<int>(
      0,
      (int sum, SaleBasketLine line) => sum + line.totalPaise,
    );

    setState(() => _busy = true);
    try {
      await ref
          .read(tenancyRepositoryProvider)
          .recordSale(
            // The outlet names its business, so the sale is tied to the place
            // it leaves from even while the session is still resolving.
            businessId: outlet.businessId,
            outletId: outlet.id,
            lines: valid
                .map(
                  (SaleBasketLine line) => SaleLineDraft(
                    productId: line.product.id,
                    qty: line.quantity,
                    unitPricePaise: line.product.pricePaise,
                  ),
                )
                .toList(),
            paymentMethod: null,
          );
      ref.read(saleBasketProvider.notifier).clear();
      setState(() => _busy = false);
      refreshBusiness(ref);
      _toast(
        'Sale recorded',
        '${formatPaise(total)} at ${outlet.name}.',
        tone: AppToastTone.success,
      );
    } on Object catch (error) {
      if (mounted) {
        setState(() => _busy = false);
        _toast(
          'The sale was not recorded',
          failureMessage(error),
          tone: AppToastTone.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Outlet>> outlets = ref.watch(outletsProvider);
    final AsyncValue<List<Product>> products = ref.watch(productsProvider);
    final AsyncValue<List<StockLevel>> stock = ref.watch(stockLevelsProvider);
    final List<SaleBasketLine> basketLines = ref.watch(saleBasketProvider);
    final String? selectedOutletId = ref.watch(selectedSaleOutletProvider);
    final int totalPaise = basketLines.fold<int>(
      0,
      (int sum, SaleBasketLine line) => sum + line.totalPaise,
    );

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(outletsProvider.future),
        () => ref.read(productsProvider.future),
        () => ref.read(stockLevelsProvider.future),
        () => ref.read(mySalesProvider.future),
      ]),
      children: <Widget>[
        AsyncContent<List<Outlet>>(
          value: outlets,
          height: 96,
          loading: 'Opening the till',
          onRetry: () => ref.invalidate(outletsProvider),
          builder: (List<Outlet> all) {
            final List<Outlet> open = all
                .where((Outlet outlet) => outlet.active)
                .toList();
            if (open.isEmpty) {
              return const EmptyState(
                title: 'No open outlet',
                body: 'An owner has to open an outlet before anything can be sold.',
                icon: LucideIcons.store,
              );
            }
            final Outlet chosen = _chosen(open, selectedOutletId);

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text('Selling from', style: ShadTheme.of(context).eyebrow),
                const SizedBox(height: Space.sm),
                // One choice control for the till: the chosen outlet is a
                // state in the same secondary fill used by every other choice
                // chip, while the primary blue stays on "Record sale" below.
                ChoiceChips<Outlet>(
                  values: open,
                  selected: chosen,
                  labelOf: (Outlet outlet) => outlet.name,
                  onChoose: (Outlet outlet) => ref
                      .read(selectedSaleOutletProvider.notifier)
                      .choose(outlet.id),
                ),
                const SizedBox(height: Space.lg),
                LayoutBuilder(
                  builder: (BuildContext context, BoxConstraints constraints) {
                    final bool wide = constraints.maxWidth >= 900;
                    // What the chosen outlet holds, keyed by product. The picker
                    // already reads this for its own rows; the basket needs the
                    // same numbers to show the limit on each line. While the
                    // shelf is still loading the basket stays quiet and the
                    // database remains the guard.
                    final bool shelfKnown = stock.hasValue;
                    final Map<String, double> onHand = <String, double>{
                      for (final StockLevel level
                          in stock.value ?? const <StockLevel>[])
                        if (level.outletId == chosen.id)
                          level.productId: level.qty,
                    };
                    final Widget picker = _ProductPicker(
                      products: products,
                      stock: stock,
                      outletId: chosen.id,
                      query: _query,
                      onQuery: (String value) => setState(() {
                        _query = value.trim().toLowerCase();
                        // Typing is a search, and an old unknown code has
                        // nothing to do with the new one.
                        _unknown = null;
                      }),
                      search: _search,
                      onAdd: _add,
                      onCameraScan: (String code) =>
                          ref.read(scanServiceProvider).reportCameraScan(code),
                      unknown: _unknown,
                      onAddUnknown: () => context.go(
                        AppPath.newProduct,
                        // Back returns to the till the counter was working on.
                        extra: AppPath.sales,
                      ),
                      readyToScan: wide,
                      onRetry: () {
                        ref.invalidate(productsProvider);
                        ref.invalidate(stockLevelsProvider);
                      },
                    );
                    final Widget basket = _Basket(
                      lines: basketLines,
                      totalPaise: totalPaise,
                      busy: _busy,
                      onHand: onHand,
                      shelfKnown: shelfKnown,
                      onRemove: (SaleBasketLine line) => ref
                          .read(saleBasketProvider.notifier)
                          .remove(line.product.id),
                      onQuantity: (SaleBasketLine line, double quantity) => ref
                          .read(saleBasketProvider.notifier)
                          .setQuantity(line.product.id, quantity),
                      onRecord: () => _record(chosen),
                    );

                    if (!wide) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          picker,
                          const SizedBox(height: Space.md),
                          basket,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Expanded(flex: 6, child: picker),
                        const SizedBox(width: Space.md + 4),
                        Expanded(flex: 5, child: basket),
                      ],
                    );
                  },
                ),
              ],
            );
          },
        ),
        const SizedBox(height: Space.lg),
        const _RecentSalesPanel(),
      ],
    );
  }
}

class _ProductPicker extends StatelessWidget {
  const _ProductPicker({
    required this.products,
    required this.stock,
    required this.outletId,
    required this.query,
    required this.onQuery,
    required this.search,
    required this.onAdd,
    required this.onCameraScan,
    required this.unknown,
    required this.onAddUnknown,
    required this.onRetry,
    required this.readyToScan,
  });

  final AsyncValue<List<Product>> products;
  final AsyncValue<List<StockLevel>> stock;
  final String outletId;
  final String query;
  final ValueChanged<String> onQuery;
  final TextEditingController search;
  final ValueChanged<Product> onAdd;

  /// Hands the camera's code to the same pipeline the gun uses.
  final ValueChanged<String> onCameraScan;

  /// A scanned code that belongs to no product, or null.
  final String? unknown;

  /// Opens the form that puts [unknown] in the catalogue.
  final VoidCallback onAddUnknown;

  final VoidCallback onRetry;

  /// Whether the scan field takes focus on open.
  ///
  /// True beside the basket, where a physical keyboard is already on screen and
  /// a gun should need no tap. False when the panels are stacked, because
  /// autofocus there raises the phone's soft keyboard over the item list the
  /// counter is about to tap.
  final bool readyToScan;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final Map<String, double> here = <String, double>{
      for (final StockLevel level in stock.value ?? const <StockLevel>[])
        if (level.outletId == outletId) level.productId: level.qty,
    };

    return AppPanel(
      title: 'Add items',
      subtitle: 'Scan a barcode, tap an item, or search for it',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: ScanField(
                  controller: search,
                  onChanged: onQuery,
                  autofocus: readyToScan,
                ),
              ),
              const SizedBox(width: Space.sm),
              BarcodeScanButton(onScanned: onCameraScan),
            ],
          ),
          if (unknown case final String code) ...<Widget>[
            const SizedBox(height: Space.sm),
            AppRowButton(
              minHeight: 48,
              label: '$code is not in the catalogue. Add it in Inventory.',
              // The label above says it all; announcing "Add it" again would
              // read the row twice.
              excludeSemantics: true,
              onPressed: onAddUnknown,
              child: Row(
                children: <Widget>[
                  Icon(
                    LucideIcons.circlePlus,
                    size: 16,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(
                      '$code is not in the catalogue',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.tiny,
                    ),
                  ),
                  Text(
                    'Add it',
                    style: theme.tiny.copyWith(
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: Space.sm),
          AsyncContent<List<Product>>(
            value: products,
            height: 260,
            loading: 'Reading the catalogue',
            onRetry: onRetry,
            builder: (List<Product> all) {
              final List<Product> shown =
                  (query.isEmpty
                          ? all
                          : all
                                .where(
                                  (Product product) =>
                                      productMatchesQuery(product, query),
                                )
                                .toList())
                      .where((Product product) => product.active)
                      .toList();

              if (shown.isEmpty) {
                return EmptyState(
                  title: all.isEmpty ? 'No products yet' : 'Nothing matches',
                  body: all.isEmpty
                      ? 'Add a product from Inventory first.'
                      : 'Try a different name or barcode.',
                  icon: LucideIcons.searchX,
                );
              }

              return Column(
                children: <Widget>[
                  for (int i = 0; i < shown.length; i++) ...<Widget>[
                    if (i > 0)
                      const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                    _PickerRow(
                      product: shown[i],
                      onHand: here[shown[i].id] ?? 0,
                      onAdd: () => onAdd(shown[i]),
                    ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.product,
    required this.onHand,
    required this.onAdd,
  });

  final Product product;
  final double onHand;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool empty = onHand <= 0;

    return AppRowButton(
      // A plain ShadButton would shrink-wrap the row: it lays its child out with
      // unbounded width, so the expanded name and the trailing price collapse
      // into each other. This keeps the row full width and tappable.
      minHeight: 56,
      // Nothing on the shelf here means nothing to add: a disabled row says so
      // before the tap, instead of filling the basket with what cannot leave.
      onPressed: empty ? null : onAdd,
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.bodyStrong,
                ),
                Text(
                  empty
                      ? 'None at this outlet'
                      : '${formatQty(onHand)} at this outlet',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: empty
                      ? theme.tiny.copyWith(color: theme.dangerText)
                      : theme.tiny,
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Text(
            formatPaise(product.pricePaise),
            style: theme.figure.copyWith(fontSize: 14),
          ),
          const SizedBox(width: Space.sm),
          Icon(
            LucideIcons.plus,
            size: 16,
            color: empty
                ? theme.colorScheme.mutedForeground
                : theme.colorScheme.primary,
          ),
        ],
      ),
    );
  }
}

class _Basket extends StatelessWidget {
  const _Basket({
    required this.lines,
    required this.totalPaise,
    required this.busy,
    required this.onHand,
    required this.shelfKnown,
    required this.onRemove,
    required this.onQuantity,
    required this.onRecord,
  });

  final List<SaleBasketLine> lines;
  final int totalPaise;
  final bool busy;

  /// Stock at the chosen outlet, keyed by product id.
  final Map<String, double> onHand;

  /// False while the shelf is still loading: the limit is then unknown, so the
  /// basket says nothing and the database is the guard.
  final bool shelfKnown;

  final ValueChanged<SaleBasketLine> onRemove;
  final void Function(SaleBasketLine line, double quantity) onQuantity;
  final VoidCallback onRecord;

  /// How many of this line the outlet holds.
  double _available(SaleBasketLine line) => onHand[line.product.id] ?? 0;

  /// True when the line asks for more than is on the shelf here.
  bool _over(SaleBasketLine line) =>
      shelfKnown && line.quantity > _available(line);

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool oversold = lines.any(_over);
    final bool canRecord = !busy && totalPaise > 0 && !oversold;

    return AppPanel(
      title: 'Basket',
      eyebrow: lines.length == 1 ? '1 item' : '${lines.length} items',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (lines.isEmpty)
            const EmptyState(
              title: 'Nothing in the basket',
              body: 'Add items from the list, then record the sale.',
              icon: LucideIcons.shoppingCart,
            )
          else ...<Widget>[
            for (int i = 0; i < lines.length; i++) ...<Widget>[
              if (i > 0)
                const ShadSeparator.horizontal(margin: EdgeInsets.zero),
              _BasketLine(
                key: ValueKey<String>(lines[i].product.id),
                line: lines[i],
                available: _available(lines[i]),
                over: _over(lines[i]),
                shelfKnown: shelfKnown,
                busy: busy,
                onQuantity: (double quantity) => onQuantity(lines[i], quantity),
                onRemove: () => onRemove(lines[i]),
              ),
            ],
            const SizedBox(height: Space.sm),
            Row(
              children: <Widget>[
                Expanded(child: Text('Total', style: theme.bodyStrong)),
                Text(
                  formatPaise(totalPaise),
                  style: theme.metric.copyWith(fontSize: 22),
                ),
              ],
            ),
            const SizedBox(height: Space.md),
            ShadButton(
              height: 48,
              // A line the shelf cannot fill is not a sale to offer. The line
              // itself says which one and by how much, and `enabled` is what
              // dims the button and tells a screen reader it is unavailable —
              // `onPressed: null` alone leaves it looking ready.
              enabled: canRecord,
              onPressed: canRecord ? onRecord : null,
              child: ButtonLabel(busy ? 'Recording…' : 'Record sale'),
            ),
          ],
        ],
      ),
    );
  }
}

/// One item in the basket: name, the shelf note, an editable quantity.
class _BasketLine extends StatefulWidget {
  const _BasketLine({
    required this.line,
    required this.available,
    required this.over,
    required this.shelfKnown,
    required this.busy,
    required this.onQuantity,
    required this.onRemove,
    super.key,
  });

  final SaleBasketLine line;

  /// How many the chosen outlet holds.
  final double available;

  /// True when the line asks for more than [available].
  final bool over;

  /// False while the shelf is loading, when [available] means nothing.
  final bool shelfKnown;

  final bool busy;
  final ValueChanged<double> onQuantity;
  final VoidCallback onRemove;

  @override
  State<_BasketLine> createState() => _BasketLineState();
}

class _BasketLineState extends State<_BasketLine> {
  late final TextEditingController _qty = TextEditingController(
    text: formatQty(widget.line.quantity),
  );
  double? _lastSent;

  @override
  void didUpdateWidget(_BasketLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.line.quantity != oldWidget.line.quantity) {
      if (widget.line.quantity != _lastSent) {
        final String text = formatQty(widget.line.quantity);
        _qty.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
      _lastSent = null;
    }
  }

  @override
  void dispose() {
    _qty.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final SaleBasketLine line = widget.line;
    final String price = '${formatPaise(line.product.pricePaise)} each';
    final String? note = !widget.shelfKnown
        ? null
        : widget.over
        ? 'Only ${formatQty(widget.available)} at this outlet'
        : '${formatQty(widget.available)} at this outlet';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.sm),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  line.product.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.bodyStrong,
                ),
                Text(
                  note == null ? price : '$price · $note',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: widget.over
                      ? theme.tiny.copyWith(color: theme.dangerText)
                      : theme.tiny,
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          SizedBox(
            width: 76,
            child: FieldSemantics(
              label: 'Quantity of ${line.product.name}',
              child: ShadInput(
                controller: _qty,
                textAlign: TextAlign.end,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                inputFormatters: <TextInputFormatter>[
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                onChanged: (String text) {
                  final double quantity = double.tryParse(text.trim()) ?? 0;
                  _lastSent = quantity;
                  widget.onQuantity(quantity);
                },
              ),
            ),
          ),
          const SizedBox(width: Space.xs),
          Semantics(
            label: 'Remove ${line.product.name}',
            child: ShadIconButton.ghost(
              width: 48,
              height: 48,
              icon: Icon(
                LucideIcons.x,
                size: 16,
                color: theme.colorScheme.mutedForeground,
              ),
              onPressed: widget.busy ? null : widget.onRemove,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentSalesPanel extends ConsumerWidget {
  const _RecentSalesPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ShadThemeData theme = ShadTheme.of(context);
    final AsyncValue<List<Map<String, dynamic>>> sales = ref.watch(
      mySalesProvider,
    );
    final List<Outlet> outlets =
        ref.watch(outletsProvider).value ?? const <Outlet>[];
    final Map<String, String> names = <String, String>{
      for (final Outlet outlet in outlets) outlet.id: outlet.name,
    };

    return AppPanel(
      title: 'Your recent sales',
      subtitle: 'Only your own, at any outlet',
      stackTrailing: true,
      trailing: ShadButton.outline(
        height: 48,
        leading: const Icon(LucideIcons.history, size: 15),
        onPressed: () => context.go(AppPath.salesHistory),
        child: const ButtonLabel('All sales'),
      ),
      child: AsyncContent<List<Map<String, dynamic>>>(
        value: sales,
        loading: 'Reading your sales',
        onRetry: () => ref.invalidate(mySalesProvider),
        builder: (List<Map<String, dynamic>> rows) {
          if (rows.isEmpty) {
            return const EmptyState(
              title: 'No sales yet',
              body: 'The first sale you record will appear here.',
              icon: LucideIcons.receipt,
            );
          }
          return Column(
            children: <Widget>[
              for (int i = 0; i < rows.length; i++) ...<Widget>[
                if (i > 0)
                  const ShadSeparator.horizontal(margin: EdgeInsets.zero),
                AppRowButton(
                  onPressed: () => context.go(
                    AppPath.bill(rows[i]['id'] as String),
                    // Back returns the cashier to the till, not to the history
                    // they never opened.
                    extra: AppPath.sales,
                  ),
                  label:
                      'Sale at ${names[rows[i]['outlet_id']] ?? 'an outlet'}, '
                      '${formatPaise((rows[i]['total_paise'] as num).toInt())}',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Text(
                                names[rows[i]['outlet_id']] ?? 'An outlet',
                                style: theme.body,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                DateFormat('d MMM, HH:mm').format(
                                  DateTime.parse(rows[i]['sold_at'] as String)
                                      .toLocal(),
                                ),
                                style: theme.tiny,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: Space.md),
                        Text(
                          formatPaise((rows[i]['total_paise'] as num).toInt()),
                          style: theme.figure,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
