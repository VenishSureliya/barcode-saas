import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/inventory_screen.dart';
import 'package:app_shared/src/screens/manage_screen.dart';
import 'package:app_shared/src/screens/restock_screen.dart';
import 'package:app_shared/src/widgets/inventory/product_detail_page.dart';
import 'package:app_shared/src/widgets/ui/stat_tile.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Widget _manageScope({required Override team}) => ProviderScope(
  overrides: <Override>[
    businessIdProvider.overrideWithValue(demoBusinessId),
    team,
    joinRequestsProvider.overrideWith((Ref ref) async => const <JoinRequest>[]),
    changeRequestsProvider.overrideWith(
      (Ref ref) async => const <ChangeRequest>[],
    ),
    businessKeysProvider.overrideWith((Ref ref) async => const <BusinessKey>[]),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    outletComparisonProvider.overrideWith(
      (Ref ref) async => demoOutletSnapshots,
    ),
    stockLevelsProvider.overrideWith((Ref ref) async => demoStock),
    productsProvider.overrideWith((Ref ref) async => demoProducts),
  ],
  child: ShadApp(
    theme: AppTheme.light(),
    home: const ManageScreen(role: BusinessRole.owner),
  ),
);

Widget _restockScope(Future<RestockPlan> Function(Ref ref) build) =>
    ProviderScope(
      overrides: <Override>[
        businessIdProvider.overrideWithValue(demoBusinessId),
        restockPlanProvider.overrideWith(build),
      ],
      child: ShadApp(theme: AppTheme.light(), home: const RestockScreen()),
    );

Widget _inventoryScope({
  List<Product>? products,
  required List<Override> reads,
}) => ProviderScope(
  overrides: <Override>[
    businessIdProvider.overrideWithValue(demoBusinessId),
    roleProvider.overrideWithValue(BusinessRole.owner),
    productsProvider.overrideWith((Ref ref) async => products ?? demoProducts),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    changeRequestsProvider.overrideWith(
      (Ref ref) async => const <ChangeRequest>[],
    ),
    myChangeRequestsProvider.overrideWith(
      (Ref ref) async => const <ChangeRequest>[],
    ),
    ...reads,
  ],
  child: ShadApp(theme: AppTheme.light(), home: const InventoryScreen()),
);

Widget _detailScope({
  required Product product,
  required List<Override> reads,
}) => ProviderScope(
  overrides: <Override>[
    businessIdProvider.overrideWithValue(demoBusinessId),
    roleProvider.overrideWithValue(BusinessRole.owner),
    productsProvider.overrideWith((Ref ref) async => demoProducts),
    outletsProvider.overrideWith((Ref ref) async => demoOutlets),
    stockMovementsProvider.overrideWith(
      (Ref ref, String productId) async => const <StockMovement>[],
    ),
    ...reads,
  ],
  child: ShadApp(
    theme: AppTheme.light(),
    home: ProductDetailPage(product: product),
  ),
);

