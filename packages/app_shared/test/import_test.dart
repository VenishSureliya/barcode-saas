import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/import_screen.dart';
import 'package:app_shared/src/widgets/ui/page_action.dart';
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

/// Records the rows the review decided to write, and answers as the database
/// would: the counts it actually performed, not the counts the screen hoped for.
class _FakeRepository extends TenancyRepository {
  _FakeRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  final List<List<Map<String, Object?>>> imports =
      <List<Map<String, Object?>>>[];

  Object? failure;

  @override
  Future<ImportOutcome> importCatalogue({
    required String businessId,
    required List<Map<String, Object?>> rows,
  }) async {
    if (failure case final Object error) throw error;
    imports.add(rows);
    return ImportOutcome(created: 1, updated: 1, movements: 1);
  }
}

/// The import screen at its real address, inside the app's router: applying a
/// catalogue navigates back to Inventory, so the page needs somewhere to go.
Widget _app(Widget home, {Session? session, TenancyRepository? repository}) =>
    routedApp(
      AppPath.catalogueImport,
      session: session ?? demoSession,
      repository: repository,
    );

void _sized(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const String _file =
    'name,unit,cost,price,reorder,opening_qty,outlet\n'
    'Basalt 65% Keyboard,pc,4200,7000,12\n'
    'Paper Cups,kg,45,90,6,12,Station Road';

Finder _action(String label) => find.byWidgetPredicate(
  (Widget widget) => widget is PageAction && widget.label == label,
);

Future<void> _review(WidgetTester tester, String csv) async {
  await tester.enterText(find.byType(ShadInput).first, csv);
  await tester.pumpAndSettle();
  await tester.ensureVisible(_action('Review'));
  await tester.pumpAndSettle();
  await tester.tap(_action('Review'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Review cannot be pressed until there is a file', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));

    await tester.pumpWidget(_app(const ImportScreen()));
    await tester.pumpAndSettle();

    ShadButton review() =>
        tester.widget<ShadButton>(find.widgetWithText(ShadButton, 'Review'));

    expect(review().enabled, isFalse);

    await tester.enterText(find.byType(ShadInput).first, 'name,cost\nMug,45');
    await tester.pumpAndSettle();

    expect(review().enabled, isTrue);
  });

  testWidgets('a review says what the file would create and update', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));

    await tester.pumpWidget(_app(const ImportScreen()));
    await tester.pumpAndSettle();

    await _review(tester, _file);

    expect(find.text('What will happen'), findsOneWidget);
    expect(find.text('New products'), findsOneWidget);
    expect(find.text('Updates'), findsOneWidget);
    expect(find.text('Opening stock'), findsOneWidget);
    // 12 units into Station Road, named from the file, not an id.
    expect(find.textContaining('12 into Station Road'), findsOneWidget);
    expect(find.text('Paper Cups'), findsOneWidget);
    expect(find.text('Apply 2 products'), findsOneWidget);
  });

  testWidgets('applying sends one row per change and reports the outcome', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));
    final _FakeRepository repository = _FakeRepository();

    await tester.pumpWidget(_app(const ImportScreen(), repository: repository));
    await tester.pumpAndSettle();

    await _review(tester, _file);
    await tester.tap(find.text('Apply 2 products'));
    await tester.pumpAndSettle();

    expect(repository.imports, hasLength(1));
    final List<Map<String, Object?>> rows = repository.imports.single;
    expect(rows, hasLength(2));

    final Map<String, Object?> created = rows.singleWhere(
      (Map<String, Object?> row) => row['name'] == 'Paper Cups',
    );
    expect(created['product_id'], isNull);
    expect(created['opening_qty'], 12);
    expect(created['outlet_id'], demoSecondOutletId);

    final Map<String, Object?> updated = rows.singleWhere(
      (Map<String, Object?> row) => row['name'] == 'Basalt 65% Keyboard',
    );
    expect(updated['product_id'], 'p1');
    expect(updated['price_paise'], 700000);
    // Opening stock is only for a new product; the update leaves the shelf.
    expect(updated['opening_qty'], 0);

    expect(find.text('Imported 2 products'), findsOneWidget);
    expect(find.text('1 new, 1 updated, 1 opening movements.'), findsOneWidget);
  });

  testWidgets('a bad file is reported and nothing can be applied', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));

    await tester.pumpWidget(_app(const ImportScreen()));
    await tester.pumpAndSettle();

    await _review(tester, 'unit,cost\npc,10');

    expect(find.text('The file needs a name column.'), findsOneWidget);
    expect(find.text('What will happen'), findsNothing);
    expect(find.textContaining('Apply '), findsNothing);
  });

  testWidgets('rows that need fixing disable the apply', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));

    await tester.pumpWidget(_app(const ImportScreen()));
    await tester.pumpAndSettle();

    await _review(tester, 'name,cost\nMug,not a number\nPaper Cups,45');

    expect(find.text('Needs fixing'), findsOneWidget);
    expect(find.textContaining('is not a cost'), findsOneWidget);

    final Finder apply = find.widgetWithText(ShadButton, 'Apply 1 product');
    expect(tester.widget<ShadButton>(apply).enabled, isFalse);
  });

  testWidgets('an employee is told the import is an owner task', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));

    await tester.pumpWidget(
      _app(const ImportScreen(), session: _employeeSession),
    );
    await tester.pumpAndSettle();

    expect(find.text('An owner does the import'), findsOneWidget);
    expect(find.byType(ShadInput), findsNothing);
  });

  testWidgets('a phone at 200 % text keeps the review readable', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(390, 900));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(_app(const ImportScreen()));
    await tester.pumpAndSettle();

    await _review(tester, _file);

    expect(tester.takeException(), isNull);
    expect(find.text('What will happen'), findsOneWidget);
    final double width = tester.getSize(find.text('What will happen')).width;
    expect(width, lessThan(390));
  });

  testWidgets('the CSV box keeps its visible and spoken label while typing', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));
    final SemanticsHandle semantics = tester.ensureSemantics();

    await tester.pumpWidget(_app(const ImportScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Catalogue CSV'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(ShadInput).first).label,
      contains('Catalogue CSV'),
    );

    await tester.enterText(find.byType(ShadInput).first, 'name\nMug');
    await tester.pumpAndSettle();

    expect(find.text('Catalogue CSV'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(ShadInput).first).label,
      contains('Catalogue CSV'),
    );
    expect(
      find.text('name,unit,cost,price\nMug,pc,120,250'),
      findsNothing,
      reason: 'the example placeholder steps aside once a file is pasted',
    );
    semantics.dispose();
  });

  testWidgets('a failed import never shows the raw exception', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));
    final _FakeRepository repository = _FakeRepository()
      ..failure = StateError('internal secret');

    await tester.pumpWidget(_app(const ImportScreen(), repository: repository));
    await tester.pumpAndSettle();

    await _review(tester, _file);
    await tester.tap(find.text('Apply 2 products'));
    await tester.pumpAndSettle();

    expect(find.textContaining('internal secret'), findsNothing);
    expect(find.text('The import was not applied'), findsOneWidget);
    expect(
      find.text('Something went wrong. Nothing was saved. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('a new-row action uses the readable link colour in dark mode', (
    WidgetTester tester,
  ) async {
    _sized(tester, const Size(1200, 1600));

    await tester.pumpWidget(
      signedInApp(ShadApp(theme: AppTheme.dark(), home: const ImportScreen())),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(ShadInput).first, _file);
    await tester.pumpAndSettle();
    await tester.ensureVisible(_action('Review'));
    await tester.pumpAndSettle();
    await tester.tap(_action('Review'));
    await tester.pumpAndSettle();

    final Text action = tester.widget<Text>(find.text('New'));
    expect(action.style?.color, BrandColor.linkOnDark);
  });
}
