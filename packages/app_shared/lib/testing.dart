/// Test doubles for the signed-in shell.
///
/// Not exported from `app_shared.dart`, so this never reaches a build; the apps
/// and widget tests import it as `package:app_shared/testing.dart`.
///
/// Every read the shell performs is overridden with a fixed answer, so a widget
/// test renders in one frame and never touches Supabase. The band of data is
/// deliberately tiny: two outlets, a handful of products and one activity feed,
/// enough to exercise the layout without inventing a business history.
library;

import 'dart:async';
import 'dart:convert';

import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthState;

import 'src/auth/auth_providers.dart';
import 'src/auth/linked_accounts.dart';
import 'src/auth/session.dart';
import 'src/auth/session_storage.dart';
import 'src/navigation/app_router.dart';
import 'src/permissions/permission_gateway.dart';
import 'src/providers/app_providers.dart';
import 'src/tenancy/tenancy_providers.dart';
import 'src/tenancy/tenancy_repository.dart';
import 'src/theme/app_theme.dart';

const String demoBusinessId = '00000000-0000-0000-0000-0000000000b1';
const String demoOtherBusinessId = '00000000-0000-0000-0000-0000000000b2';
const String demoOutletId = '00000000-0000-0000-0000-0000000000f1';
const String demoSecondOutletId = '00000000-0000-0000-0000-0000000000f2';

const Account demoAccount = Account(
  id: '00000000-0000-0000-0000-0000000000a1',
  email: 'venish@shop.test',
);

const Membership demoMember = Membership(
  businessId: demoBusinessId,
  businessName: 'Sureliya Traders',
  role: BusinessRole.owner,
);

const Session demoSession = Session(
  account: demoAccount,
  fullName: 'Venish Sureliya',
  memberships: <Membership>[demoMember],
);

/// A second identity already signed in on the same device, so a test can
/// switch between the owner and a developer.
LinkedAccount demoLinkedAccount(String userId, String email) => LinkedAccount(
  userId: userId,
  email: email,
  // The gotrue shape the fake parses: only the user id matters here.
  sessionJson: jsonEncode(<String, Object?>{
    'access_token': 'test',
    'refresh_token': 'test',
    'user': <String, Object?>{'id': userId},
  }),
);

/// The vault a fresh signed-in test starts with: the account it is signed into,
/// plus anything a test wants to switch to.
List<LinkedAccount> demoLinkedAccounts({
  Account account = demoAccount,
  List<LinkedAccount> also = const <LinkedAccount>[],
}) => <LinkedAccount>[
  demoLinkedAccount(account.id, account.email ?? 'you@shop.test'),
  ...also,
];

/// An in-memory keychain. Tests never touch the platform keystore.
class MemorySecrets implements SecretStore {
  MemorySecrets([Map<String, String>? initial])
    : values = <String, String>{...?initial};

  final Map<String, String> values;

  @override
  Future<bool> contains(String key) async => values.containsKey(key);

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// A keychain already holding [accounts], newest first.
MemorySecrets linkedAccountSecrets(List<LinkedAccount> accounts) =>
    MemorySecrets(<String, String>{
      LinkedAccountsStore.storageKey: jsonEncode(<Object?>[
        for (final LinkedAccount account in accounts) account.toJson(),
      ]),
    });

/// Auth without a network: it tracks which account is live and records the
/// sessions handed to it, so a test can assert a switch happened.
class FakeAccountSessions implements AccountSessions {
  FakeAccountSessions({this.currentUserId});

  @override
  String? currentUserId;

  /// Every session passed to [recover], in order.
  final List<String> recovered = <String>[];

  /// Set when the person signed out of the live account.
  bool signedOut = false;

  @override
  Stream<AuthState> get changes => const Stream<AuthState>.empty();

  @override
  Future<void> signOut() async {
    signedOut = true;
    currentUserId = null;
  }

