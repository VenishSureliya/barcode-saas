import 'dart:async';

import 'package:app_core/app_core.dart';
import 'package:app_shared/app_shared.dart';
import 'package:app_shared/src/screens/manage_screen.dart';
import 'package:app_shared/testing.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _GatedTenancyRepository extends TenancyRepository {
  _GatedTenancyRepository()
    : super(
        SupabaseClient(
          'https://example.supabase.co',
          'test-key',
          authOptions: const AuthClientOptions(autoRefreshToken: false),
        ),
      );

  Completer<void>? addGate;
  Completer<void>? updateGate;
  Completer<void>? transferGate;
  final List<String> added = <String>[];
  final List<String> updated = <String>[];
  final List<({String from, String to, double qty, String? note})> transfers =
      <({String from, String to, double qty, String? note})>[];

  @override
  Future<void> addOutlet({
    required String businessId,
    required String name,
    String? address,
  }) async {
    final Completer<void>? gate = addGate;
    if (gate != null) await gate.future;
    added.add(name);
  }

  @override
  Future<void> updateOutlet(
    String outletId, {
    required String name,
    String? address,
    required bool active,
  }) async {
    final Completer<void>? gate = updateGate;
    if (gate != null) await gate.future;
    updated.add(name);
  }

  @override
  Future<void> transferStock({
    required String productId,
    required String fromOutlet,
    required String toOutlet,
    required double qty,
    String? note,
  }) async {
    final Completer<void>? gate = transferGate;
    if (gate != null) await gate.future;
    transfers.add((from: fromOutlet, to: toOutlet, qty: qty, note: note));
  }
}

Widget _app(_GatedTenancyRepository repo) => ProviderScope(
  overrides: [businessIdProvider.overrideWithValue(demoBusinessId)],
  child: signedInApp(
    ShadApp(
      theme: AppTheme.light(),
      home: const ManageScreen(role: BusinessRole.owner),
    ),
    repository: repo,
  ),
);

void _size(WidgetTester tester, [Size size = const Size(1100, 1800)]) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _openAddOutlet(WidgetTester tester) async {
  await tester.tap(find.text('Add outlet'));
  await tester.pumpAndSettle();
  expect(find.byType(AppDialog), findsOneWidget);
  expect(find.text('Add an outlet'), findsOneWidget);
}

Future<void> _openTransfer(WidgetTester tester) async {
  final Finder transfer = find.text('Transfer').first;
  await tester.ensureVisible(transfer);
  await tester.pumpAndSettle();
  await tester.tap(transfer);
  await tester.pumpAndSettle();
  expect(find.byType(AppDialog), findsOneWidget);
  expect(
    find.descendant(
      of: find.byType(AppDialog),
      matching: find.text('Move stock'),
    ),
    findsNWidgets(2),
  );
}

