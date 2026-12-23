import 'package:app_core/app_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// One product in the sale being built, and how many of it.
///
/// The basket lives outside the Sales screen so the home-page search and a
/// product page can add to the same sale. The product is kept as a snapshot,
/// as a recorded line is: a catalogue edit is not a silent repricing of a
/// basket the counter has already read out.
class SaleBasketLine {
  const SaleBasketLine({required this.product, required this.quantity});

  final Product product;
  final double quantity;

  int get totalPaise => (product.pricePaise * quantity).round();
}

/// The one basket every sell path fills.
class SaleBasket extends Notifier<List<SaleBasketLine>> {
  @override
  List<SaleBasketLine> build() => const <SaleBasketLine>[];

  int _indexOf(String productId) =>
      state.indexWhere((SaleBasketLine line) => line.product.id == productId);

  double quantityOf(String productId) {
    final int index = _indexOf(productId);
    return index < 0 ? 0 : state[index].quantity;
  }

  bool contains(String productId) => _indexOf(productId) >= 0;

  void add(Product product) {
    final int index = _indexOf(product.id);
    if (index < 0) {
      state = <SaleBasketLine>[
        ...state,
        SaleBasketLine(product: product, quantity: 1),
      ];
      return;
    }
    _replace(index, state[index].quantity <= 0 ? 1 : state[index].quantity);
  }

  void increment(Product product) {
    final int index = _indexOf(product.id);
    if (index < 0) {
      add(product);
      return;
    }
    _replace(index, state[index].quantity + 1);
  }

  void decrement(String productId) {
    final int index = _indexOf(productId);
    if (index < 0) return;
    final double next = state[index].quantity - 1;
    if (next <= 0) {
      remove(productId);
      return;
    }
    _replace(index, next);
  }

  void setQuantity(String productId, double quantity) {
    final int index = _indexOf(productId);
    if (index < 0) return;
    _replace(index, quantity < 0 ? 0 : quantity);
  }

  void remove(String productId) {
    state = <SaleBasketLine>[
      for (final SaleBasketLine line in state)
        if (line.product.id != productId) line,
    ];
  }

  void clear() => state = const <SaleBasketLine>[];

  void _replace(int index, double quantity) {
    final List<SaleBasketLine> next = List<SaleBasketLine>.of(state);
    next[index] = SaleBasketLine(
      product: next[index].product,
      quantity: quantity,
    );
    state = List<SaleBasketLine>.unmodifiable(next);
  }
}

final NotifierProvider<SaleBasket, List<SaleBasketLine>> saleBasketProvider =
    NotifierProvider<SaleBasket, List<SaleBasketLine>>(SaleBasket.new);

/// The basket snapshot a person dismissed from the floating cart chip.
///
/// Stored as the exact list instance: every add, remove or quantity change
/// makes a new list, so the chip returns on the next change instead of staying
/// hidden forever. Clearing the sale makes the basket empty, which hides it
/// until something is added again.
class DismissedCart extends Notifier<List<SaleBasketLine>?> {
  @override
  List<SaleBasketLine>? build() => null;

  void dismiss(List<SaleBasketLine> lines) => state = lines;
}

final NotifierProvider<DismissedCart, List<SaleBasketLine>?>
dismissedCartProvider = NotifierProvider<DismissedCart, List<SaleBasketLine>?>(
  DismissedCart.new,
);

/// The outlet a sale is being rung up at: the chosen one if it is open, else
/// the first open outlet. Null when no outlet is open.
Outlet? chosenSaleOutlet(Iterable<Outlet> outlets, String? selectedId) {
  final List<Outlet> open = outlets
      .where((Outlet outlet) => outlet.active)
      .toList();
  if (open.isEmpty) return null;
  for (final Outlet outlet in open) {
    if (outlet.id == selectedId) return outlet;
  }
  return open.first;
}

/// How many of [productId] the chosen outlet holds, or null while the shelf is
/// still loading or there is no open outlet.
double? stockAtSaleOutlet(
  AsyncValue<List<StockLevel>> stock,
  String? outletId,
  String productId,
) {
  if (!stock.hasValue || outletId == null) return null;
  for (final StockLevel level in stock.value!) {
    if (level.outletId == outletId && level.productId == productId) {
      return level.qty;
    }
  }
  return 0;
}

/// The outlet the current sale leaves from.
///
/// Shared for the same reason as the basket: a product page adding to the sale
/// must check the shelf the till will actually sell from, not a different one.
class SelectedSaleOutlet extends Notifier<String?> {
  @override
  String? build() => null;

  void choose(String outletId) => state = outletId;
}

final NotifierProvider<SelectedSaleOutlet, String?> selectedSaleOutletProvider =
    NotifierProvider<SelectedSaleOutlet, String?>(SelectedSaleOutlet.new);
