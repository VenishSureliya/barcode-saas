import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/prices_screen.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show AuthClientOptions, SupabaseClient;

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

/// Records the bulk update the screen asks for, and answers with the number of
/// products the database would have moved.
class _FakeRepository extends TenancyRepository {
  _FakeRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  int? percent;
  String? category;
  int? roundTo;

  @override
  Future<int> bulkUpdatePrices({
    required String businessId,
    required int percent,
    int roundToPaise = 100,
    String? category,
  }) async {
    this.percent = percent;
    roundTo = roundToPaise;
    this.category = category;
    return 2;
  }
}

Widget _app({Session session = demoSession, TenancyRepository? repository}) =>
    signedInApp(
      ShadApp(theme: AppTheme.light(), home: const PricesScreen()),
      session: session,
      repository: repository,
    );

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('an owner previews the move before it is written', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 2000));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    expect(find.text('Change list prices'), findsOneWidget);
    expect(find.textContaining('Type a percentage'), findsOneWidget);

    await tester.enterText(find.byType(ShadInput).first, '10');
    await tester.pumpAndSettle();

    // ₹6,500 + 10 % = ₹7,150 and ₹1,500 + 10 % = ₹1,650.
    expect(find.text('₹6,500 → ₹7,150'), findsOneWidget);
    expect(find.text('₹1,500 → ₹1,650'), findsOneWidget);
    expect(find.text('+10%'), findsNWidgets(2));
    expect(find.text('Apply to 2 products'), findsOneWidget);
  });

  testWidgets('a category narrows the preview to its own products', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 2000));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, '10');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lighting'));
    await tester.pumpAndSettle();

    expect(find.text('₹6,500 → ₹7,150'), findsNothing);
    expect(find.text('₹1,500 → ₹1,650'), findsOneWidget);
    expect(find.text('Apply to 1 product'), findsOneWidget);
  });

  testWidgets('applying sends the percentage, the step and the scope once', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 2000));
    final _FakeRepository repository = _FakeRepository();

    await tester.pumpWidget(_app(repository: repository));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, '10');
    await tester.pumpAndSettle();
    await tester.tap(find.text('₹10'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Apply to 2 products'));
    await tester.pumpAndSettle();

    expect(repository.percent, 10);
    expect(repository.roundTo, 1000);
    expect(repository.category, isNull);
    expect(find.text('Moved 2 prices'), findsOneWidget);
  });

  testWidgets('a move outside the allowed range is refused on the page', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 2000));

    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, '-95');
    await tester.pumpAndSettle();

    expect(find.textContaining('A change has to stay between'), findsOneWidget);
    final ShadButton apply = tester.widget<ShadButton>(
      find.ancestor(
        of: find.text('Apply to 2 products'),
        matching: find.byType(ShadButton),
      ),
    );
    expect(apply.enabled, isFalse);
  });

  testWidgets('an employee reads the history and cannot move a price', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));

    await tester.pumpWidget(_app(session: _employeeSession));
    await tester.pumpAndSettle();

    expect(find.text('Change list prices'), findsNothing);

    expect(find.text('Price history'), findsOneWidget);
    expect(find.text('₹7,800 → ₹8,200'), findsOneWidget);
    expect(find.text('+5%'), findsOneWidget);
    expect(find.text('cost ₹850 → ₹900'), findsOneWidget);
    expect(find.text('cost only'), findsOneWidget);
    // The second change has no actor the reader may see, so the row says so
    // with a dash rather than a guess.
    expect(find.textContaining('by —'), findsOneWidget);
  });

  testWidgets('an empty history explains itself at 200 % text on a phone', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 900));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(
      signedInApp(
        ShadApp(theme: AppTheme.light(), home: const PricesScreen()),
        priceChanges: const <PriceChange>[],
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Price history'), findsOneWidget);
    expect(find.textContaining('No price moved'), findsOneWidget);
  });
}
