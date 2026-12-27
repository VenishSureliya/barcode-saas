import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/prices_screen.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

const Session _employeeSession = Session(
  account: demoAccount,
  fullName: 'Asha Patel',
  memberships: <Membership>[
    Membership(
      businessId: demoBusinessId,
      businessName: 'Kavach Traders',
      role: BusinessRole.employee,
    ),
  ],
);

void _smallPhoneAt200(WidgetTester tester, {double height = 1400}) {
  tester.view.physicalSize = Size(390, height);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  testWidgets('price preview restacks at 390 px and 200 % with big prices', (
    WidgetTester tester,
  ) async {
    _smallPhoneAt200(tester, height: 2400);
    const String name = 'Basalt 65% Mechanical Keyboard Special Edition';
    final List<Product> products = <Product>[
      Product(
        id: 'p-big',
        businessId: demoBusinessId,
        name: name,
        unit: 'pc',
        category: 'Desk',
        costPaise: 8000000,
        pricePaise: 12500000,
        reorderPoint: 5,
        active: true,
        createdAt: DateTime(2026, 12, 1),
      ),
    ];

    await tester.pumpWidget(
      signedInApp(
        ShadApp(theme: AppTheme.light(), home: const PricesScreen()),
        products: products,
        priceChanges: <PriceChange>[
          PriceChange(
            id: 'pc-empty',
            productName: 'History item',
            oldPricePaise: 150000,
            newPricePaise: 150000,
            oldCostPaise: 80000,
            newCostPaise: 80000,
            changedAt: DateTime(2026, 12, 4, 11, 5),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    // The field carries a persistent visible label, not only a placeholder.
    expect(find.text('Change %'), findsOneWidget);
    expect(find.text('e.g. 5 or -10'), findsOneWidget);

    await tester.enterText(find.byType(ShadInput).first, '10');
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('₹1,25,000 → ₹1,37,500'), findsOneWidget);
    expect(find.text('+10%'), findsOneWidget);
    // The label stays visible once the example placeholder gives way to text.
    expect(find.text('Change %'), findsOneWidget);
    expect(find.text('e.g. 5 or -10'), findsNothing);

    final Finder nameText = find.text(name);
    expect(nameText, findsOneWidget);
    final RenderParagraph nameParagraph = tester.renderObject<RenderParagraph>(
      nameText,
    );
    final RenderParagraph priceParagraph = tester.renderObject<RenderParagraph>(
      find.text('₹1,25,000 → ₹1,37,500'),
    );
    expect(nameParagraph.didExceedMaxLines, isFalse);
    expect(priceParagraph.didExceedMaxLines, isFalse);
    // Name on top, old -> new price and percent wrapped beneath it.
    expect(
      tester.getTopLeft(find.text('₹1,25,000 → ₹1,37,500')).dy,
      greaterThan(tester.getRect(nameText).bottom - 0.5),
    );
    expect(
      tester.getTopLeft(find.text('+10%')).dy,
      greaterThan(tester.getRect(nameText).bottom - 0.5),
    );
  });

  testWidgets('price history restacks at 390 px and 200 % with big prices', (
    WidgetTester tester,
  ) async {
    _smallPhoneAt200(tester, height: 2200);
    const String name = 'Solstice Desk Lamp Extra Long Collector Edition';
    const String price = '₹1,25,000 → ₹1,37,500';
    const String cost = 'cost ₹80,000 → ₹85,000';

    await tester.pumpWidget(
      signedInApp(
        ShadApp(theme: AppTheme.light(), home: const PricesScreen()),
        session: _employeeSession,
        priceChanges: <PriceChange>[
          PriceChange(
            id: 'pc-big',
            productName: name,
            oldPricePaise: 12500000,
            newPricePaise: 13750000,
            oldCostPaise: 8000000,
            newCostPaise: 8500000,
            changedAt: DateTime(2026, 12, 7, 16, 20),
            actorName: 'Venish Sureliya',
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text(name), findsOneWidget);
    expect(find.text(price), findsOneWidget);
    expect(find.text(cost), findsOneWidget);
    expect(find.text('+10%'), findsOneWidget);

    for (final String text in <String>[name, price, cost]) {
      final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(
        find.text(text),
      );
      expect(paragraph.didExceedMaxLines, isFalse, reason: text);
    }
    // The name leads; the price, cost and percentage wrap under it instead of
    // squeezing the name into a narrow column.
    final Rect nameRect = tester.getRect(find.text(name));
    expect(
      tester.getTopLeft(find.text(price)).dy,
      greaterThan(nameRect.bottom - 0.5),
    );
    expect(
      tester.getTopLeft(find.text(cost)).dy,
      greaterThan(nameRect.bottom - 0.5),
    );
  });
}