Member _owner(String id, String name, {bool active = true}) => Member(
  membershipId: id,
  userId: '00000000-0000-0000-0000-0000000000$id',
  fullName: name,
  role: BusinessRole.owner,
  active: active,
  joinedAt: DateTime(2026, 12, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  group('manage team states', () {
    testWidgets('loading the team never shows zero owners or delete business', (
      WidgetTester tester,
    ) async {
      _sized(tester, const Size(1100, 1600));
      final Completer<List<Member>> teamGate = Completer<List<Member>>();
      await tester.pumpWidget(
        _manageScope(
          team: teamProvider.overrideWith((Ref ref) => teamGate.future),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('reading the team…'), findsNWidgets(2));
      expect(find.text('Reading your team…'), findsOneWidget);
      expect(find.text('Delete business'), findsNothing);
      expect(find.text('This business'), findsNothing);
      expect(find.text('you are the only owner'), findsNothing);
      expect(find.text('nobody yet'), findsNothing);
      expect(find.text('You are the first owner.'), findsNothing);

      teamGate.complete(demoTeam);
      await tester.pumpAndSettle();

      expect(find.text('—'), findsNothing);
      expect(find.text('This business'), findsOneWidget);
      expect(find.text('Delete business'), findsOneWidget);
      expect(find.text('you are the only owner'), findsOneWidget);
    });

    testWidgets(
      'a failed team read shows placeholders and an error, not zero',
      (WidgetTester tester) async {
        _sized(tester, const Size(1100, 1600));
        await tester.pumpWidget(
          _manageScope(
            team: teamProvider.overrideWith(
              (Ref ref) async =>
                  throw const TenancyFailure('The team could not be read.'),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('—'), findsNWidgets(2));
        expect(find.text('could not read the team'), findsNWidgets(2));
        expect(find.text('The team could not be read.'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(find.text('Delete business'), findsNothing);
        expect(find.text('This business'), findsNothing);
        expect(find.text('you are the only owner'), findsNothing);
        expect(find.text('nobody yet'), findsNothing);
        expect(find.text('You are the first owner.'), findsNothing);
      },
    );

    testWidgets('owner count and footer follow the loaded team', (
      WidgetTester tester,
    ) async {
      _sized(tester, const Size(1100, 1600));
      await tester.pumpWidget(
        _manageScope(
          team: teamProvider.overrideWith(
            (Ref ref) async => <Member>[
              _owner('1', 'Venish Sureliya'),
              _owner('2', 'Asha Patel'),
            ],
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('—'), findsNothing);
      final List<StatTile> tiles = tester
          .widgetList<StatTile>(find.byType(StatTile))
          .toList();
      expect(
        tiles.singleWhere((StatTile tile) => tile.label == 'People').value,
        '2',
      );
      expect(
        tiles.singleWhere((StatTile tile) => tile.label == 'Owners').value,
        '2',
      );
      expect(find.text('Delete business'), findsNothing);
      expect(
        find.text('With 2 owners, leaving is a request to the developer.'),
        findsOneWidget,
      );
      expect(find.text('Request to leave'), findsOneWidget);
    });
  });

  group('restock summary states', () {
    testWidgets('the order waits for the plan instead of showing zeros', (
      WidgetTester tester,
    ) async {
      _sized(tester, const Size(1100, 1600));
      final Completer<RestockPlan> planGate = Completer<RestockPlan>();
      await tester.pumpWidget(_restockScope((Ref ref) => planGate.future));
      await tester.pump();

      expect(find.text('The order'), findsNothing);
      expect(find.text('Purchase list'), findsNothing);
      expect(find.text('₹0'), findsNothing);
      expect(find.text('0'), findsNothing);
      expect(find.text('Building the purchase list…'), findsOneWidget);
      expect(
        tester
            .widget<ShadButton>(find.widgetWithText(ShadButton, 'Copy list'))
            .onPressed,
        isNull,
      );

      planGate.complete(
        planRestock(
          products: demoProducts,
          onHand: const <String, double>{'p1': 0, 'p2': 12},
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('The order'), findsOneWidget);
      expect(find.text('Purchase list'), findsOneWidget);
      expect(find.text('₹57,600'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text('20'), findsOneWidget);
      expect(
        tester
            .widget<ShadButton>(find.widgetWithText(ShadButton, 'Copy list'))
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('a failed plan shows the error with no zero summary', (
      WidgetTester tester,
    ) async {
      _sized(tester, const Size(1100, 1600));
      await tester.pumpWidget(
        _restockScope(
          (Ref ref) async =>
              throw const TenancyFailure('The plan could not be built.'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('The order'), findsNothing);
      expect(find.text('Purchase list'), findsNothing);
      expect(find.text('₹0'), findsNothing);
      expect(find.text('0'), findsNothing);
      expect(find.text('The plan could not be built.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(
        tester
            .widget<ShadButton>(find.widgetWithText(ShadButton, 'Copy list'))
            .onPressed,
        isNull,
      );
    });
  });

  group('inventory stock states', () {
    testWidgets('pending stock shows placeholders, not zero or not stocked', (
      WidgetTester tester,
    ) async {
      _sized(tester, const Size(1100, 1600));
      final Completer<List<StockLevel>> stockGate =
          Completer<List<StockLevel>>();
      await tester.pumpWidget(
        _inventoryScope(
          reads: <Override>[
            stockLevelsProvider.overrideWith((Ref ref) => stockGate.future),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      expect(find.text('not stocked yet'), findsNothing);
      expect(find.text('Low'), findsNothing);
      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('Reading stock…'), findsNWidgets(2));
      expect(find.text('0 on hand'), findsNothing);

      stockGate.complete(demoStock);
      await tester.pumpAndSettle();

      expect(find.text('—'), findsNothing);
      expect(find.text('Low'), findsWidgets);
      expect(find.text('not stocked yet'), findsOneWidget);
    });

    testWidgets('failed stock shows an error and unknown placeholders', (
      WidgetTester tester,
    ) async {
      _sized(tester, const Size(1100, 1600));
      await tester.pumpWidget(
        _inventoryScope(
          reads: <Override>[
            stockLevelsProvider.overrideWith(
              (Ref ref) async =>
                  throw const TenancyFailure('Stock could not be loaded.'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('not stocked yet'), findsNothing);
      expect(find.text('Low'), findsNothing);
      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('Stock unavailable'), findsNWidgets(2));
      expect(find.text('Stock could not be read.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('0 on hand'), findsNothing);
    });
  });

  group('product detail stock states', () {
    testWidgets('pending stock shows placeholders instead of zero figures', (
      WidgetTester tester,
    ) async {
      _sized(tester, const Size(1100, 1600));
      final Completer<List<StockLevel>> stockGate =
          Completer<List<StockLevel>>();
      await tester.pumpWidget(
        _detailScope(
          product: demoProducts[1],
          reads: <Override>[
            stockLevelsProvider.overrideWith((Ref ref) => stockGate.future),
          ],
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 20));

      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('reading stock…'), findsNWidgets(2));
      expect(find.text('Reading stock…'), findsNWidgets(2));
      expect(find.text('0 pc'), findsNothing);
      expect(find.text('₹0'), findsNothing);
      expect(find.text('12 pc'), findsNothing);
      expect(find.text('Nothing is on a shelf right now.'), findsNothing);
      expect(find.text('at or below the reorder point of 20 pc'), findsNothing);

      stockGate.complete(demoStock);
      await tester.pumpAndSettle();

      expect(find.text('12 pc'), findsOneWidget);
      expect(find.text('3 pc'), findsOneWidget);
      expect(find.text('9 pc'), findsOneWidget);
      expect(find.text('—'), findsNothing);
      expect(
        find.text('One shelf per outlet. The count above is these added up.'),
        findsOneWidget,
      );
    });

    testWidgets('failed stock shows an error instead of zero stock value', (
      WidgetTester tester,
    ) async {
      _sized(tester, const Size(1100, 1600));
      await tester.pumpWidget(
        _detailScope(
          product: demoProducts[1],
          reads: <Override>[
            stockLevelsProvider.overrideWith(
              (Ref ref) async =>
                  throw const TenancyFailure('Stock could not be loaded.'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('—'), findsNWidgets(2));
      expect(find.text('stock could not be read'), findsNWidgets(2));
      expect(find.text('Stock could not be read.'), findsOneWidget);
      expect(find.text('Stock could not be loaded.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(find.text('0 pc'), findsNothing);
      expect(find.text('₹0'), findsNothing);
      expect(find.text('12 pc'), findsNothing);
      expect(find.text('Nothing is on a shelf right now.'), findsNothing);
    });
  });
}
