import 'dart:async';

import 'package:app_core/app_core.dart';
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
import '../widgets/dashboard/product_search.dart';
import '../widgets/sales/checkout_payment_section.dart';
import '../widgets/sales/customer_picker.dart';
import '../widgets/sales/sale_quantity_stepper.dart';
import '../widgets/ui/app_dialog.dart';
import '../widgets/ui/app_row_button.dart';
import '../widgets/ui/app_toast.dart';
import '../widgets/ui/async_content.dart';
import '../widgets/ui/button_label.dart';
import '../widgets/ui/choice_chips.dart';
import '../widgets/ui/page_scaffold.dart';
import '../widgets/ui/sale_confetti.dart';
import '../widgets/ui/wrapping_button.dart';

/// The single sell-and-checkout page: product search, the outlet, the basket
/// and Record sale.
///
/// The same home-page search bar sits above the checkout, so another product
/// can be found and added without leaving the cart. The results take over the
/// area below the bar while typing, and clearing the query brings the basket
/// back. Home search, product pages, global scan and this page all fill the
/// same shared basket.
class CartScreen extends ConsumerStatefulWidget {
  const CartScreen({super.key});

  @override
  ConsumerState<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends ConsumerState<CartScreen> {
  bool _busy = false;

  /// A code that arrived at the till and is not in the catalogue, kept so the
  /// picker can offer the way to add it instead of only complaining.
  String? _unknown;

  /// Checkout choices stay on this screen until the server accepts the sale.
  CheckoutMode _mode = CheckoutMode.paid;
  CheckoutMethod _method = CheckoutMethod.cash;
  CheckoutMethod _receivedMethod = CheckoutMethod.cash;
  Customer? _customer;
  final TextEditingController _received = TextEditingController();
  bool _showCustomerError = false;
  String? _clientRequestId;

  /// Camera and gun both feed this one stream, so the till reads a barcode the
  /// same way whichever device produced it.
  StreamSubscription<ScanEvent>? _scans;

  /// Codes the bottom-bar scanner queued before this screen mounted, and the
  /// catalogue they wait on. The queue is drained into the basket as soon as
  /// the catalogue has arrived.
  late final ProviderSubscription<List<SaleScanIntent>> _pendingScans;
  late final ProviderSubscription<AsyncValue<List<Product>>> _catalogue;
  late final ProviderSubscription<List<SaleBasketLine>> _basket;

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
    _basket = ref.listenManual<List<SaleBasketLine>>(
      saleBasketProvider,
      (_, _) => _clientRequestId = null,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _drainPendingScans());
  }

  @override
  void dispose() {
    _pendingScans.close();
    _catalogue.close();
    _basket.close();
    _scans?.cancel();
    _received.dispose();
    super.dispose();
  }

  void _setCheckout(VoidCallback update) {
    setState(() {
      update();
      _clientRequestId = null;
    });
  }

