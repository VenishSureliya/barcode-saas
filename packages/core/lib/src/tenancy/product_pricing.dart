/// Product-wise pricing: one method per product, one arithmetic shared by the
/// form, the catalogue and the database checks.
///
/// Margin products add a percentage to MRP, then GST, for their selling price;
/// the purchase cost stays the shopkeeper's own figure. Discount products work
/// back from MRP with independent selling and purchasing discounts, then GST,
/// so both the selling price and the purchase cost are calculated.
library;

/// How a product's selling and purchase prices are worked out.
enum PricingMethod {
  margin('Margin'),
  discount('Discount');

  const PricingMethod(this.label);

  /// The word shown in the form and the stored value's UI spelling.
  final String label;

  static PricingMethod parse(Object? raw) =>
      raw == 'discount' ? discount : margin;
}

/// One product's pricing configuration, stored with the product.
class PricingConfig {
  const PricingConfig.margin({
    required this.mrpPaise,
    required this.gstPercentage,
    required this.marginPercentage,
  }) : method = PricingMethod.margin,
       sellingDiscountPercentage = null,
       purchasingDiscountPercentage = null;

  const PricingConfig.discount({
    required this.mrpPaise,
    required this.gstPercentage,
    required this.sellingDiscountPercentage,
    required this.purchasingDiscountPercentage,
  }) : method = PricingMethod.discount,
       marginPercentage = null;

  /// Direct constructor used when reading a stored row or testing a mixed
  /// shape; normal callers use the named constructors above.
  const PricingConfig({
    required this.method,
    required this.mrpPaise,
    required this.gstPercentage,
    this.marginPercentage,
    this.sellingDiscountPercentage,
    this.purchasingDiscountPercentage,
  });

  /// The rate a new product starts with; kept editable per product.
  static const double defaultGstPercentage = 18;

  /// The upper bound shared by GST and both discount percentages.
  static const double maxPercentage = 100;

  final PricingMethod method;
  final int mrpPaise;
  final double gstPercentage;
  final double? marginPercentage;
  final double? sellingDiscountPercentage;
  final double? purchasingDiscountPercentage;

  /// Migrated products had a selling price and no method. Treating that price
  /// as MRP with 0 % margin and 0 % GST reproduces the old selling price.
  static PricingConfig legacy({required int pricePaise}) =>
      PricingConfig.margin(
        mrpPaise: pricePaise,
        gstPercentage: 0,
        marginPercentage: 0,
      );

  /// Returns why this configuration cannot be saved, or null when it is valid.
  String? validationError({int? manualPurchaseCostPaise}) {
    if (mrpPaise < 0) return 'MRP must be zero or more.';
    if (!gstPercentage.isFinite ||
        gstPercentage < 0 ||
        gstPercentage > maxPercentage) {
      return 'GST must be between 0 and 100.';
    }
    switch (method) {
      case PricingMethod.margin:
        final double? margin = marginPercentage;
        if (margin == null || !margin.isFinite || margin < 0) {
          return 'Margin percentage must be zero or more.';
        }
        if (sellingDiscountPercentage != null ||
            purchasingDiscountPercentage != null) {
          return 'A margin product cannot carry discount percentages.';
        }
        if (manualPurchaseCostPaise != null && manualPurchaseCostPaise < 0) {
          return 'Purchase cost must be zero or more.';
        }
      case PricingMethod.discount:
        if (marginPercentage != null) {
          return 'A discount product cannot carry a margin percentage.';
        }
        final double? selling = sellingDiscountPercentage;
        if (selling == null ||
            !selling.isFinite ||
            selling < 0 ||
            selling > maxPercentage) {
          return 'Selling discount must be between 0 and 100.';
        }
        final double? purchasing = purchasingDiscountPercentage;
        if (purchasing == null ||
            !purchasing.isFinite ||
            purchasing < 0 ||
            purchasing > maxPercentage) {
          return 'Purchasing discount must be between 0 and 100.';
        }
    }
    return null;
  }

  /// The product row columns; unused percentages are explicitly null so a
  /// method switch clears the other method's values.
  Map<String, Object?> toRow() => <String, Object?>{
    'pricing_method': method.name,
    'mrp_paise': mrpPaise,
    'gst_percentage': gstPercentage,
    'margin_percentage': marginPercentage,
    'selling_discount_percentage': sellingDiscountPercentage,
    'purchasing_discount_percentage': purchasingDiscountPercentage,
  };

  /// Reads stored columns, falling back to the migrated margin shape for rows
  /// written before pricing configuration existed.
  static PricingConfig fromRow(Map<String, dynamic> row) {
    final String? methodName = row['pricing_method'] as String?;
    if (methodName == null) {
      return legacy(pricePaise: _int(row['price_paise']));
    }
    final PricingMethod method = PricingMethod.parse(methodName);
    final int mrp = _int(row['mrp_paise'] ?? row['price_paise']);
    final double gst = _double(row['gst_percentage']);
    if (method == PricingMethod.discount) {
      return PricingConfig.discount(
        mrpPaise: mrp,
        gstPercentage: gst,
        sellingDiscountPercentage:
            _doubleNullable(row['selling_discount_percentage']) ?? 0,
        purchasingDiscountPercentage:
            _doubleNullable(row['purchasing_discount_percentage']) ?? 0,
      );
    }
    return PricingConfig.margin(
      mrpPaise: mrp,
      gstPercentage: gst,
      marginPercentage: _doubleNullable(row['margin_percentage']) ?? 0,
    );
  }

  static int _int(Object? raw) {
    if (raw is num) return raw.toInt();
    if (raw is String) return int.tryParse(raw) ?? 0;
    return 0;
  }

  static double _double(Object? raw) => _doubleNullable(raw) ?? 0;

  static double? _doubleNullable(Object? raw) {
    if (raw is num) return raw.toDouble();
    if (raw is String) return double.tryParse(raw);
    return null;
  }
}

/// The two money numbers a pricing configuration produces.
class ProductPrices {
  const ProductPrices({
    required this.sellingPricePaise,
    required this.purchasingPricePaise,
  });

  final int sellingPricePaise;
  final int purchasingPricePaise;
}

/// The one place the formulas live.
///
/// Selling price = MRP × method factor × (1 + GST% / 100).
/// For margin, the method factor is (1 + Margin% / 100) and the purchase cost
/// is [manualPurchaseCostPaise]. For discount, the method factors are
/// (1 - Selling Discount% / 100) and (1 - Purchasing Discount% / 100).
ProductPrices calculateProductPrices({
  required PricingConfig pricing,
  required int manualPurchaseCostPaise,
}) {
  final double gstFactor = 1 + pricing.gstPercentage / 100;
  switch (pricing.method) {
    case PricingMethod.margin:
      final double marginFactor = 1 + (pricing.marginPercentage ?? 0) / 100;
      return ProductPrices(
        sellingPricePaise: (pricing.mrpPaise * marginFactor * gstFactor)
            .round(),
        purchasingPricePaise: manualPurchaseCostPaise,
      );
    case PricingMethod.discount:
      final double sellingFactor =
          1 - (pricing.sellingDiscountPercentage ?? 0) / 100;
      final double purchasingFactor =
          1 - (pricing.purchasingDiscountPercentage ?? 0) / 100;
      return ProductPrices(
        sellingPricePaise: (pricing.mrpPaise * sellingFactor * gstFactor)
            .round(),
        purchasingPricePaise: (pricing.mrpPaise * purchasingFactor * gstFactor)
            .round(),
      );
  }
}