void main() {
  testWidgets(
    'outlet dialog labels stay visible and implicit dismissal waits',
    (WidgetTester tester) async {
      _size(tester);
      final SemanticsHandle handle = tester.ensureSemantics();
      final _GatedTenancyRepository repo = _GatedTenancyRepository();
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      await _openAddOutlet(tester);

      expect(find.text('Outlet name'), findsOneWidget);
      expect(find.text('Address (optional)'), findsOneWidget);
      expect(find.text('e.g. Main Road'), findsOneWidget);
      expect(find.text('e.g. 12 Main Road'), findsOneWidget);
      expect(find.bySemanticsLabel('Outlet name'), findsOneWidget);
      expect(find.bySemanticsLabel('Address (optional)'), findsOneWidget);

      await tester.enterText(
        find
            .descendant(
              of: find.byType(AppDialog),
              matching: find.byType(ShadInput),
            )
            .first,
        'Station Road',
      );
      await tester.pump();
      expect(find.text('Outlet name'), findsOneWidget);
      expect(find.text('e.g. Main Road'), findsNothing);
      final Finder typedName = find.descendant(
        of: find.byType(AppDialog),
        matching: find.text('Station Road'),
      );
      expect(typedName, findsOneWidget);

      // Scrim tap and system back leave the dialog and the typed word alone.
      await tester.tapAt(const Offset(4, 4));
      await tester.pump();
      expect(find.byType(AppDialog), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(AppDialog), findsOneWidget);
      expect(typedName, findsOneWidget);

      // Cancel is still an explicit way out.
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsNothing);
      expect(repo.added, isEmpty);

      // The X close control also closes the dialog.
      await _openAddOutlet(tester);
      await tester.tap(find.byIcon(LucideIcons.x));
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsNothing);
      handle.dispose();
    },
  );

  testWidgets('an empty outlet name is an inline error next to the field', (
    WidgetTester tester,
  ) async {
    _size(tester);
    final _GatedTenancyRepository repo = _GatedTenancyRepository();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await _openAddOutlet(tester);

    await tester.tap(find.text('Open outlet'));
    await tester.pump();

    expect(find.text('Give the outlet a name.'), findsOneWidget);
    expect(repo.added, isEmpty);
    expect(
      tester
          .widget<EditableText>(
            find
                .descendant(
                  of: find.byType(AppDialog),
                  matching: find.byType(EditableText),
                )
                .first,
          )
          .focusNode
          .hasFocus,
      isTrue,
    );
  });

  testWidgets('saving an outlet shows progress and disables its actions', (
    WidgetTester tester,
  ) async {
    _size(tester);
    final _GatedTenancyRepository repo = _GatedTenancyRepository();
    final Completer<void> gate = Completer<void>();
    repo.addGate = gate;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();
    await _openAddOutlet(tester);

    await tester.enterText(
      find
          .descendant(
            of: find.byType(AppDialog),
            matching: find.byType(ShadInput),
          )
          .first,
      'Station Road',
    );
    await tester.pump();
    await tester.tap(find.text('Open outlet'));
    await tester.pump();

    expect(find.text('Opening outlet…'), findsOneWidget);
    expect(
      tester
          .widget<ShadButton>(
            find.ancestor(
              of: find.text('Opening outlet…'),
              matching: find.byType(ShadButton),
            ),
          )
          .enabled,
      isFalse,
    );
    expect(
      tester
          .widget<ShadButton>(find.widgetWithText(ShadButton, 'Cancel'))
          .enabled,
      isFalse,
    );

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsNothing);
    expect(repo.added, <String>['Station Road']);
  });

  testWidgets('editing an outlet says Saving… while the update is in flight', (
    WidgetTester tester,
  ) async {
    _size(tester);
    final SemanticsHandle handle = tester.ensureSemantics();
    final _GatedTenancyRepository repo = _GatedTenancyRepository();
    final Completer<void> gate = Completer<void>();
    repo.updateGate = gate;
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    final Finder edit = find.bySemanticsLabel('Edit Main Road');
    await tester.ensureVisible(edit);
    await tester.pumpAndSettle();
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.text('Edit outlet'), findsOneWidget);

    await tester.enterText(
      find
          .descendant(
            of: find.byType(AppDialog),
            matching: find.byType(ShadInput),
          )
          .first,
      'Main Road Branch',
    );
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pump();

    expect(find.text('Saving…'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsNothing);
    expect(repo.updated, <String>['Main Road Branch']);
    handle.dispose();
  });

  testWidgets(
    'transfer dialog names its search, keeps labels and protects input',
    (WidgetTester tester) async {
      _size(tester);
      final SemanticsHandle handle = tester.ensureSemantics();
      final _GatedTenancyRepository repo = _GatedTenancyRepository();
      final Completer<void> gate = Completer<void>();
      repo.transferGate = gate;
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      await _openTransfer(tester);

      // Persistent labels above the search, destination, quantity and note.
      expect(find.text('Product search'), findsOneWidget);
      expect(find.text('Quantity'), findsOneWidget);
      expect(find.text('Note (optional)'), findsOneWidget);
      expect(find.bySemanticsLabel('Product search'), findsOneWidget);
      expect(find.bySemanticsLabel('To'), findsOneWidget);
      expect(find.bySemanticsLabel('Quantity'), findsOneWidget);
      expect(find.bySemanticsLabel('Note (optional)'), findsOneWidget);
      expect(find.bySemanticsLabel('Search name or barcode'), findsNothing);

      final Finder search = find
          .descendant(
            of: find.byType(AppDialog),
            matching: find.byType(ShadInput),
          )
          .first;
      await tester.enterText(search, 'basalt');
      await tester.pump();
      expect(find.text('Product search'), findsOneWidget);
      expect(find.text('Search name or barcode'), findsNothing);

      // Choosing a product, selecting a destination and typing a note all keep
      // their labels visible.
      await tester.tap(find.text('Basalt 65% Keyboard'));
      await tester.pump();
      await tester.tap(
        find.descendant(
          of: find.byType(AppDialog),
          matching: find.text('Station Road'),
        ),
      );
      await tester.pump();
      final Finder note = find
          .descendant(
            of: find.byType(AppDialog),
            matching: find.byType(ShadInput),
          )
          .last;
      await tester.enterText(note, 'Morning transfer');
      await tester.pump();
      expect(find.text('Quantity'), findsOneWidget);
      expect(find.text('Note (optional)'), findsOneWidget);
      expect(find.text('Product search'), findsOneWidget);

      // Scrim and back do not quietly discard the transfer.
      await tester.tapAt(const Offset(4, 4));
      await tester.pump();
      expect(find.byType(AppDialog), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(find.byType(AppDialog), findsOneWidget);
      expect(find.text('Morning transfer'), findsOneWidget);

      await tester.tap(find.widgetWithText(ShadButton, 'Move stock'));
      await tester.pump();
      expect(find.text('Moving stock…'), findsOneWidget);
      expect(
        tester
            .widget<ShadButton>(
              find.ancestor(
                of: find.text('Moving stock…'),
                matching: find.byType(ShadButton),
              ),
            )
            .enabled,
        isFalse,
      );

      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byType(AppDialog), findsNothing);
      expect(repo.transfers.single.to, demoSecondOutletId);
      expect(repo.transfers.single.note, 'Morning transfer');
      handle.dispose();
    },
  );

  testWidgets(
    'transfer validation errors sit by their fields, not at the bottom',
    (WidgetTester tester) async {
      _size(tester);
      final _GatedTenancyRepository repo = _GatedTenancyRepository();
      await tester.pumpWidget(_app(repo));
      await tester.pumpAndSettle();
      await _openTransfer(tester);

      await tester.tap(find.widgetWithText(ShadButton, 'Move stock'));
      await tester.pump();
      expect(find.text('Pick the product to move.'), findsOneWidget);
      expect(repo.transfers, isEmpty);

      final Finder searchInput = find
          .descendant(
            of: find.byType(AppDialog),
            matching: find.byType(ShadInput),
          )
          .first;
      expect(
        tester.widget<ShadInput>(searchInput).decoration?.hasError,
        isTrue,
      );
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: searchInput,
                matching: find.byType(EditableText),
              ),
            )
            .focusNode
            .hasFocus,
        isTrue,
      );
    },
  );

  testWidgets('outlet and transfer dialogs survive 200 % text on a phone', (
    WidgetTester tester,
  ) async {
    _size(tester, const Size(320, 2400));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final SemanticsHandle handle = tester.ensureSemantics();
    final _GatedTenancyRepository repo = _GatedTenancyRepository();
    await tester.pumpWidget(_app(repo));
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsLabel('Add outlet'));
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('Outlet name'), findsOneWidget);
    expect(find.text('Address (optional)'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    final Finder transfer = find.bySemanticsLabel('Move stock from Main Road');
    await tester.ensureVisible(transfer);
    await tester.pumpAndSettle();
    await tester.tap(transfer);
    await tester.pumpAndSettle();
    expect(find.byType(AppDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(find.text('Product search'), findsOneWidget);
    expect(find.text('Quantity'), findsOneWidget);
    expect(find.text('Note (optional)'), findsOneWidget);
    handle.dispose();
  });
}