  /// The picked outlet, or the first open one so the till is never blocked by
  /// an empty selection.
  Outlet _chosen(List<Outlet> open, [String? selected]) =>
      chosenSaleOutlet(open, selected ?? ref.read(selectedSaleOutletProvider))!;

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
    return stockAtSaleOutlet(stock, _sellingFrom?.id, productId);
  }

  /// One scanned or already-keyed product into the basket.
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
      if (_unknown != null) setState(() => _unknown = null);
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
    if (_unknown != null) setState(() => _unknown = null);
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
    // A bill barcode belongs to the receipt flow (the shell opens that bill),
    // not to the product basket: never treat it as an unknown product.
    if (parseSaleScanToken(value) != null) return;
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

  Future<void> _record(Outlet outlet, Customer? customer) async {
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

    final CheckoutMode mode = _mode;
    final CheckoutMethod method = _method;
    int deposit = 0;
    if (mode == CheckoutMode.udhaar) {
      if (customer == null) {
        setState(() => _showCustomerError = true);
        _toast(
          'Choose a customer',
          'Pick or add a customer for a udhaar sale.',
          tone: AppToastTone.error,
        );
        return;
      }
      final ReceivedAmount received = parseReceivedAmount(
        _received.text,
        total,
      );
      if (received.error != null) {
        _toast(
          'Check the amount received',
          received.error!,
          tone: AppToastTone.error,
        );
        return;
      }
      deposit = received.paise;
    }

    final String requestId = _clientRequestId ??= newClientRequestId();

    setState(() => _busy = true);
    final String saleId;
    try {
      saleId = await ref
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
            paymentMethod: mode == CheckoutMode.udhaar
                ? 'credit'
                : method.value,
            customerId: mode == CheckoutMode.udhaar ? customer!.id : null,
            customerName: mode == CheckoutMode.udhaar ? customer!.name : null,
            amountPaidPaise: mode == CheckoutMode.udhaar ? deposit : null,
            clientRequestId: requestId,
            depositMethod: mode == CheckoutMode.udhaar
                ? _receivedMethod.value
                : null,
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
      return;
    }

    ref.read(saleBasketProvider.notifier).clear();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _clientRequestId = null;
    });
    refreshBusiness(ref);

    if (mode == CheckoutMode.udhaar) {
      final String due = deposit > 0
          ? '${formatPaise(deposit)} received, '
                '${formatPaise(total - deposit)} due from ${customer!.name} '
                'at ${outlet.name}.'
          : '${formatPaise(total)} due from ${customer!.name} at '
                '${outlet.name}.';
      _toast('Udhaar recorded', due, tone: AppToastTone.success);
    } else {
      _toast(
        'Sale recorded',
        '${formatPaise(total)} at ${outlet.name}.',
        tone: AppToastTone.success,
      );
      if (method == CheckoutMethod.cash) {
        unawaited(showSaleConfetti(context));
      }
    }
    // The bill is the next thing the counter needs: open it directly so the
    // receipt PDF is one tap away, with Back returning to the cart.
    context.go(AppPath.bill(saleId), extra: AppPath.cart);
  }

  Future<void> _confirmClear(int count) async {
    if (_busy || count == 0) return;
    final bool confirmed =
        await showAppDialog<bool>(
          context: context,
          builder: (BuildContext context) => AppDialog(
            title: Semantics(
              header: true,
              child: Text(count == 1 ? 'Clear 1 item?' : 'Clear $count items?'),
            ),
            description: const Text('This removes every item from the basket.'),
            actions: <Widget>[
              ShadButton.outline(
                height: 48,
                onPressed: () => Navigator.of(context).pop(false),
                child: const ButtonLabel('Keep sale'),
              ),
              ShadButton.destructive(
                height: 48,
                onPressed: () => Navigator.of(context).pop(true),
                child: const ButtonLabel('Clear sale'),
              ),
            ],
          ),
        ) ??
        false;
    if (!confirmed || !mounted) return;
    ref.read(saleBasketProvider.notifier).clear();
  }

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<Outlet>> outlets = ref.watch(outletsProvider);
    final AsyncValue<List<StockLevel>> stock = ref.watch(stockLevelsProvider);
    final AsyncValue<List<Customer>> customers = ref.watch(customersProvider);
    final List<SaleBasketLine> basketLines = ref.watch(saleBasketProvider);
    final String? selectedOutletId = ref.watch(selectedSaleOutletProvider);
    final int totalPaise = basketLines.fold<int>(
      0,
      (int sum, SaleBasketLine line) => sum + line.totalPaise,
    );
    Customer? selectedCustomer = _customer;
    final List<Customer> knownCustomers = customers.value ?? const <Customer>[];
    if (selectedCustomer != null) {
      for (final Customer customer in knownCustomers) {
        if (customer.id == selectedCustomer!.id) {
          selectedCustomer = customer;
          break;
        }
      }
    }
    final ReceivedAmount received = parseReceivedAmount(
      _received.text,
      totalPaise,
    );
    final bool partialDeposit =
        _mode == CheckoutMode.udhaar &&
        received.error == null &&
        received.paise > 0 &&
        received.paise < totalPaise;
    final String recordLabel = _mode == CheckoutMode.udhaar
        ? 'Record sale · '
              '${formatPaise(totalPaise - (partialDeposit ? received.paise : 0))} '
              'udhaar'
        : 'Record sale';

    return PageScaffold(
      onRefresh: () => reloadBusiness(ref, <PageRead>[
        () => ref.read(outletsProvider.future),
        () => ref.read(productsProvider.future),
        () => ref.read(stockLevelsProvider.future),
      ]),
      children: <Widget>[
        ProductSearch(
          productBackPath: AppPath.cart,
          notice: _unknown == null
              ? null
              : _UnknownCodeNotice(
                  code: _unknown!,
                  onAdd: () => context.go(
                    AppPath.newProduct,
                    // Back returns to the cart the counter was working on.
                    extra: AppPath.cart,
                  ),
                ),
          onQueryChanged: (_) {
            if (_unknown != null) setState(() => _unknown = null);
          },
          child: AsyncContent<List<Outlet>>(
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
                  body:
                      'An owner has to open an outlet before anything can be '
                      'sold.',
                  icon: LucideIcons.store,
                );
              }
              final Outlet chosen = _chosen(open, selectedOutletId);
              final bool shelfKnown = stock.hasValue;
              final Map<String, double> onHand = <String, double>{
                for (final StockLevel level
                    in stock.value ?? const <StockLevel>[])
                  if (level.outletId == chosen.id) level.productId: level.qty,
              };
              final Customer? activeCustomer = selectedCustomer;
              final Widget payment = CheckoutPaymentSection(
                totalPaise: totalPaise,
                mode: _mode,
                onModeChanged: (CheckoutMode mode) => _setCheckout(() {
                  _mode = mode;
                  _showCustomerError = false;
                }),
                method: _method,
                onMethodChanged: (CheckoutMethod method) =>
                    _setCheckout(() => _method = method),
                customerPicker: CustomerPicker(
                  businessId: chosen.businessId,
                  selected: activeCustomer,
                  enabled: !_busy,
                  onChanged: (Customer? customer) => _setCheckout(() {
                    _customer = customer;
                    _showCustomerError = false;
                  }),
                ),
                customerError:
                    _mode == CheckoutMode.udhaar &&
                        _showCustomerError &&
                        activeCustomer == null
                    ? 'Choose a customer for udhaar.'
                    : null,
                receivedController: _received,
                onReceivedChanged: (_) => _setCheckout(() {}),
                receivedError: _mode == CheckoutMode.udhaar
                    ? received.error
                    : null,
                depositPaise: _mode == CheckoutMode.udhaar ? received.paise : 0,
                receivedMethod: _receivedMethod,
                onReceivedMethodChanged: (CheckoutMethod method) =>
                    _setCheckout(() => _receivedMethod = method),
                enabled: !_busy,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text('Selling from', style: ShadTheme.of(context).eyebrow),
                  const SizedBox(height: Space.sm),
                  ChoiceChips<Outlet>(
                    values: open,
                    selected: chosen,
                    labelOf: (Outlet outlet) => outlet.name,
                    onChoose: (Outlet outlet) => ref
                        .read(selectedSaleOutletProvider.notifier)
                        .choose(outlet.id),
                  ),
                  const SizedBox(height: Space.lg),
                  _Basket(
                    lines: basketLines,
                    totalPaise: totalPaise,
                    busy: _busy,
                    onHand: onHand,
                    shelfKnown: shelfKnown,
                    payment: payment,
                    recordLabel: recordLabel,
                    onClear: () => _confirmClear(basketLines.length),
                    onRemove: (SaleBasketLine line) => ref
                        .read(saleBasketProvider.notifier)
                        .remove(line.product.id),
                    onRecord: () => _record(chosen, activeCustomer),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}

/// A scanned code that matched no product: keep it visible with a way to add
/// the product instead of only complaining.
class _UnknownCodeNotice extends StatelessWidget {
  const _UnknownCodeNotice({required this.code, required this.onAdd});

  final String code;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final Widget message = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Icon(LucideIcons.circlePlus, size: 16, color: theme.link),
        const SizedBox(width: Space.sm),
        Expanded(
          child: Text(
            '$code is not in the catalogue',
            maxLines: largeText ? null : 2,
            overflow: largeText ? TextOverflow.visible : TextOverflow.ellipsis,
            style: theme.tiny,
          ),
        ),
      ],
    );
    final Widget action = Text(
      'Add it',
      style: theme.tiny.copyWith(color: theme.link),
    );

    return AppRowButton(
      minHeight: 48,
      label: '$code is not in the catalogue. Add it in Inventory.',
      excludeSemantics: true,
      onPressed: onAdd,
      child: largeText
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                message,
                const SizedBox(height: Space.xs),
                action,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: <Widget>[
                Expanded(child: message),
                const SizedBox(width: Space.sm),
                action,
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
    required this.payment,
    required this.recordLabel,
    required this.onClear,
    required this.onRemove,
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

  final Widget payment;
  final String recordLabel;
  final VoidCallback onClear;
  final ValueChanged<SaleBasketLine> onRemove;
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
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;
    final String count = lines.length == 1 ? '1 item' : '${lines.length} items';
    final Widget clear = WrappingButton(
      label: 'Clear sale',
      variant: AppButtonVariant.ghost,
      enabled: !busy,
      onPressed: onClear,
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
    );
    final Widget heading = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        Flexible(child: Text('Basket', style: theme.eyebrow)),
        const SizedBox(width: Space.sm),
        Text(count, style: theme.tiny),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (lines.isEmpty)
          heading
        else if (largeText)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              heading,
              const SizedBox(height: Space.xs),
              clear,
            ],
          )
        else
          Row(
            children: <Widget>[
              Expanded(child: heading),
              clear,
            ],
          ),
        const SizedBox(height: Space.sm),
        if (lines.isEmpty)
          const EmptyState(
            title: 'Nothing in the basket',
            body: 'Search products above to add them, then record the sale.',
            icon: LucideIcons.shoppingCart,
          )
        else ...<Widget>[
          for (int i = 0; i < lines.length; i++) ...<Widget>[
            if (i > 0) const ShadSeparator.horizontal(margin: EdgeInsets.zero),
            _BasketLine(
              key: ValueKey<String>(lines[i].product.id),
              line: lines[i],
              available: _available(lines[i]),
              over: _over(lines[i]),
              shelfKnown: shelfKnown,
              busy: busy,
              onRemove: () => onRemove(lines[i]),
            ),
          ],
          const SizedBox(height: Space.md),
          const ShadSeparator.horizontal(margin: EdgeInsets.zero),
          const SizedBox(height: Space.lg),
          Row(
            children: <Widget>[
              Expanded(child: Text('Total', style: theme.bodyStrong)),
              Text(
                formatPaise(totalPaise),
                style: theme.metric.copyWith(fontSize: 22),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          payment,
          const SizedBox(height: Space.lg),
          SizedBox(
            width: double.infinity,
            child: WrappingButton(
              // A line the shelf cannot fill is not a sale to offer. The line
              // itself says which one and by how much, and `enabled` is what
              // dims the button and tells a screen reader it is unavailable -
              // `onPressed: null` alone leaves it looking ready.
              label: busy ? 'Recording…' : recordLabel,
              enabled: canRecord,
              onPressed: onRecord,
            ),
          ),
        ],
      ],
    );
  }
}

/// One item in the basket: name, shelf note, the shared quantity stepper and
/// a remove control.
class _BasketLine extends StatelessWidget {
  const _BasketLine({
    required this.line,
    required this.available,
    required this.over,
    required this.shelfKnown,
    required this.busy,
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
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final ShadThemeData theme = ShadTheme.of(context);
    final String price = '${formatPaise(line.product.pricePaise)} each';
    final String? note = !shelfKnown
        ? null
        : over
        ? 'Only ${formatQty(available)} at this outlet'
        : '${formatQty(available)} at this outlet';
    final bool canIncrement =
        !busy && (!shelfKnown || line.quantity < available);
    final bool largeText = MediaQuery.textScalerOf(context).scale(14) > 19;

    final Widget remove = Semantics(
      label: 'Remove ${line.product.name}',
      child: ShadIconButton.ghost(
        width: 48,
        height: 48,
        icon: Icon(
          LucideIcons.x,
          size: 16,
          color: theme.colorScheme.mutedForeground,
        ),
        onPressed: busy ? null : onRemove,
      ),
    );
    final Widget stepper = SaleQuantityStepper(
      product: line.product,
      quantity: line.quantity,
      canIncrement: canIncrement,
      enabled: !busy,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.md),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          // Below 420 px, or once text reaches 200 %, the stepper and remove
          // control would leave the name and shelf note only a sliver of the
          // row. Stack the details full-width above the controls instead and
          // let both lines wrap naturally.
          final bool stacked = constraints.maxWidth < 420 || largeText;
          final Widget details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                line.product.name,
                maxLines: stacked ? null : 1,
                overflow: stacked
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: theme.bodyStrong,
              ),
              Text(
                note == null ? price : '$price · $note',
                maxLines: stacked ? null : 1,
                overflow: stacked
                    ? TextOverflow.visible
                    : TextOverflow.ellipsis,
                style: over
                    ? theme.tiny.copyWith(color: theme.dangerText)
                    : theme.tiny,
              ),
            ],
          );

          if (stacked) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                details,
                const SizedBox(height: Space.sm),
                Row(children: <Widget>[stepper, const Spacer(), remove]),
              ],
            );
          }

          return Row(
            children: <Widget>[
              Expanded(child: details),
              const SizedBox(width: Space.sm),
              stepper,
              const SizedBox(width: Space.xs),
              remove,
            ],
          );
        },
      ),
    );
  }
}
