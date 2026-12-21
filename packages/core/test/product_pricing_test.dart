import 'package:app_core/app_core.dart';
import 'package:test/test.dart';

PricingConfig _margin({
  int mrpPaise = 10000,
  double gst = 18,
  double margin = 20,
}) => PricingConfig.margin(
  mrpPaise: mrpPaise,
  gstPercentage: gst,
  marginPercentage: margin,
);

PricingConfig _discount({
  int mrpPaise = 10000,
  double gst = 18,
  double selling = 50,
  double purchasing = 65,
}) => PricingConfig.discount(
  mrpPaise: mrpPaise,
  gstPercentage: gst,
  sellingDiscountPercentage: selling,
  purchasingDiscountPercentage: purchasing,
);

void main() {
  group('margin pricing', () {
    test('adds the margin and then GST to MRP for the selling price', () {
      final ProductPrices prices = calculateProductPrices(
        pricing: _margin(),
        manualPurchaseCostPaise: 7000,
      );

      // ₹100 + 20 % = ₹120; + 18 % GST = ₹141.60.
      expect(prices.sellingPricePaise, 14160);
      // The shopkeeper's purchase cost stays the cost they entered.
      expect(prices.purchasingPricePaise, 7000);
    });

    test('changing the margin updates only the calculated selling price', () {
      final ProductPrices prices = calculateProductPrices(
        pricing: _margin(margin: 10),
        manualPurchaseCostPaise: 7000,
      );

      // ₹100 + 10 % = ₹110; + 18 % GST = ₹129.80.
      expect(prices.sellingPricePaise, 12980);
      expect(prices.purchasingPricePaise, 7000);
    });
  });

  group('discount pricing', () {
    test('calculates selling and purchasing prices independently', () {
      final ProductPrices prices = calculateProductPrices(
        pricing: _discount(),
        manualPurchaseCostPaise: 99999,
      );

      // Selling: ₹100 - 50 % = ₹50; + 18 % GST = ₹59.
      expect(prices.sellingPricePaise, 5900);
      // Purchasing: ₹100 - 65 % = ₹35; + 18 % GST = ₹41.30.
      expect(prices.purchasingPricePaise, 4130);
    });

    test('the two discounts can be changed separately', () {
      final ProductPrices prices = calculateProductPrices(
        pricing: _discount(selling: 20, purchasing: 40),
        manualPurchaseCostPaise: 0,
      );

      expect(prices.sellingPricePaise, 9440); // 80 * 1.18
      expect(prices.purchasingPricePaise, 7080); // 60 * 1.18
    });

    test('zero discount still applies GST to MRP', () {
      final ProductPrices prices = calculateProductPrices(
        pricing: _discount(selling: 0, purchasing: 0),
        manualPurchaseCostPaise: 0,
      );

      expect(prices.sellingPricePaise, 11800);
      expect(prices.purchasingPricePaise, 11800);
    });
  });

  group('validation', () {
    test('valid margin and discount configurations pass', () {
      expect(_margin().validationError(manualPurchaseCostPaise: 7000), isNull);
      expect(_discount().validationError(), isNull);
    });

    test('margin cannot be negative and GST stays within 0 to 100', () {
      expect(
        _margin(margin: -1).validationError(manualPurchaseCostPaise: 0),
        'Margin percentage must be zero or more.',
      );
      expect(
        _margin(gst: 101).validationError(manualPurchaseCostPaise: 0),
        'GST must be between 0 and 100.',
      );
      expect(
        _margin(gst: -1).validationError(manualPurchaseCostPaise: 0),
        'GST must be between 0 and 100.',
      );
    });

    test('margin cannot silently carry discount fields', () {
      const PricingConfig mixed = PricingConfig(
        method: PricingMethod.margin,
        mrpPaise: 10000,
        gstPercentage: 18,
        marginPercentage: 20,
        sellingDiscountPercentage: 50,
        purchasingDiscountPercentage: 65,
      );
      expect(mixed.validationError(), isNotNull);
    });

    test('discounts must stay between 0 and 100', () {
      expect(
        _discount(selling: 101).validationError(),
        'Selling discount must be between 0 and 100.',
      );
      expect(
        _discount(purchasing: -1).validationError(),
        'Purchasing discount must be between 0 and 100.',
      );
    });

    test(
      'discount products cannot carry a margin and MRP cannot be negative',
      () {
        const PricingConfig mixed = PricingConfig(
          method: PricingMethod.discount,
          mrpPaise: 10000,
          gstPercentage: 18,
          marginPercentage: 20,
          sellingDiscountPercentage: 50,
          purchasingDiscountPercentage: 65,
        );
        expect(mixed.validationError(), isNotNull);
        expect(
          _margin(mrpPaise: -1).validationError(manualPurchaseCostPaise: 0),
          'MRP must be zero or more.',
        );
      },
    );
  });

  group('storage shape', () {
    test('margin and discount rows carry only their own fields', () {
      final Map<String, Object?> margin = _margin().toRow();
      expect(margin['pricing_method'], 'margin');
      expect(margin['margin_percentage'], 20);
      expect(margin['selling_discount_percentage'], isNull);
      expect(margin['purchasing_discount_percentage'], isNull);

      final Map<String, Object?> discount = _discount().toRow();
      expect(discount['pricing_method'], 'discount');
      expect(discount['margin_percentage'], isNull);
      expect(discount['selling_discount_percentage'], 50);
      expect(discount['purchasing_discount_percentage'], 65);
    });

    test('a stored row reads back as the same configuration', () {
      final PricingConfig restored = PricingConfig.fromRow(_discount().toRow());
      expect(restored.method, PricingMethod.discount);
      expect(restored.mrpPaise, 10000);
      expect(restored.gstPercentage, 18);
      expect(restored.marginPercentage, isNull);
      expect(restored.sellingDiscountPercentage, 50);
      expect(restored.purchasingDiscountPercentage, 65);
    });

    test(
      'a legacy row without pricing columns becomes margin at its price',
      () {
        final PricingConfig legacy = PricingConfig.fromRow(
          const <String, dynamic>{'price_paise': 650000},
        );
        expect(legacy.method, PricingMethod.margin);
        expect(legacy.mrpPaise, 650000);
        expect(legacy.gstPercentage, 0);
        expect(legacy.marginPercentage, 0);
        expect(legacy.sellingDiscountPercentage, isNull);
        expect(legacy.purchasingDiscountPercentage, isNull);
      },
    );

    test('the default GST is 18 percent', () {
      expect(PricingConfig.defaultGstPercentage, 18);
    });
  });
}