  @override
  Future<void> recover(String sessionJson) async {
    recovered.add(sessionJson);
    final Object? decoded = jsonDecode(sessionJson);
    final Object? user = decoded is Map ? decoded['user'] : null;
    currentUserId = user is Map ? user['id'] as String? : null;
  }
}

/// The two auth seam overrides every widget test needs: a keychain in memory
/// and a fake that never opens a socket.
List<Override> fakeAccounts({
  required List<LinkedAccount> linked,
  String? currentUserId,
  AccountSessions? sessions,
}) => <Override>[
  accountSecretStoreProvider.overrideWithValue(linkedAccountSecrets(linked)),
  accountSessionsProvider.overrideWithValue(
    sessions ?? FakeAccountSessions(currentUserId: currentUserId),
  ),
];

final DateTime _now = DateTime(2026, 12, 1, 10);

final List<Product> demoProducts = <Product>[
  Product(
    id: 'p1',
    businessId: demoBusinessId,
    name: 'Basalt 65% Keyboard',
    unit: 'pc',
    barcode: '8901234567890',
    category: 'Desk',
    costPaise: 420000,
    pricePaise: 650000,
    reorderPoint: 12,
    active: true,
    createdAt: _now,
  ),
  Product(
    id: 'p2',
    businessId: demoBusinessId,
    name: 'Solstice Desk Lamp',
    unit: 'pc',
    barcode: '8901234567891',
    category: 'Lighting',
    costPaise: 90000,
    pricePaise: 150000,
    reorderPoint: 20,
    active: true,
    createdAt: _now,
  ),
];

final List<Outlet> demoOutlets = <Outlet>[
  const Outlet(
    id: demoOutletId,
    businessId: demoBusinessId,
    name: 'Main Road',
    active: true,
    address: '12 Main Road',
  ),
  const Outlet(
    id: demoSecondOutletId,
    businessId: demoBusinessId,
    name: 'Station Road',
    active: true,
  ),
];

final List<StockLevel> demoStock = <StockLevel>[
  const StockLevel(productId: 'p1', outletId: demoOutletId, qty: 0),
  const StockLevel(productId: 'p2', outletId: demoOutletId, qty: 3),
  const StockLevel(productId: 'p2', outletId: demoSecondOutletId, qty: 9),
];

/// The products that have moved at least once, which is what a label sheet
/// checks. A catalogue entry with no movement is not a shelf label.
final Set<String> demoStockedProductIds = <String>{'p1', 'p2'};

/// The last time each demo product sold. The lamp's date is months old, so the
/// dead-stock panel has something honest to point at.
final Map<String, DateTime> demoLastSold = <String, DateTime>{
  'p2': DateTime(2026, 9, 1),
};

/// The lamp is the demo's dead stock: twelve units at cost, last sold in
/// September. It matches [demoStock] rather than inventing a second shelf.
final List<DeadStockItem> demoDeadStock = <DeadStockItem>[
  DeadStockItem(
    product: demoProducts[1],
    qty: 12,
    costPaise: 1080000,
    lastSoldAt: demoLastSold['p2'],
  ),
];

/// What moved in the demo period. Main Road took a delivery and sold two
/// keyboards; Station Road sold three lamps and wrote one off.
final List<OutletMovement> demoMovements = <OutletMovement>[
  const OutletMovement(
    outletId: demoOutletId,
    outletName: 'Main Road',
    inQty: 12,
    outQty: 0,
    soldQty: 2,
    damagedQty: 0,
  ),
  const OutletMovement(
    outletId: demoSecondOutletId,
    outletName: 'Station Road',
    inQty: 0,
    outQty: 1,
    soldQty: 3,
    damagedQty: 1,
  ),
];

/// Two recorded price moves: a keyboard went up, and the lamp's cost went up
/// without moving the shelf price. The second row has no actor, which is what
/// an employee sees for a colleague's change.
final List<PriceChange> demoPriceChanges = <PriceChange>[
  PriceChange(
    id: 'pc1',
    productName: 'Basalt 65% Keyboard',
    oldPricePaise: 780000,
    newPricePaise: 820000,
    oldCostPaise: 420000,
    newCostPaise: 420000,
    changedAt: DateTime(2026, 12, 7, 16, 20),
    actorName: 'Venish Sureliya',
  ),
  PriceChange(
    id: 'pc2',
    productName: 'Solstice Desk Lamp',
    oldPricePaise: 150000,
    newPricePaise: 150000,
    oldCostPaise: 85000,
    newCostPaise: 90000,
    changedAt: DateTime(2026, 12, 4, 11, 5),
  ),
];

/// A two-day ledger: a delivery, a sale, and a transfer between outlets.
///
/// One row has no actor, which is what an employee sees for a colleague's
/// movement; the screen must print a dash rather than a blank or a guess.
final List<StockLedgerEntry> demoLedger = <StockLedgerEntry>[
  StockLedgerEntry(
    id: 'l1',
    productName: 'Solstice Desk Lamp',
    unit: 'pc',
    outletId: demoOutletId,
    outletName: 'Main Road',
    kind: 'purchase',
    qty: 12,
    createdAt: _now,
    actorName: 'Venish Sureliya',
    note: 'Opening delivery',
  ),
  StockLedgerEntry(
    id: 'l2',
    productName: 'Basalt 65% Keyboard',
    unit: 'pc',
    outletId: demoOutletId,
    outletName: 'Main Road',
    kind: 'sale',
    qty: -2,
    createdAt: _now.subtract(const Duration(hours: 2)),
    actorName: 'Venish Sureliya',
  ),
  StockLedgerEntry(
    id: 'l3',
    productName: 'Solstice Desk Lamp',
    unit: 'pc',
    outletId: demoSecondOutletId,
    outletName: 'Station Road',
    kind: 'transfer_out',
    qty: -4,
    createdAt: _now.subtract(const Duration(days: 1)),
  ),
];

/// Two recorded sales, with the prices and costs that applied that day.
///
/// The second one totals less than its line prices on purpose: a discount was
/// given at the till, and the stored total is what the customer paid.
final Map<String, Bill> demoBills = <String, Bill>{
  'sale-0001': Bill(
    id: 'sale-0001',
    outletId: demoOutletId,
    outletName: 'Main Road',
    soldAt: _now.subtract(const Duration(hours: 2)),
    totalPaise: 1300000,
    paymentMethod: 'Cash',
    lines: const <BillLine>[
      BillLine(
        productName: 'Basalt 65% Keyboard',
        unit: 'pc',
        qty: 2,
        unitPricePaise: 650000,
        unitCostPaise: 420000,
      ),
    ],
  ),
  'sale-0002': Bill(
    id: 'sale-0002',
    outletId: demoSecondOutletId,
    outletName: 'Station Road',
    soldAt: _now.subtract(const Duration(days: 1)),
    totalPaise: 275000,
    paymentMethod: 'UPI',
    lines: const <BillLine>[
      BillLine(
        productName: 'Solstice Desk Lamp',
        unit: 'pc',
        qty: 2,
        unitPricePaise: 150000,
        unitCostPaise: 90000,
      ),
    ],
  ),
};

final List<BillSummary> demoBillHistory = <BillSummary>[
  BillSummary(
    id: 'sale-0001',
    outletName: 'Main Road',
    soldAt: demoBills['sale-0001']!.soldAt,
    totalPaise: 1300000,
    items: 2,
    paymentMethod: 'Cash',
  ),
  BillSummary(
    id: 'sale-0002',
    outletName: 'Station Road',
    soldAt: demoBills['sale-0002']!.soldAt,
    totalPaise: 275000,
    items: 2,
    paymentMethod: 'UPI',
  ),
];

final List<OutletSnapshot> demoOutletSnapshots = <OutletSnapshot>[
  OutletSnapshot(
    outletId: demoOutletId,
    name: 'Main Road',
    revenuePaise: 1250000,
    saleCount: 8,
    itemsSold: 14,
    cogsPaise: 750000,
    stockValuePaise: 270000,
    lowStockCount: 2,
    topItems: const <SoldItem>[
      SoldItem(
        productId: 'p2',
        name: 'Solstice Desk Lamp',
        qty: 4,
        revenuePaise: 600000,
      ),
    ],
  ),
  OutletSnapshot(
    outletId: demoSecondOutletId,
    name: 'Station Road',
    revenuePaise: 900000,
    saleCount: 5,
    itemsSold: 7,
    cogsPaise: 500000,
    stockValuePaise: 810000,
    lowStockCount: 1,
    topItems: const <SoldItem>[
      SoldItem(
        productId: 'p1',
        name: 'Basalt 65% Keyboard',
        qty: 2,
        revenuePaise: 1300000,
      ),
    ],
  ),
];

final DashboardData demoDashboard = DashboardData(
  today: const BusinessSummary(
    revenuePaise: 1250000,
    cogsPaise: 750000,
    saleCount: 8,
    itemsSold: 14,
    stockValuePaise: 1080000,
    lowStockCount: 2,
    outletCount: 2,
    productCount: 2,
  ),
  month: const BusinessSummary(
    revenuePaise: 15000000,
    cogsPaise: 9000000,
    saleCount: 96,
    itemsSold: 184,
    stockValuePaise: 1080000,
    lowStockCount: 2,
    outletCount: 2,
    productCount: 2,
  ),
  trend: <TrendPoint>[
    for (int week = 11; week >= 0; week--)
      TrendPoint(
        weekStart: _now.subtract(Duration(days: week * 7)),
        revenuePaise: 900000 + week * 60000,
      ),
  ],
  outlets: demoOutletSnapshots,
  lowStock: <StockOnHand>[
    StockOnHand(product: demoProducts[0], qty: 0),
    StockOnHand(product: demoProducts[1], qty: 12),
  ],
  activity: <ActivityEvent>[
    ActivityEvent(
      occurredAt: _now,
      actorName: 'Asha Patel',
      action: 'sale.recorded',
      detail: const <String, Object?>{'total_paise': 650000},
    ),
    ActivityEvent(
      occurredAt: _now.subtract(const Duration(hours: 2)),
      actorName: 'Venish Sureliya',
      action: 'product.created',
      detail: const <String, Object?>{'name': 'Basalt 65% Keyboard'},
    ),
  ],
  pendingApprovals: 1,
);

/// The same business as an employee sees it: no activity feed, their own totals.
final DashboardData demoEmployeeDashboard = DashboardData(
  today: demoDashboard.today,
  month: demoDashboard.month,
  mineToday: const PersonSummary(
    revenuePaise: 200000,
    cogsPaise: 120000,
    saleCount: 2,
    itemsSold: 3,
  ),
  mineMonth: const PersonSummary(
    revenuePaise: 2400000,
    cogsPaise: 1400000,
    saleCount: 18,
    itemsSold: 31,
  ),
  trend: demoDashboard.trend,
  outlets: demoOutletSnapshots,
  lowStock: demoDashboard.lowStock,
  activity: const <ActivityEvent>[],
  pendingApprovals: 0,
);

final List<Member> demoTeam = <Member>[
  Member(
    membershipId: 'm1',
    userId: '00000000-0000-0000-0000-0000000000a1',
    fullName: 'Venish Sureliya',
    role: BusinessRole.owner,
    active: true,
    joinedAt: _now,
  ),
];

/// A signed-in owner with one business, so a widget test lands on the
/// dashboard instead of the sign-in screen. No override touches Supabase.
Widget signedInApp(
  Widget home, {
  Session session = demoSession,
  DashboardData? dashboard,
  String email = 'venish@shop.test',
  VoidCallback? onDashboardRead,
  List<LinkedAccount>? linked,
  AccountSessions? sessions,
  bool developer = false,
  bool consoleRequested = false,
  List<JoinRequest> joins = const <JoinRequest>[],
  List<ChangeRequest> changes = const <ChangeRequest>[],
  TenancyRepository? repository,
  List<BillSummary>? bills,
  List<Product>? products,
  Set<String>? stockedIds,
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
  List<PriceChange>? priceChanges,
}) => _signedInScope(
  home,
  session: session,
  dashboard: dashboard,
  email: email,
  onDashboardRead: onDashboardRead,
  linked: linked,
  sessions: sessions,
  developer: developer,
  consoleRequested: consoleRequested,
  joins: joins,
  changes: changes,
  repository: repository,
  bills: bills,
  products: products,
  stockedIds: stockedIds,
  deadStock: deadStock,
  movements: movements,
  priceChanges: priceChanges,
);

/// A page mounted at its real address inside the app's real router.
///
/// A test that taps something which navigates needs a router in the tree and a
/// destination that exists. This helper supplies both: the page is the route at
/// [at], and every link in it opens the page the browser would show. The frame
/// is left out, so the page gets the whole width the assertion expects.
///
///     await tester.pumpWidget(routedApp(AppPath.salesHistory));
Widget routedApp(
  String at, {
  Session session = demoSession,
  DashboardData? dashboard,
  String email = 'venish@shop.test',
  List<LinkedAccount>? linked,
  AccountSessions? sessions,
  bool developer = false,
  List<JoinRequest> joins = const <JoinRequest>[],
  List<ChangeRequest> changes = const <ChangeRequest>[],
  TenancyRepository? repository,
  List<BillSummary>? bills,
  List<Product>? products,
  Set<String>? stockedIds,
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
  List<PriceChange>? priceChanges,
}) => _signedInScope(
  ShadApp.router(
    theme: AppTheme.light(),
    routerConfig: buildAppRouter(
      session: session,
      member: session.memberships.first,
      initialLocation: at,
      chrome: (BuildContext context, Widget child) => child,
    ),
  ),
  session: session,
  dashboard: dashboard,
  email: email,
  linked: linked,
  sessions: sessions,
  developer: developer,
  joins: joins,
  changes: changes,
  repository: repository,
  bills: bills,
  products: products,
  stockedIds: stockedIds,
  deadStock: deadStock,
  movements: movements,
  priceChanges: priceChanges,
);

Widget _signedInScope(
  Widget body, {
  required Session session,
  DashboardData? dashboard,
  String email = 'venish@shop.test',
  VoidCallback? onDashboardRead,
  List<LinkedAccount>? linked,
  AccountSessions? sessions,
  bool developer = false,
  bool consoleRequested = false,
  List<JoinRequest> joins = const <JoinRequest>[],
  List<ChangeRequest> changes = const <ChangeRequest>[],
  TenancyRepository? repository,
  List<BillSummary>? bills,
  List<Product>? products,
  Set<String>? stockedIds,
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
  List<PriceChange>? priceChanges,
}) => ProviderScope(
  overrides: [
    accountProvider.overrideWith(
      (Ref ref) =>
          Stream<Account?>.value(Account(id: session.account.id, email: email)),
    ),
    sessionProvider.overrideWith((Ref ref) async => session),
    dashboardProvider.overrideWith((Ref ref) async {
      onDashboardRead?.call();
      return dashboard ?? demoDashboard;
    }),
    if (repository != null)
      tenancyRepositoryProvider.overrideWithValue(repository),
    ...fakeAccounts(
      linked: linked ?? demoLinkedAccounts(account: session.account),
      currentUserId: session.account.id,
      sessions: sessions,
    ),
    amIPlatformAdminProvider.overrideWith((Ref ref) async => developer),
    if (consoleRequested)
      developerConsoleProvider.overrideWith(_RequestedConsole.new),
    ..._noPermissionAsk,
    ..._emptyReads(
      joins: joins,
      changes: changes,
      products: products,
      stockedIds: stockedIds,
      deadStock: deadStock,
      movements: movements,
      priceChanges: priceChanges,
    ),
    billHistoryProvider.overrideWith(
      (Ref ref) async => bills ?? demoBillHistory,
    ),
    billProvider.overrideWith(
      (Ref ref, String saleId) async => demoBills[saleId]!,
    ),
  ],
  child: body,
);

/// A console address that was opened before the app started, the way the web
/// entry point seeds `#console` from the URL.
class _RequestedConsole extends DeveloperConsole {
  @override
  bool build() => true;
}

/// A signed-in account that has not joined a business yet.
Widget onboardingApp(Widget home, {String email = 'new@shop.test'}) =>
    ProviderScope(
      overrides: [
        accountProvider.overrideWith(
          (Ref ref) => Stream<Account?>.value(
            Account(id: '00000000-0000-0000-0000-0000000000a2', email: email),
          ),
        ),
        sessionProvider.overrideWith(
          (Ref ref) async => Session(
            account: Account(
              id: '00000000-0000-0000-0000-0000000000a2',
              email: email,
            ),
            fullName: 'New Person',
            memberships: const <Membership>[],
          ),
        ),
        ...fakeAccounts(
          linked: demoLinkedAccounts(
            account: const Account(
              id: '00000000-0000-0000-0000-0000000000a2',
              email: 'new@shop.test',
            ),
          ),
          currentUserId: '00000000-0000-0000-0000-0000000000a2',
        ),
        amIPlatformAdminProvider.overrideWith((Ref ref) async => false),
        ..._noPermissionAsk,
        ..._emptyReads(),
      ],
      child: home,
    );

/// Nobody signed in.
Widget signedOutApp(Widget home) => ProviderScope(
  overrides: [
    accountProvider.overrideWith((Ref ref) => Stream<Account?>.value(null)),
    sessionProvider.overrideWith((Ref ref) async => null),
    ...fakeAccounts(linked: const <LinkedAccount>[]),
    amIPlatformAdminProvider.overrideWith((Ref ref) async => false),
    ..._noPermissionAsk,
    ..._emptyReads(),
  ],
  child: home,
);

/// Widget tests run without an Android manifest behind them: the permission
/// gate has nothing to ask, so it must not try.
final List<Override> _noPermissionAsk = <Override>[
  permissionGatewayProvider.overrideWithValue(null),
];

/// Reads that screens may perform before anyone has decided to look at them.
///
/// They answer immediately with the smallest honest value, so a test never
/// waits on a network call that will not happen. A test that needs an approval
/// queue passes the same shape the providers return.
List<Override> _emptyReads({
  List<JoinRequest> joins = const <JoinRequest>[],
  List<ChangeRequest> changes = const <ChangeRequest>[],
  List<Product>? products,
  Set<String>? stockedIds,
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
  List<PriceChange>? priceChanges,
}) => [
  myJoinRequestsProvider.overrideWith((Ref ref) async => const <JoinRequest>[]),
  outletsProvider.overrideWith((Ref ref) async => demoOutlets),
  teamProvider.overrideWith((Ref ref) async => demoTeam),
  productsProvider.overrideWith((Ref ref) async => products ?? demoProducts),
  stockedProductIdsProvider.overrideWith(
    (Ref ref, String? outletId) async => stockedIds ?? demoStockedProductIds,
  ),
  stockLevelsProvider.overrideWith((Ref ref) async => demoStock),
  stockMovementsProvider.overrideWith(
    (Ref ref, String productId) async => const <StockMovement>[],
  ),
  stockLedgerProvider.overrideWith((Ref ref) async => demoLedger),
  joinRequestsProvider.overrideWith((Ref ref) async => joins),
  changeRequestsProvider.overrideWith((Ref ref) async => changes),
  myChangeRequestsProvider.overrideWith(
    (Ref ref) async => const <ChangeRequest>[],
  ),
  businessKeysProvider.overrideWith((Ref ref) async => const <BusinessKey>[]),
  outletComparisonProvider.overrideWith((Ref ref) async => demoOutletSnapshots),
  lastSoldProvider.overrideWith((Ref ref) async => demoLastSold),
  movementSummaryProvider.overrideWith(
    (Ref ref) async => movements ?? demoMovements,
  ),
  deadStockProvider.overrideWith((Ref ref) async => deadStock ?? demoDeadStock),
  priceChangesProvider.overrideWith(
    (Ref ref) async => priceChanges ?? demoPriceChanges,
  ),
  mySalesProvider.overrideWith(
    (Ref ref) async => const <Map<String, dynamic>>[],
  ),
  developerDirectoryProvider.overrideWith(
    (Ref ref) async => const <BusinessDirectoryEntry>[],
  ),
  developerLeaveQueueProvider.overrideWith(
    (Ref ref) async => const <LeaveRequest>[],
  ),
];
