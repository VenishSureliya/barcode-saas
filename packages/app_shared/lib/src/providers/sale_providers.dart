import 'dart:async';
import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../tenancy/tenancy_providers.dart';

/// One product in the sale being built, and how many of it.
///
/// The basket lives outside the Cart screen so the home-page search and a
/// product page can add to the same sale. The product is kept as a snapshot,
/// as a recorded line is: a catalogue edit is not a silent repricing of a
/// basket the counter has already read out.
class SaleBasketLine {
  const SaleBasketLine({required this.product, required this.quantity});

  final Product product;
  final double quantity;

  int get totalPaise => (product.pricePaise * quantity).round();
}

/// Stores the in-progress sale on this device, per signed-in person and
/// business.
///
/// The basket is a snapshot of the products the counter has read out, so the
/// JSON carries the product fields the basket shows and charges - not just an
/// id that a later catalogue edit could silently reprice. Closing the app does
/// not abandon the sale; opening it again restores the same lines.
class SaleBasketStore {
  static String keyFor(String businessId, String accountId) =>
      'gstock.basket.v1.$businessId.$accountId';

  Future<List<SaleBasketLine>> read({
    required String businessId,
    required String accountId,
  }) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String? raw = prefs.getString(keyFor(businessId, accountId));
      if (raw == null) return const <SaleBasketLine>[];
      final Object? decoded = jsonDecode(raw);
      if (decoded is! List<Object?>) return const <SaleBasketLine>[];
      final List<SaleBasketLine> lines = <SaleBasketLine>[];
      for (final Object? item in decoded) {
        if (item is! Map<String, dynamic>) continue;
        final Object? productRaw = item['product'];
        final Object? qtyRaw = item['quantity'];
        if (productRaw is! Map<String, dynamic> || qtyRaw is! num) continue;
        final double quantity = qtyRaw.toDouble();
        if (quantity <= 0) continue;
        final Object? id = productRaw['id'];
        final Object? name = productRaw['name'];
        final Object? unit = productRaw['unit'];
        final Object? price = productRaw['pricePaise'];
        if (id is! String ||
            name is! String ||
            unit is! String ||
            price is! num) {
          continue;
        }
        final Object? cost = productRaw['costPaise'];
        final Object? reorder = productRaw['reorderPoint'];
        final Object? created = productRaw['createdAt'];
        lines.add(
          SaleBasketLine(
            product: Product(
              id: id,
              businessId: businessId,
              name: name,
              unit: unit,
              costPaise: cost is num ? cost.toInt() : 0,
              pricePaise: price.toInt(),
              reorderPoint: reorder is num ? reorder.toDouble() : 0,
              active: productRaw['active'] is bool
                  ? productRaw['active'] as bool
                  : true,
              barcode: productRaw['barcode'] as String?,
              category: productRaw['category'] as String?,
              createdAt: created is String ? DateTime.tryParse(created) : null,
            ),
            quantity: quantity,
          ),
        );
      }
      return lines;
    } on Object {
      // A broken or unreadable device store must never block a sale; an empty
      // basket is the honest fallback.
      return const <SaleBasketLine>[];
    }
  }

  Future<void> write({
    required String businessId,
    required String accountId,
    required List<SaleBasketLine> lines,
  }) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      final String key = keyFor(businessId, accountId);
      final List<SaleBasketLine> valid = <SaleBasketLine>[
        for (final SaleBasketLine line in lines)
          if (line.quantity > 0) line,
      ];
      if (valid.isEmpty) {
        await prefs.remove(key);
        return;
      }
      await prefs.setString(
        key,
        jsonEncode(<Map<String, Object?>>[
          for (final SaleBasketLine line in valid)
            <String, Object?>{
              'product': <String, Object?>{
                'id': line.product.id,
                'name': line.product.name,
                'unit': line.product.unit,
                'costPaise': line.product.costPaise,
                'pricePaise': line.product.pricePaise,
                'reorderPoint': line.product.reorderPoint,
                'active': line.product.active,
                'barcode': line.product.barcode,
                'category': line.product.category,
                'createdAt': line.product.createdAt?.toIso8601String(),
              },
              'quantity': line.quantity,
            },
        ]),
      );
    } on Object {
      // Losing the draft on a device without storage is better than refusing
      // to build the sale.
    }
  }
}

final Provider<SaleBasketStore> saleBasketStoreProvider =
    Provider<SaleBasketStore>((Ref ref) => SaleBasketStore());

/// The one basket every sell path fills.
class SaleBasket extends Notifier<List<SaleBasketLine>> {
  String? _businessId;
  String? _accountId;
  int _generation = 0;
  bool _dirty = false;

  @override
  List<SaleBasketLine> build() {
    final String? businessId = ref.watch(businessIdProvider);
    final String? accountId = ref.watch(sessionProvider).value?.account.id;
    _businessId = businessId;
    _accountId = accountId;
    _dirty = false;
    final int generation = ++_generation;
    if (businessId != null && accountId != null) {
      unawaited(_restore(generation, businessId, accountId));
    }
    return const <SaleBasketLine>[];
  }

  Future<void> _restore(
    int generation,
    String businessId,
    String accountId,
  ) async {
    final List<SaleBasketLine> saved = await ref
        .read(saleBasketStoreProvider)
        .read(businessId: businessId, accountId: accountId);
    if (!ref.mounted || generation != _generation || _dirty) return;
    if (saved.isEmpty) return;
    state = List<SaleBasketLine>.unmodifiable(saved);
  }

  void _commit(List<SaleBasketLine> next) {
    final List<SaleBasketLine> frozen = List<SaleBasketLine>.unmodifiable(next);
    state = frozen;
    _dirty = true;
    final String? businessId = _businessId;
    final String? accountId = _accountId;
    if (businessId != null && accountId != null) {
      unawaited(
        ref
            .read(saleBasketStoreProvider)
            .write(businessId: businessId, accountId: accountId, lines: frozen),
      );
    }
  }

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
      _commit(<SaleBasketLine>[
        ...state,
        SaleBasketLine(product: product, quantity: 1),
      ]);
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
    if (!quantity.isFinite || quantity <= 0) {
      remove(productId);
      return;
    }
    if (!quantityAllowsFraction(state[index].product.unit) &&
        quantity != quantity.roundToDouble()) {
      return;
    }
    _replace(index, quantity);
  }

  void remove(String productId) {
    _commit(<SaleBasketLine>[
      for (final SaleBasketLine line in state)
        if (line.product.id != productId) line,
    ]);
  }

  void clear() => _commit(const <SaleBasketLine>[]);

  void _replace(int index, double quantity) {
    final List<SaleBasketLine> next = List<SaleBasketLine>.of(state);
    next[index] = SaleBasketLine(
      product: next[index].product,
      quantity: quantity,
    );
    _commit(next);
  }
}

/// Whether [unit] can be sold in fractions.
///
/// Weight, length and volume units (kg, g, l, ml, m) accept decimals such as
/// 1.5 kg or 12.5 m. Counted units (pc, box, dozen, pair) stay whole.
bool quantityAllowsFraction(String unit) {
  final String value = unit.trim().toLowerCase();
  const Set<String> whole = <String>{
    'pc',
    'pcs',
    'piece',
    'pieces',
    'unit',
    'units',
    'box',
    'boxes',
    'pack',
    'packs',
    'dozen',
    'dozens',
    'pair',
    'pairs',
  };
  return !whole.contains(value);
}

final NotifierProvider<SaleBasket, List<SaleBasketLine>> saleBasketProvider =
    NotifierProvider<SaleBasket, List<SaleBasketLine>>(SaleBasket.new);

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
