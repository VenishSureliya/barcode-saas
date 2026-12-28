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
import 'src/update/update_service.dart';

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
    billNo: '011226001',
    outletId: demoOutletId,
    outletName: 'Main Road',
    soldAt: _now.subtract(const Duration(hours: 2)),
    totalPaise: 1300000,
    paymentMethod: 'Cash',
    paymentStatus: BillPaymentStatus.paid,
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
    billNo: '301126001',
    outletId: demoSecondOutletId,
    outletName: 'Station Road',
    soldAt: _now.subtract(const Duration(days: 1)),
    totalPaise: 275000,
    paymentMethod: 'UPI',
    customerName: 'Rohan Mehta',
    paymentStatus: BillPaymentStatus.partiallyPaid,
    outstandingPaise: 75000,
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
    billNo: '011226001',
    outletName: 'Main Road',
    soldAt: demoBills['sale-0001']!.soldAt,
    totalPaise: 1300000,
    items: 2,
    paymentMethod: 'Cash',
    paymentStatus: BillPaymentStatus.paid,
  ),
  BillSummary(
    id: 'sale-0002',
    billNo: '301126001',
    outletName: 'Station Road',
    soldAt: demoBills['sale-0002']!.soldAt,
    totalPaise: 275000,
    items: 2,
    paymentMethod: 'UPI',
    customerName: 'Rohan Mehta',
    paymentStatus: BillPaymentStatus.partiallyPaid,
    outstandingPaise: 75000,
  ),
];

/// Customers for the preview: one carrying a part-paid bill, one settled.
final List<Customer> demoCustomers = <Customer>[
  Customer(
    id: 'c-0001',
    businessId: demoBusinessId,
    name: 'Rohan Mehta',
    phone: '9876543210',
    active: true,
    outstandingPaise: 75000,
    openBillCount: 1,
    oldestDueAt: demoBills['sale-0002']!.soldAt,
  ),
  const Customer(
    id: 'c-0002',
    businessId: demoBusinessId,
    name: 'Priya Shah',
    phone: '9822011223',
    active: true,
  ),
];

/// Suppliers for the preview, matching [demoPurchaseBalances].
final List<SupplierBalance> demoSuppliers = <SupplierBalance>[
  SupplierBalance(
    id: 'sup-0001',
    businessId: demoBusinessId,
    name: 'Meridian Wholesale',
    phone: '9820011223',
    active: true,
    billedPaise: 400000,
    paidPaise: 150000,
    outstandingPaise: 250000,
    billCount: 1,
    oldestOpenAt: DateTime(2026, 11, 25, 11),
    lastBillAt: DateTime(2026, 11, 25, 11),
  ),
  SupplierBalance(
    id: 'sup-0002',
    businessId: demoBusinessId,
    name: 'Kesar Distributors',
    phone: '9833044556',
    active: true,
    billedPaise: 120000,
    paidPaise: 120000,
    outstandingPaise: 0,
    billCount: 0,
    lastBillAt: DateTime(2026, 11, 18, 15),
  ),
];

/// Two purchases: one part-paid with a balance, one settled.
final List<PurchaseBalance> demoPurchaseBalances = <PurchaseBalance>[
  PurchaseBalance(
    id: 'pur-0001',
    businessId: demoBusinessId,
    supplierId: 'sup-0001',
    supplierName: 'Meridian Wholesale',
    invoiceNo: 'MW-2041',
    purchasedAt: DateTime(2026, 11, 25, 11),
    dueDate: DateTime(2026, 12, 10),
    totalPaise: 400000,
    paidPaise: 150000,
    balancePaise: 250000,
    status: 'partially_paid',
  ),
  PurchaseBalance(
    id: 'pur-0002',
    businessId: demoBusinessId,
    supplierId: 'sup-0002',
    supplierName: 'Kesar Distributors',
    invoiceNo: 'KD-1180',
    purchasedAt: DateTime(2026, 11, 18, 15),
    totalPaise: 120000,
    paidPaise: 120000,
    balancePaise: 0,
    status: 'paid',
  ),
];

/// Expenses for the preview: one waiting for an owner, one approved, one
/// rejected so every decision state can be laid out.
final List<Expense> demoExpenses = <Expense>[
  Expense(
    id: 'exp-0001',
    businessId: demoBusinessId,
    outletId: demoOutletId,
    outletName: 'Main Road',
    category: 'Utilities',
    payee: 'City Power',
    note: 'December shop electricity',
    amountPaise: 185000,
    paidFrom: 'cash',
    status: ExpenseStatus.pending,
    incurredOn: DateTime(2026, 11, 29),
    createdAt: DateTime(2026, 11, 29, 18, 30),
    createdByName: 'Asha Patel',
  ),
  Expense(
    id: 'exp-0002',
    businessId: demoBusinessId,
    outletId: demoSecondOutletId,
    outletName: 'Station Road',
    category: 'Repairs',
    payee: 'QuickFix',
    note: 'Counter shutter repair',
    amountPaise: 65000,
    paidFrom: 'cash',
    status: ExpenseStatus.approved,
    incurredOn: DateTime(2026, 11, 27),
    createdAt: DateTime(2026, 11, 27, 12, 10),
    createdByName: 'Venish Sureliya',
    decisionNote: 'Approved for reimbursement',
    decidedAt: DateTime(2026, 11, 27, 17),
  ),
  Expense(
    id: 'exp-0003',
    businessId: demoBusinessId,
    category: 'Transport',
    payee: 'Local tempo',
    note: 'Late delivery run',
    amountPaise: 32000,
    paidFrom: 'cash',
    status: ExpenseStatus.rejected,
    incurredOn: DateTime(2026, 11, 26),
    createdAt: DateTime(2026, 11, 26, 9, 5),
    createdByName: 'Asha Patel',
    decisionNote: 'Not a business expense',
    decidedAt: DateTime(2026, 11, 26, 10),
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
  week: const BusinessSummary(
    revenuePaise: 4850000,
    cogsPaise: 2900000,
    saleCount: 38,
    itemsSold: 74,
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
  todaySeries: <SalesPoint>[
    for (int i = 0; i < 7; i++)
      SalesPoint(
        at: _now.subtract(Duration(hours: 6 - i)),
        revenuePaise: const <int>[
          80000,
          140000,
          210000,
          120000,
          260000,
          190000,
          250000,
        ][i],
        saleCount: i == 4 ? 2 : 1,
      ),
  ],
  weekSeries: <SalesPoint>[
    for (int i = 0; i < 7; i++)
      SalesPoint(
        at: _now.subtract(Duration(days: 6 - i)),
        revenuePaise: const <int>[
          620000,
          480000,
          710000,
          590000,
          840000,
          360000,
          1250000,
        ][i],
        saleCount: const <int>[5, 4, 6, 5, 7, 3, 8][i],
      ),
  ],
  monthSeries: <SalesPoint>[
    for (int i = 0; i < 30; i++)
      SalesPoint(
        at: _now.subtract(Duration(days: 29 - i)),
        revenuePaise:
            500000 + const <int>[0, 100000, -100000, 0, 200000, -200000][i % 6],
        saleCount: 3 + (i % 3),
      ),
  ],
  salesActivity: <SaleActivity>[
    SaleActivity(
      saleId: 'sale-0002',
      at: _now.subtract(const Duration(minutes: 30)),
      actorName: 'Venish Sureliya',
      sellerName: 'Venish Sureliya',
      outletName: 'Station Road',
      totalPaise: 275000,
      items: 2,
      productNames: const <String>['Solstice Desk Lamp'],
      kind: SaleActivityKind.cancellation,
      billNo: '301126001',
      customerName: 'Rohan Mehta',
      paymentStatus: BillPaymentStatus.cancelled,
    ),
    SaleActivity(
      saleId: 'sale-0001',
      at: _now.subtract(const Duration(hours: 2)),
      actorName: 'Asha Patel',
      outletName: 'Main Road',
      totalPaise: 1300000,
      items: 2,
      productNames: const <String>['Basalt 65% Keyboard'],
      billNo: '011226001',
      paymentStatus: BillPaymentStatus.paid,
    ),
    SaleActivity(
      saleId: 'sale-0002',
      at: _now.subtract(const Duration(days: 1)),
      actorName: 'Venish Sureliya',
      outletName: 'Station Road',
      totalPaise: 275000,
      items: 2,
      productNames: const <String>['Solstice Desk Lamp'],
      billNo: '301126001',
      customerName: 'Rohan Mehta',
      paymentStatus: BillPaymentStatus.partiallyPaid,
      outstandingPaise: 75000,
    ),
  ],
);

/// The same business as an employee sees it: business totals, but only the
/// sales they made themselves in the activity feed.
final DashboardData demoEmployeeDashboard = DashboardData(
  today: demoDashboard.today,
  week: demoDashboard.week,
  month: demoDashboard.month,
  todaySeries: demoDashboard.todaySeries,
  weekSeries: demoDashboard.weekSeries,
  monthSeries: demoDashboard.monthSeries,
  salesActivity: <SaleActivity>[
    for (final SaleActivity activity in demoDashboard.salesActivity)
      if (activity.actorName == 'Asha Patel' ||
          activity.sellerName == 'Asha Patel')
        activity,
  ],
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
  DemoStore? store,
  List<BillSummary>? bills,
  List<Product>? products,
  Set<String>? stockedIds,
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
  List<PriceChange>? priceChanges,
  List<OutletSnapshot>? outletSnapshots,
  List<Map<String, dynamic>>? mySales,
  List<Customer>? customers,
  List<SupplierBalance>? suppliers,
  List<PurchaseBalance>? purchases,
  List<Expense>? expenses,
  UpdateStatus? updateStatus,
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
  store: store,
  bills: bills,
  products: products,
  stockedIds: stockedIds,
  deadStock: deadStock,
  movements: movements,
  priceChanges: priceChanges,
  outletSnapshots: outletSnapshots,
  mySales: mySales,
  customers: customers,
  suppliers: suppliers,
  purchases: purchases,
  expenses: expenses,
  updateStatus: updateStatus,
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
  DemoStore? store,
  List<BillSummary>? bills,
  List<Product>? products,
  Set<String>? stockedIds,
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
  List<PriceChange>? priceChanges,
  List<Map<String, dynamic>>? mySales,
  List<Customer>? customers,
  List<SupplierBalance>? suppliers,
  List<PurchaseBalance>? purchases,
  List<Expense>? expenses,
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
  store: store,
  bills: bills,
  products: products,
  stockedIds: stockedIds,
  deadStock: deadStock,
  movements: movements,
  priceChanges: priceChanges,
  mySales: mySales,
  customers: customers,
  suppliers: suppliers,
  purchases: purchases,
  expenses: expenses,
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
  DemoStore? store,
  List<BillSummary>? bills,
  List<Product>? products,
  Set<String>? stockedIds,
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
  List<PriceChange>? priceChanges,
  List<OutletSnapshot>? outletSnapshots,
  List<Map<String, dynamic>>? mySales,
  List<Customer>? customers,
  List<SupplierBalance>? suppliers,
  List<PurchaseBalance>? purchases,
  List<Expense>? expenses,
  UpdateStatus? updateStatus,
}) {
  store?.role = session.memberships.isEmpty
      ? BusinessRole.employee
      : session.memberships.first.role;
  return ProviderScope(
    overrides: <Override>[
      if (updateStatus != null)
        updateStatusProvider.overrideWith(
          () => _FixedUpdateController(updateStatus),
        ),
      accountProvider.overrideWith(
        (Ref ref) => Stream<Account?>.value(
          Account(id: session.account.id, email: email),
        ),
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
        store: store,
        outletSnapshots: outletSnapshots,
        mySales: mySales,
        customers: customers,
        suppliers: suppliers,
        purchases: purchases,
        expenses: expenses,
      ),
      billHistoryProvider.overrideWith(
        (Ref ref) async => store?.billList ?? bills ?? demoBillHistory,
      ),
      billProvider.overrideWith((Ref ref, String saleId) async {
        if (store != null) return store.bill(saleId);
        return demoBills[saleId]!;
      }),
    ],
    child: body,
  );
}

/// A console address that was opened before the app started, the way the web
/// entry point seeds `#console` from the URL.
class _FixedUpdateController extends UpdateController {
  _FixedUpdateController(this.fixed);

  final UpdateStatus fixed;

  @override
  UpdateStatus build() => fixed;
}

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
/// [store] replaces the fixed catalogue with the rows a preview has actually
/// written. A widget test leaves it out and reads the constants above.
List<Override> _emptyReads({
  List<JoinRequest> joins = const <JoinRequest>[],
  List<ChangeRequest> changes = const <ChangeRequest>[],
  List<Product>? products,
  Set<String>? stockedIds,
  List<DeadStockItem>? deadStock,
  List<OutletMovement>? movements,
  List<PriceChange>? priceChanges,
  DemoStore? store,
  List<OutletSnapshot>? outletSnapshots,
  List<Map<String, dynamic>>? mySales,
  List<Customer>? customers,
  List<SupplierBalance>? suppliers,
  List<PurchaseBalance>? purchases,
  List<Expense>? expenses,
}) => [
  myJoinRequestsProvider.overrideWith((Ref ref) async => const <JoinRequest>[]),
  outletsProvider.overrideWith(
    (Ref ref) async => store?.outletList ?? demoOutlets,
  ),
  teamProvider.overrideWith((Ref ref) async => store?.teamList ?? demoTeam),
  productsProvider.overrideWith(
    (Ref ref) async => store?.catalogue ?? products ?? demoProducts,
  ),
  stockedProductIdsProvider.overrideWith(
    (Ref ref, String? outletId) async =>
        store?.stockedIdSet ?? stockedIds ?? demoStockedProductIds,
  ),
  stockLevelsProvider.overrideWith(
    (Ref ref) async => store?.stockList ?? demoStock,
  ),
  stockMovementsProvider.overrideWith(
    (Ref ref, String productId) async =>
        store?.movementsOf(productId) ?? const <StockMovement>[],
  ),
  stockLedgerProvider.overrideWith(
    (Ref ref) async => store?.ledgerList ?? demoLedger,
  ),
  joinRequestsProvider.overrideWith(
    (Ref ref) async => store?.pendingJoins ?? joins,
  ),
  changeRequestsProvider.overrideWith(
    (Ref ref) async => store?.pendingChanges ?? changes,
  ),
  myChangeRequestsProvider.overrideWith(
    (Ref ref) async => const <ChangeRequest>[],
  ),
  businessKeysProvider.overrideWith(
    (Ref ref) async => store?.keyList ?? const <BusinessKey>[],
  ),
  outletComparisonProvider.overrideWith(
    (Ref ref) async => outletSnapshots ?? demoOutletSnapshots,
  ),
  lastSoldProvider.overrideWith((Ref ref) async => demoLastSold),
  movementSummaryProvider.overrideWith(
    (Ref ref) async => movements ?? demoMovements,
  ),
  deadStockProvider.overrideWith((Ref ref) async => deadStock ?? demoDeadStock),
  priceChangesProvider.overrideWith(
    (Ref ref) async =>
        store?.priceChangeList ?? priceChanges ?? demoPriceChanges,
  ),
  mySalesProvider.overrideWith(
    (Ref ref) async => mySales ?? const <Map<String, dynamic>>[],
  ),
  customersProvider.overrideWith(
    (Ref ref) async => store?.customerList ?? customers ?? const <Customer>[],
  ),
  customerBillsProvider.overrideWith(
    (Ref ref, String customerId) async =>
        store?.customerBillList(customerId) ?? const <CustomerBill>[],
  ),
  supplierBalancesProvider.overrideWith(
    (Ref ref) async =>
        store?.supplierBalanceList ?? suppliers ?? const <SupplierBalance>[],
  ),
  purchaseBalancesProvider.overrideWith(
    (Ref ref) async =>
        store?.purchaseBalanceList ?? purchases ?? const <PurchaseBalance>[],
  ),
  expensesProvider.overrideWith(
    (Ref ref) async => store?.expenseList ?? expenses ?? const <Expense>[],
  ),
  developerDirectoryProvider.overrideWith(
    (Ref ref) async => const <BusinessDirectoryEntry>[],
  ),
  developerLeaveQueueProvider.overrideWith(
    (Ref ref) async => const <LeaveRequest>[],
  ),
];

/// A shop that lives in memory, for the local preview build.
///
/// The shipped app writes through Supabase. The preview has no backend at all,
/// so without a stand-in every save would end in the failure toast and the
/// reviewer would never see a confirmation. Here the writes land in lists: a
/// saved product appears, a recorded sale turns up in its history, and each
/// success toast is telling the truth about the row that was added.
///
/// The dashboard keeps the fixed [demoDashboard]: a summary snapshot is the one
/// thing that does not need recalculating after every tap.
class DemoStore extends TenancyRepository {
  DemoStore({
    List<JoinRequest> joins = const <JoinRequest>[],
    List<ChangeRequest> changes = const <ChangeRequest>[],
    DateTime Function()? clock,
    this.role = BusinessRole.owner,
  }) : _clock = clock ?? DateTime.now,
       super.memory() {
    _joins.addAll(joins);
    _changes.addAll(changes);
  }

  /// The signed-in person's role in the preview. Widget scopes set it from the
  /// session so owner and employee writes mirror the database rules.
  BusinessRole role;

  /// The preview's time source. Tests can move it to prove a new day resets
  /// the bill sequence.
  final DateTime Function() _clock;

  final List<Product> _catalogue = <Product>[...demoProducts];
  final List<Outlet> _outlets = <Outlet>[...demoOutlets];
  final List<StockLevel> _stock = <StockLevel>[...demoStock];
  final List<StockMovement> _movements = <StockMovement>[];
  final List<StockLedgerEntry> _ledger = <StockLedgerEntry>[...demoLedger];
  final Map<String, Bill> _bills = <String, Bill>{...demoBills};
  final List<Member> _team = <Member>[...demoTeam];
  final List<JoinRequest> _joins = <JoinRequest>[];
  final List<ChangeRequest> _changes = <ChangeRequest>[];
  final List<BusinessKey> _keys = <BusinessKey>[];
  final List<PriceChange> _priceChanges = <PriceChange>[...demoPriceChanges];
  final Map<String, DateTime> _lastSold = <String, DateTime>{...demoLastSold};
  final Set<String> _stocked = <String>{...demoStockedProductIds};
  final List<Customer> _customers = <Customer>[...demoCustomers];
  final Map<String, String?> _saleCustomerIds = <String, String?>{
    'sale-0002': 'c-0001',
  };
  final List<_SupplierInfo> _suppliers = <_SupplierInfo>[
    for (final SupplierBalance supplier in demoSuppliers)
      _SupplierInfo(
        id: supplier.id,
        businessId: supplier.businessId,
        name: supplier.name,
        phone: supplier.phone,
        active: supplier.active,
      ),
  ];
  final List<PurchaseBalance> _purchases = <PurchaseBalance>[
    ...demoPurchaseBalances,
  ];
  final Map<String, List<PurchaseLineDraft>> _purchaseLines =
      <String, List<PurchaseLineDraft>>{};
  final List<_SupplierPaymentRecord> _supplierPayments =
      <_SupplierPaymentRecord>[];
  final List<Expense> _expenses = <Expense>[...demoExpenses];
  final Map<String, String> _saleRequests = <String, String>{};
  final Map<String, String> _customerPaymentRequests = <String, String>{};
  final Map<String, String> _purchaseRequests = <String, String>{};
  final Map<String, String> _supplierPaymentRequests = <String, String>{};
  final Map<String, String> _expenseRequests = <String, String>{};
  int _next = 1;

  // --- what the preview's provider overrides read ---------------------------

  List<Product> get catalogue =>
      List<Product>.unmodifiable(_catalogue..sort(_byProductName));

  List<Outlet> get outletList =>
      List<Outlet>.unmodifiable(_outlets..sort(_byOutletName));

  List<StockLevel> get stockList => List<StockLevel>.unmodifiable(_stock);

  Set<String> get stockedIdSet => <String>{..._stocked};

  List<StockMovement> movementsOf(String productId) =>
      _movements
          .where((StockMovement movement) => movement.productId == productId)
          .toList()
        ..sort(
          (StockMovement a, StockMovement b) =>
              b.createdAt.compareTo(a.createdAt),
        );

  List<StockLedgerEntry> get ledgerList => List<StockLedgerEntry>.unmodifiable(
    _ledger..sort(
      (StockLedgerEntry a, StockLedgerEntry b) =>
          b.createdAt.compareTo(a.createdAt),
    ),
  );

  List<BillSummary> get billList => <BillSummary>[
    for (final Bill bill in _bills.values)
      BillSummary(
        id: bill.id,
        outletName: bill.outletName,
        soldAt: bill.soldAt,
        totalPaise: bill.totalPaise,
        items: bill.lines.fold<double>(
          0,
          (double sum, BillLine line) => sum + line.qty,
        ),
        paymentMethod: bill.paymentMethod,
        cancelledAt: bill.cancelledAt,
        billNo: bill.billNo,
        customerName: bill.customerName,
        paymentStatus: bill.cancelled
            ? BillPaymentStatus.cancelled
            : bill.paymentStatus,
        outstandingPaise: bill.cancelled ? 0 : bill.outstandingPaise,
      ),
  ]..sort((BillSummary a, BillSummary b) => b.soldAt.compareTo(a.soldAt));

  List<Customer> get customerList => _customersFor(demoBusinessId);

  List<Customer> _customersFor(String businessId) {
    final List<Customer> result = <Customer>[];
    for (final Customer customer in _customers) {
      if (customer.businessId != businessId) continue;
      final List<Bill> open =
          _bills.values
              .where(
                (Bill bill) =>
                    !bill.cancelled &&
                    _saleCustomerIds[bill.id] == customer.id &&
                    bill.outstandingPaise > 0,
              )
              .toList()
            ..sort(
              (Bill a, Bill b) => a.soldAt.compareTo(b.soldAt) != 0
                  ? a.soldAt.compareTo(b.soldAt)
                  : a.id.compareTo(b.id),
            );
      result.add(
        Customer(
          id: customer.id,
          businessId: customer.businessId,
          name: customer.name,
          phone: customer.phone,
          active: customer.active,
          outstandingPaise: open.fold<int>(
            0,
            (int sum, Bill bill) => sum + bill.outstandingPaise,
          ),
          openBillCount: open.length,
          oldestDueAt: open.isEmpty ? null : open.first.soldAt,
        ),
      );
    }
    result.sort((Customer a, Customer b) => a.name.compareTo(b.name));
    return result;
  }

  List<CustomerBill> customerBillList(String customerId) {
    return sortCustomerBillsNewestFirst(<CustomerBill>[
      for (final Bill bill in _bills.values)
        if (_saleCustomerIds[bill.id] == customerId)
          CustomerBill(
            saleId: bill.id,
            billNo: bill.billNo ?? '',
            soldAt: bill.soldAt,
            outletName: bill.outletName,
            totalPaise: bill.totalPaise,
            paidPaise: bill.cancelled ? 0 : bill.paidPaise,
            outstandingPaise: bill.cancelled ? 0 : bill.outstandingPaise,
            paymentStatus: bill.cancelled
                ? BillPaymentStatus.cancelled
                : bill.paymentStatus,
          ),
    ]);
  }

  List<SupplierBalance> get supplierBalanceList {
    final List<SupplierBalance> result = <SupplierBalance>[];
    for (final _SupplierInfo supplier in _suppliers) {
      int billed = 0;
      int paid = 0;
      final List<PurchaseBalance> active = _purchases
          .where(
            (PurchaseBalance purchase) =>
                purchase.supplierId == supplier.id &&
                purchase.businessId == supplier.businessId &&
                !purchase.isVoided,
          )
          .toList();
      DateTime? lastBill;
      DateTime? oldestOpen;
      int openBills = 0;
      for (final PurchaseBalance purchase in active) {
        billed += purchase.totalPaise;
        paid += purchase.paidPaise;
        if (lastBill == null || purchase.purchasedAt.isAfter(lastBill)) {
          lastBill = purchase.purchasedAt;
        }
        if (purchase.balancePaise > 0) {
          openBills++;
          if (oldestOpen == null || purchase.purchasedAt.isBefore(oldestOpen)) {
            oldestOpen = purchase.purchasedAt;
          }
        }
      }
      result.add(
        SupplierBalance(
          id: supplier.id,
          businessId: supplier.businessId,
          name: supplier.name,
          phone: supplier.phone,
          active: supplier.active,
          billedPaise: billed,
          paidPaise: paid,
          outstandingPaise: billed - paid,
          billCount: openBills,
          oldestOpenAt: oldestOpen,
          lastBillAt: lastBill,
        ),
      );
    }
    result.sort(
      (SupplierBalance a, SupplierBalance b) => a.name.compareTo(b.name),
    );
    return result;
  }

  List<PurchaseBalance> get purchaseBalanceList =>
      List<PurchaseBalance>.unmodifiable(
        <PurchaseBalance>[..._purchases]..sort(
          (PurchaseBalance a, PurchaseBalance b) =>
              b.purchasedAt.compareTo(a.purchasedAt),
        ),
      );

  List<Expense> get expenseList => List<Expense>.unmodifiable(
    <Expense>[..._expenses]..sort((Expense a, Expense b) {
      final int byDate = b.incurredOn.compareTo(a.incurredOn);
      return byDate != 0 ? byDate : b.createdAt.compareTo(a.createdAt);
    }),
  );

  List<Member> get teamList => List<Member>.unmodifiable(_team);

  List<JoinRequest> get pendingJoins => _joins
      .where((JoinRequest join) => join.status == RequestStatus.pending)
      .toList();

  List<ChangeRequest> get pendingChanges => _changes
      .where((ChangeRequest change) => change.status == RequestStatus.pending)
      .toList();

  List<BusinessKey> get keyList =>
      _keys.where((BusinessKey key) => !key.revoked).toList();

  List<PriceChange> get priceChangeList => List<PriceChange>.unmodifiable(
    _priceChanges..sort(
      (PriceChange a, PriceChange b) => b.changedAt.compareTo(a.changedAt),
    ),
  );

  // --- reads ----------------------------------------------------------------

  @override
  Future<List<Product>> products(String businessId) async => catalogue;

  @override
  Future<List<Outlet>> outlets(String businessId) async => outletList;

  @override
  Future<List<StockLevel>> stockLevels(String businessId) async => stockList;

  @override
  Future<List<StockMovement>> stockMovements(String productId) async =>
      movementsOf(productId);

  @override
  Future<Set<String>> stockedProductIds({
    required String businessId,
    String? outletId,
  }) async => stockedIdSet;

  @override
  Future<List<StockLedgerEntry>> stockLedger({
    required String businessId,
    required DateTime since,
    required DateTime until,
  }) async => ledgerList
      .where(
        (StockLedgerEntry entry) =>
            !entry.createdAt.isBefore(since) && entry.createdAt.isBefore(until),
      )
      .toList();

  @override
  Future<List<Member>> team(String businessId) async => teamList;

  @override
  Future<List<JoinRequest>> joinRequests(String businessId) async =>
      pendingJoins;

  @override
  Future<List<JoinRequest>> myJoinRequests() async => const <JoinRequest>[];

  @override
  Future<List<ChangeRequest>> changeRequests(
    String businessId, {
    String? requestedBy,
  }) async => requestedBy == null
      ? pendingChanges
      : _changes
            .where((ChangeRequest change) => change.requestedBy == requestedBy)
            .toList();

  @override
  Future<List<BusinessKey>> businessKeys(String businessId) async => keyList;

  @override
  Future<List<LeaveRequest>> leaveRequests(String businessId) async =>
      const <LeaveRequest>[];

  @override
  Future<List<BillSummary>> billHistory({
    required String businessId,
    required DateTime since,
    required DateTime until,
    int limit = 100,
  }) async => billList
      .where(
        (BillSummary bill) =>
            !bill.soldAt.isBefore(since) && bill.soldAt.isBefore(until),
      )
      .take(limit)
      .toList();

  @override
  Future<Bill> bill(String saleId) async =>
      _bills[saleId] ??
      (throw const TenancyFailure('That sale is not in this shop.'));

  @override
  Future<List<PriceChange>> priceChanges({
    required String businessId,
    required DateTime since,
    required DateTime until,
  }) async => priceChangeList
      .where(
        (PriceChange change) =>
            !change.changedAt.isBefore(since) &&
            change.changedAt.isBefore(until),
      )
      .toList();

  @override
  Future<Map<String, DateTime>> lastSold(String businessId) async =>
      <String, DateTime>{..._lastSold};

  @override
  Future<bool> amIPlatformAdmin() async => false;

  // --- catalogue ------------------------------------------------------------

  @override
  Future<String> createProduct({
    required String businessId,
    required ProductDraft draft,
  }) async {
    final Product product = Product(
      id: 'p-${_next++}',
      businessId: businessId,
      name: draft.name,
      barcode: draft.barcode,
      category: draft.category,
      unit: draft.unit,
      costPaise: draft.costPaise,
      pricePaise: draft.pricePaise,
      reorderPoint: draft.reorderPoint,
      active: true,
      createdAt: DateTime.now(),
      pricing: draft.pricing,
    );
    _catalogue.add(product);
    return product.id;
  }

  @override
  Future<void> updateProduct(String productId, ProductDraft draft) async {
    final int index = _indexOf(productId);
    _catalogue[index] = Product(
      id: productId,
      businessId: _catalogue[index].businessId,
      name: draft.name,
      barcode: draft.barcode,
      category: draft.category,
      unit: draft.unit,
      costPaise: draft.costPaise,
      pricePaise: draft.pricePaise,
      reorderPoint: draft.reorderPoint,
      active: _catalogue[index].active,
      createdAt: _catalogue[index].createdAt,
      pricing: draft.pricing,
    );
  }

  @override
  Future<void> deactivateProduct(String productId) async {
    final int index = _indexOf(productId);
    final Product old = _catalogue[index];
    _catalogue[index] = Product(
      id: old.id,
      businessId: old.businessId,
      name: old.name,
      barcode: old.barcode,
      category: old.category,
      unit: old.unit,
      costPaise: old.costPaise,
      pricePaise: old.pricePaise,
      reorderPoint: old.reorderPoint,
      active: false,
      createdAt: old.createdAt,
      pricing: old.pricing,
    );
  }

  @override
  Future<int> bulkUpdatePrices({
    required String businessId,
    required int percent,
    int roundToPaise = 100,
    String? category,
  }) async {
    int moved = 0;
    final DateTime now = DateTime.now();
    for (int index = 0; index < _catalogue.length; index++) {
      final Product product = _catalogue[index];
      if (!product.active) continue;
      if (category != null && product.category != category) continue;
      final PricingConfig oldConfig = product.pricingConfig;
      final int staged = (oldConfig.mrpPaise * (100 + percent) / 100).round();
      final int nextMrp = roundToStep(staged, roundToPaise);
      final PricingConfig nextConfig = oldConfig.method == PricingMethod.margin
          ? PricingConfig.margin(
              mrpPaise: nextMrp,
              gstPercentage: oldConfig.gstPercentage,
              marginPercentage: oldConfig.marginPercentage ?? 0,
            )
          : PricingConfig.discount(
              mrpPaise: nextMrp,
              gstPercentage: oldConfig.gstPercentage,
              sellingDiscountPercentage:
                  oldConfig.sellingDiscountPercentage ?? 0,
              purchasingDiscountPercentage:
                  oldConfig.purchasingDiscountPercentage ?? 0,
            );
      final ProductPrices prices = calculateProductPrices(
        pricing: nextConfig,
        manualPurchaseCostPaise: product.costPaise,
      );
      if (prices.sellingPricePaise == product.pricePaise &&
          prices.purchasingPricePaise == product.costPaise) {
        continue;
      }
      _catalogue[index] = Product(
        id: product.id,
        businessId: product.businessId,
        name: product.name,
        barcode: product.barcode,
        category: product.category,
        unit: product.unit,
        costPaise: prices.purchasingPricePaise,
        pricePaise: prices.sellingPricePaise,
        reorderPoint: product.reorderPoint,
        active: product.active,
        createdAt: product.createdAt,
        pricing: nextConfig,
      );
      _priceChanges.insert(
        0,
        PriceChange(
          id: 'pc-${_next++}',
          productName: product.name,
          oldPricePaise: product.pricePaise,
          newPricePaise: prices.sellingPricePaise,
          oldCostPaise: product.costPaise,
          newCostPaise: prices.purchasingPricePaise,
          changedAt: now,
          actorName: demoSession.fullName,
        ),
      );
      moved++;
    }
    return moved;
  }

  @override
  Future<String> requestProductChange({
    required String businessId,
    required ChangeKind kind,
    String? productId,
    ProductDraft? draft,
    OpeningStock? openingStock,
  }) async {
    final String id = 'cr-${_next++}';
    _changes.add(
      ChangeRequest(
        id: id,
        businessId: businessId,
        productId: productId,
        kind: kind,
        payload: <String, Object?>{
          ...?draft?.toRow(),
          ...?openingStock?.toRow(),
        },
        requestedBy: demoSession.account.id,
        requesterName: demoSession.fullName,
        status: RequestStatus.pending,
        requestedAt: DateTime.now(),
      ),
    );
    return id;
  }

  @override
  Future<void> decideChange(
    String requestId, {
    required bool approve,
    String? note,
  }) async {
    final int index = _changes.indexWhere(
      (ChangeRequest change) => change.id == requestId,
    );
    if (index < 0) return;
    final ChangeRequest request = _changes[index];
    if (approve) _applyChange(request);
    _changes[index] = ChangeRequest(
      id: request.id,
      businessId: request.businessId,
      productId: request.productId,
      kind: request.kind,
      payload: request.payload,
      requestedBy: request.requestedBy,
      requesterName: request.requesterName,
      status: RequestStatus.fromDecision(approve: approve),
      requestedAt: request.requestedAt,
      note: note ?? request.note,
    );
  }

  @override
  Future<ImportOutcome> importCatalogue({
    required String businessId,
    required List<Map<String, Object?>> rows,
  }) async {
    int created = 0;
    int updated = 0;
    int movements = 0;
    final DateTime now = DateTime.now();
    for (final Map<String, Object?> row in rows) {
      final String name = (row['name'] as String? ?? '').trim();
      if (name.isEmpty) continue;
      final String? productId = row['product_id'] as String?;
      final int index = productId == null
          ? -1
          : _catalogue.indexWhere((Product p) => p.id == productId);
      final Product product = Product(
        id: index < 0 ? 'p-${_next++}' : _catalogue[index].id,
        businessId: businessId,
        name: name,
        barcode: row['barcode'] as String?,
        category: row['category'] as String?,
        unit: row['unit'] as String? ?? 'pc',
        costPaise: _paise(row['cost_paise']),
        pricePaise: _paise(row['price_paise']),
        reorderPoint: _decimal(row['reorder_point']),
        active: true,
        createdAt: index < 0 ? now : _catalogue[index].createdAt,
      );
      if (index < 0) {
        _catalogue.add(product);
        created++;
      } else {
        _catalogue[index] = product;
        updated++;
      }
      final double opening = _decimal(row['opening_qty']);
      final String? outletId = row['outlet_id'] as String?;
      if (opening > 0 && outletId != null) {
        _move(
          product: product,
          outletId: outletId,
          kind: 'purchase',
          qty: opening,
          at: now,
          note: 'Opening stock from a file',
        );
        movements++;
      }
    }
    return ImportOutcome(
      created: created,
      updated: updated,
      movements: movements,
    );
  }

  // --- outlets and stock ----------------------------------------------------

  @override
  Future<void> addOutlet({
    required String businessId,
    required String name,
    String? address,
  }) async {
    _outlets.add(
      Outlet(
        id: 'o-${_next++}',
        businessId: businessId,
        name: name,
        address: address,
        active: true,
      ),
    );
  }

  @override
  Future<void> updateOutlet(
    String outletId, {
    required String name,
    String? address,
    required bool active,
  }) async {
    final int index = _outlets.indexWhere((Outlet o) => o.id == outletId);
    if (index < 0) return;
    _outlets[index] = Outlet(
      id: outletId,
      businessId: _outlets[index].businessId,
      name: name,
      address: address,
      active: active,
    );
  }

  @override
  Future<void> transferStock({
    required String productId,
    required String fromOutlet,
    required String toOutlet,
    required double qty,
    String? note,
  }) async {
    final DateTime now = DateTime.now();
    _move(
      product: _productById(productId),
      outletId: fromOutlet,
      kind: 'transfer_out',
      qty: -qty,
      at: now,
      note: note,
    );
    _move(
      product: _productById(productId),
      outletId: toOutlet,
      kind: 'transfer_in',
      qty: qty,
      at: now,
      note: note,
    );
  }

  @override
  Future<void> recordStock({
    required String businessId,
    required String outletId,
    required String productId,
    required String kind,
    required double qty,
    int? costPaise,
    String? note,
  }) async {
    _move(
      product: _productById(productId),
      outletId: outletId,
      kind: kind,
      qty: qty,
      at: DateTime.now(),
      note: note,
    );
  }

  @override
  Future<String> recordSale({
    required String businessId,
    required String outletId,
    required List<SaleLineDraft> lines,
    String? paymentMethod,
    String? customerId,
    String? customerName,
    int? amountPaidPaise,
    String? clientRequestId,
    String? depositMethod,
  }) async {
    if (clientRequestId != null) {
      final String? prior = _saleRequests[clientRequestId];
      if (prior != null) return prior;
    }
    if (lines.isEmpty) {
      throw const TenancyFailure('Add at least one item to the sale.');
    }
    final DateTime now = _clock();
    final bool credit = (paymentMethod ?? '').trim().toLowerCase() == 'credit';
    Customer? customer;
    if (customerId != null) {
      customer = _customerById(customerId);
      if (customer == null) {
        throw const TenancyFailure('That customer is not in this shop.');
      }
    }
    if (credit && customer == null) {
      throw const TenancyFailure('Pick a customer for a credit sale.');
    }
    final String outletName = _outletById(outletId).name;

    final List<BillLine> billLines = <BillLine>[];
    int total = 0;
    for (final SaleLineDraft line in lines) {
      final Product product = _productById(line.productId);
      billLines.add(
        BillLine(
          productName: product.name,
          unit: product.unit,
          qty: line.qty,
          unitPricePaise: line.unitPricePaise,
          unitCostPaise: product.costPaise,
        ),
      );
      total += (line.unitPricePaise * line.qty).round();
    }

    int outstanding = 0;
    BillPaymentStatus status = BillPaymentStatus.paid;
    if (credit) {
      final int deposit = amountPaidPaise ?? 0;
      if (deposit < 0) {
        throw const TenancyFailure('The deposit cannot be negative.');
      }
      if (deposit >= total) {
        throw const TenancyFailure('A credit sale must leave a balance due.');
      }
      outstanding = total - deposit;
      status = deposit > 0
          ? BillPaymentStatus.partiallyPaid
          : BillPaymentStatus.pending;
    }

    for (final SaleLineDraft line in lines) {
      _move(
        product: _productById(line.productId),
        outletId: outletId,
        kind: 'sale',
        qty: -line.qty,
        at: now,
      );
    }

    final String id = 'sale-${1000 + _next++}';
    final String? resolvedName =
        customerName != null && customerName.trim().isNotEmpty
        ? customerName.trim()
        : customer?.name;
    _bills[id] = Bill(
      id: id,
      billNo: _nextBillNo(businessId, now),
      outletId: outletId,
      outletName: outletName,
      soldAt: now,
      totalPaise: total,
      paymentMethod: paymentMethod,
      customerName: resolvedName,
      paymentStatus: status,
      outstandingPaise: outstanding,
      lines: billLines,
    );
    _saleCustomerIds[id] = customer?.id;
    if (clientRequestId != null) _saleRequests[clientRequestId] = id;
    return id;
  }

  @override
  Future<void> cancelSale(String saleId) async {
    final Bill? bill = _bills[saleId];
    if (bill == null) {
      throw const TenancyFailure('That sale was not found.');
    }
    if (bill.cancelled) {
      throw const TenancyFailure('This sale is already cancelled.');
    }
    if (bill.hasRecordedPayment) {
      throw const TenancyFailure(
        'This bill has a payment recorded. Refund or adjust the payment '
        'before cancelling.',
      );
    }
    final DateTime now = _clock();
    final String outletId = bill.outletId ?? demoOutletId;
    for (final BillLine line in bill.lines) {
      Product? product;
      for (final Product item in _catalogue) {
        if (item.name == line.productName) {
          product = item;
          break;
        }
      }
      if (product == null) continue;
      _move(
        product: product,
        outletId: outletId,
        kind: 'return',
        qty: line.qty,
        at: now,
        note: 'Sale cancelled',
      );
    }
    _bills[saleId] = _copyBill(
      bill,
      cancelledAt: now,
      paymentStatus: BillPaymentStatus.cancelled,
      outstandingPaise: 0,
    );
  }

  @override
  Future<String?> saleIdByBillNumber({
    required String businessId,
    required String billNo,
  }) async {
    final String normalised = normaliseBillNoInput(billNo);
    if (normalised.isEmpty) return null;
    for (final Bill bill in _bills.values) {
      if (bill.billNo != null &&
          normaliseBillNoInput(bill.billNo!) == normalised) {
        return bill.id;
      }
    }
    return null;
  }

  // --- customers and credit -------------------------------------------------

  @override
  Future<List<Customer>> customers(String businessId) async =>
      _customersFor(businessId);

  @override
  Future<String> createCustomer({
    required String businessId,
    required String name,
    String? phone,
  }) async {
    final String trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const TenancyFailure('Enter the customer name.');
    }
    final String id = 'c-${_next++}';
    _customers.add(
      Customer(
        id: id,
        businessId: businessId,
        name: trimmed,
        phone: phone == null || phone.trim().isEmpty ? null : phone.trim(),
        active: true,
      ),
    );
    return id;
  }

  @override
  Future<List<CustomerBill>> customerBills(String customerId) async =>
      customerBillList(customerId);

  @override
  Future<String> recordCustomerPayment({
    required String businessId,
    required String customerId,
    required int amountPaise,
    required String method,
    required String outletId,
    String? saleId,
    String? note,
    String? clientRequestId,
  }) async {
    if (clientRequestId != null) {
      final String? prior = _customerPaymentRequests[clientRequestId];
      if (prior != null) return prior;
    }
    final Customer? customer = _customerById(customerId);
    if (customer == null) {
      throw const TenancyFailure('That customer is not in this shop.');
    }
    if (!customer.active) {
      throw const TenancyFailure('That customer is inactive.');
    }
    if (amountPaise <= 0) {
      throw const TenancyFailure('Enter an amount greater than zero.');
    }
    if (method.trim().isEmpty) {
      throw const TenancyFailure('Choose how the customer paid.');
    }
    _outletById(outletId);
    final List<Bill> bills =
        _bills.values
            .where(
              (Bill bill) =>
                  !bill.cancelled &&
                  _saleCustomerIds[bill.id] == customerId &&
                  bill.outstandingPaise > 0 &&
                  (saleId == null || bill.id == saleId),
            )
            .toList()
          ..sort(
            (Bill a, Bill b) => a.soldAt.compareTo(b.soldAt) != 0
                ? a.soldAt.compareTo(b.soldAt)
                : a.id.compareTo(b.id),
          );
    if (bills.isEmpty) {
      throw TenancyFailure(
        saleId == null
            ? 'This customer has no outstanding bills.'
            : 'That bill has nothing outstanding.',
      );
    }
    final int totalOutstanding = bills.fold<int>(
      0,
      (int sum, Bill bill) => sum + bill.outstandingPaise,
    );
    if (amountPaise > totalOutstanding) {
      throw const TenancyFailure(
        'The payment is more than the outstanding balance.',
      );
    }
    int remaining = amountPaise;
    for (final Bill bill in bills) {
      if (remaining <= 0) break;
      final int applied = remaining < bill.outstandingPaise
          ? remaining
          : bill.outstandingPaise;
      final int nextOutstanding = bill.outstandingPaise - applied;
      remaining -= applied;
      _bills[bill.id] = _copyBill(
        bill,
        paymentStatus: nextOutstanding <= 0
            ? BillPaymentStatus.paid
            : BillPaymentStatus.partiallyPaid,
        outstandingPaise: nextOutstanding,
      );
    }
    final String paymentId = 'cp-${_next++}';
    if (clientRequestId != null) {
      _customerPaymentRequests[clientRequestId] = paymentId;
    }
    return paymentId;
  }

  // --- suppliers and purchases ----------------------------------------------

  @override
  Future<List<SupplierBalance>> suppliers(String businessId) async =>
      supplierBalanceList
          .where(
            (SupplierBalance supplier) => supplier.businessId == businessId,
          )
          .toList();

  @override
  Future<String> createSupplier({
    required String businessId,
    required String name,
    String? phone,
    String? email,
    String? address,
  }) async {
    final String trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw const TenancyFailure('Enter the supplier name.');
    }
    final String id = 'sup-${_next++}';
    _suppliers.add(
      _SupplierInfo(
        id: id,
        businessId: businessId,
        name: trimmed,
        phone: phone == null || phone.trim().isEmpty ? null : phone.trim(),
        active: true,
      ),
    );
    return id;
  }

  @override
  Future<String> recordPurchase({
    required String businessId,
    required String supplierId,
    required List<PurchaseLineDraft> lines,
    String? invoiceNo,
    DateTime? purchasedAt,
    DateTime? dueDate,
    int adjustmentPaise = 0,
    int paidNowPaise = 0,
    String paymentMethod = 'cash',
    String? note,
    String? clientRequestId,
  }) async {
    if (clientRequestId != null) {
      final String? prior = _purchaseRequests[clientRequestId];
      if (prior != null) return prior;
    }
    final _SupplierInfo supplier = _supplierById(supplierId);
    if (supplier.businessId != businessId || !supplier.active) {
      throw const TenancyFailure('That supplier is not in this shop.');
    }
    if (lines.isEmpty) {
      throw const TenancyFailure('Add at least one product to the purchase.');
    }
    if (paidNowPaise < 0) {
      throw const TenancyFailure('The payment cannot be negative.');
    }
    final DateTime at = purchasedAt ?? _clock();
    int lineTotal = 0;
    for (final PurchaseLineDraft line in lines) {
      if (line.qty <= 0) {
        throw const TenancyFailure(
          'Every purchase line needs a positive quantity.',
        );
      }
      if (line.unitCostPaise < 0) {
        throw const TenancyFailure('The unit cost cannot be negative.');
      }
      _productById(line.productId);
      _outletById(line.outletId);
      lineTotal += (line.qty * line.unitCostPaise).round();
    }
    final int total = lineTotal + adjustmentPaise;
    if (total < 0) {
      throw const TenancyFailure('The purchase total cannot be negative.');
    }
    if (paidNowPaise > total) {
      throw const TenancyFailure(
        'The payment cannot be more than the purchase total.',
      );
    }
    for (final PurchaseLineDraft line in lines) {
      _move(
        product: _productById(line.productId),
        outletId: line.outletId,
        kind: 'purchase',
        qty: line.qty,
        at: at,
        note:
            note ??
            (invoiceNo == null || invoiceNo.trim().isEmpty
                ? 'Purchase'
                : 'Purchase ${invoiceNo.trim()}'),
      );
    }
    final int balance = total - paidNowPaise;
    final String status = balance <= 0
        ? 'paid'
        : paidNowPaise > 0
        ? 'partially_paid'
        : 'pending';
    final String id = 'pur-${_next++}';
    if (paidNowPaise > 0) {
      _supplierPayments.add(
        _SupplierPaymentRecord(
          id: 'sp-${_next++}',
          purchaseId: id,
          amountPaise: paidNowPaise,
          paidAt: at,
          method: paymentMethod,
          note: 'Paid at purchase',
        ),
      );
    }
    final String? trimmedInvoice = invoiceNo == null || invoiceNo.trim().isEmpty
        ? null
        : invoiceNo.trim();
    _purchases.add(
      PurchaseBalance(
        id: id,
        businessId: businessId,
        supplierId: supplier.id,
        supplierName: supplier.name,
        invoiceNo: trimmedInvoice,
        purchasedAt: at,
        dueDate: dueDate,
        totalPaise: total,
        paidPaise: paidNowPaise,
        balancePaise: balance,
        status: status,
      ),
    );
    _purchaseLines[id] = List<PurchaseLineDraft>.unmodifiable(lines);
    if (clientRequestId != null) _purchaseRequests[clientRequestId] = id;
    return id;
  }

  @override
  Future<String> recordSupplierPayment({
    required String purchaseId,
    required int amountPaise,
    required String method,
    DateTime? paidAt,
    String? reference,
    String? note,
    String? clientRequestId,
  }) async {
    if (role != BusinessRole.owner) {
      throw const TenancyFailure(
        'Only an owner can record a supplier payment.',
      );
    }
    if (clientRequestId != null) {
      final String? prior = _supplierPaymentRequests[clientRequestId];
      if (prior != null) return prior;
    }
    final int index = _purchases.indexWhere(
      (PurchaseBalance purchase) => purchase.id == purchaseId,
    );
    if (index < 0) {
      throw const TenancyFailure('That purchase is not in this shop.');
    }
    final PurchaseBalance purchase = _purchases[index];
    if (purchase.isVoided) {
      throw const TenancyFailure('That purchase was voided.');
    }
    if (amountPaise <= 0) {
      throw const TenancyFailure('Enter a payment greater than zero.');
    }
    if (amountPaise > purchase.balancePaise) {
      throw const TenancyFailure('The payment is more than the balance due.');
    }
    final int paid = purchase.paidPaise + amountPaise;
    final int balance = purchase.totalPaise - paid;
    _purchases[index] = _copyPurchase(
      purchase,
      paidPaise: paid,
      balancePaise: balance,
      status: balance <= 0 ? 'paid' : 'partially_paid',
    );
    final String paymentId = 'sp-${_next++}';
    _supplierPayments.add(
      _SupplierPaymentRecord(
        id: paymentId,
        purchaseId: purchaseId,
        amountPaise: amountPaise,
        paidAt: paidAt ?? _clock(),
        method: method,
        reference: reference,
        note: note,
      ),
    );
    if (clientRequestId != null) {
      _supplierPaymentRequests[clientRequestId] = paymentId;
    }
    return paymentId;
  }

  @override
  Future<List<PurchaseBalance>> purchaseBalances(
    String businessId, {
    String? supplierId,
  }) async => purchaseBalanceList
      .where(
        (PurchaseBalance purchase) =>
            purchase.businessId == businessId &&
            (supplierId == null || purchase.supplierId == supplierId),
      )
      .toList();

  @override
  Future<void> voidSupplierPayment(String paymentId, {String? reason}) async {
    if (role != BusinessRole.owner) {
      throw const TenancyFailure('Only an owner can void a supplier payment.');
    }
    final int paymentIndex = _supplierPayments.indexWhere(
      (_SupplierPaymentRecord payment) => payment.id == paymentId,
    );
    if (paymentIndex < 0) {
      throw const TenancyFailure('That payment was not found.');
    }
    final _SupplierPaymentRecord payment = _supplierPayments[paymentIndex];
    if (payment.voided) {
      throw const TenancyFailure('That payment is already voided.');
    }
    payment.voided = true;
    final int index = _purchases.indexWhere(
      (PurchaseBalance purchase) => purchase.id == payment.purchaseId,
    );
    if (index < 0) return;
    final PurchaseBalance purchase = _purchases[index];
    final int paid = purchase.paidPaise - payment.amountPaise < 0
        ? 0
        : purchase.paidPaise - payment.amountPaise;
    final int balance = purchase.totalPaise - paid;
    final String status = purchase.isVoided
        ? 'voided'
        : balance <= 0
        ? 'paid'
        : paid > 0
        ? 'partially_paid'
        : 'pending';
    _purchases[index] = _copyPurchase(
      purchase,
      paidPaise: paid,
      balancePaise: balance,
      status: status,
    );
  }

  @override
  Future<void> voidPurchase(String purchaseId, {String? reason}) async {
    if (role != BusinessRole.owner) {
      throw const TenancyFailure('Only an owner can void a purchase.');
    }
    final int index = _purchases.indexWhere(
      (PurchaseBalance purchase) => purchase.id == purchaseId,
    );
    if (index < 0) {
      throw const TenancyFailure('That purchase is not in this shop.');
    }
    final PurchaseBalance purchase = _purchases[index];
    if (purchase.isVoided) {
      throw const TenancyFailure('That purchase is already voided.');
    }
    if (_supplierPayments.any(
      (_SupplierPaymentRecord payment) =>
          payment.purchaseId == purchaseId && !payment.voided,
    )) {
      throw const TenancyFailure(
        'Void the live payments on this purchase before voiding it.',
      );
    }
    final List<PurchaseLineDraft>? lines = _purchaseLines[purchaseId];
    if (lines != null) {
      final Map<String, double> needed = <String, double>{};
      final Map<String, PurchaseLineDraft> sample =
          <String, PurchaseLineDraft>{};
      for (final PurchaseLineDraft line in lines) {
        final String key = '${line.productId}|${line.outletId}';
        needed[key] = (needed[key] ?? 0) + line.qty;
        sample.putIfAbsent(key, () => line);
      }
      for (final MapEntry<String, double> entry in needed.entries) {
        final PurchaseLineDraft line = sample[entry.key]!;
        final double available = _onHand(line.productId, line.outletId);
        if (available < entry.value) {
          final Product product = _productById(line.productId);
          final String outletName = _outletById(line.outletId).name;
          throw TenancyFailure(
            '${product.name} has only ${formatQty(available)} '
            '${product.unit} at $outletName, so this purchase cannot be '
            'voided until its stock is adjusted.',
          );
        }
      }
    }
    final DateTime now = _clock();
    _purchases[index] = _copyPurchase(
      purchase,
      status: 'voided',
      voidedAt: now,
    );
    if (lines == null) return;
    final String? cleanReason = reason == null || reason.trim().isEmpty
        ? null
        : reason.trim();
    for (final PurchaseLineDraft line in lines) {
      final int productIndex = _catalogue.indexWhere(
        (Product product) => product.id == line.productId,
      );
      if (productIndex < 0) continue;
      _move(
        product: _catalogue[productIndex],
        outletId: line.outletId,
        kind: 'purchase_void',
        qty: -line.qty,
        at: now,
        note: cleanReason == null
            ? 'Purchase voided'
            : 'Purchase voided: $cleanReason',
      );
    }
  }

  // --- expenses --------------------------------------------------------------

  @override
  Future<List<Expense>> expenses(String businessId) async => expenseList
      .where((Expense expense) => expense.businessId == businessId)
      .toList();

  @override
  Future<String> createExpense({
    required String businessId,
    required int amountPaise,
    required String category,
    required String paidFrom,
    String? outletId,
    String? payee,
    String? note,
    DateTime? incurredOn,
    String? clientRequestId,
  }) async {
    if (clientRequestId != null) {
      final String? prior = _expenseRequests[clientRequestId];
      if (prior != null) return prior;
    }
    if (amountPaise <= 0) {
      throw const TenancyFailure('Enter an expense amount greater than zero.');
    }
    final String trimmedCategory = category.trim();
    if (trimmedCategory.isEmpty) {
      throw const TenancyFailure('Choose an expense category.');
    }
    final String trimmedSource = paidFrom.trim();
    if (trimmedSource.isEmpty) {
      throw const TenancyFailure('Say where the money came from.');
    }
    String? outletName;
    if (outletId != null) {
      outletName = _outletById(outletId).name;
    }
    final DateTime now = _clock();
    final bool owner = role == BusinessRole.owner;
    final String id = 'exp-${_next++}';
    _expenses.add(
      Expense(
        id: id,
        businessId: businessId,
        outletId: outletId,
        outletName: outletName,
        category: trimmedCategory,
        payee: payee?.trim() ?? '',
        note: note?.trim() ?? '',
        amountPaise: amountPaise,
        paidFrom: trimmedSource,
        status: owner ? ExpenseStatus.approved : ExpenseStatus.pending,
        incurredOn: _day(incurredOn ?? now),
        createdAt: now,
        createdBy: demoAccount.id,
        createdByName: demoSession.fullName,
        decidedBy: owner ? demoAccount.id : null,
        decidedAt: owner ? now : null,
      ),
    );
    if (clientRequestId != null) _expenseRequests[clientRequestId] = id;
    return id;
  }

  @override
  Future<void> decideExpense(
    String expenseId, {
    required bool approve,
    String? note,
  }) async {
    if (role != BusinessRole.owner) {
      throw const TenancyFailure('Only an owner can decide an expense.');
    }
    final int index = _expenses.indexWhere(
      (Expense expense) => expense.id == expenseId,
    );
    if (index < 0) {
      throw const TenancyFailure('That expense was not found.');
    }
    final Expense expense = _expenses[index];
    if (expense.isVoided) {
      throw const TenancyFailure('That expense was voided.');
    }
    if (!expense.isPending) {
      throw const TenancyFailure('That expense has already been decided.');
    }
    _expenses[index] = _copyExpense(
      expense,
      status: approve ? ExpenseStatus.approved : ExpenseStatus.rejected,
      decisionNote: note,
      decidedBy: demoAccount.id,
      decidedAt: _clock(),
    );
  }

  @override
  Future<void> voidExpense(String expenseId, {String? reason}) async {
    if (role != BusinessRole.owner) {
      throw const TenancyFailure('Only an owner can void an expense.');
    }
    final int index = _expenses.indexWhere(
      (Expense expense) => expense.id == expenseId,
    );
    if (index < 0) {
      throw const TenancyFailure('That expense was not found.');
    }
    final Expense expense = _expenses[index];
    if (expense.isVoided) {
      throw const TenancyFailure('That expense is already voided.');
    }
    if (!expense.isApproved) {
      throw const TenancyFailure('Only an approved expense can be voided.');
    }
    _expenses[index] = _copyExpense(
      expense,
      status: ExpenseStatus.voided,
      voidReason: reason,
      voidedAt: _clock(),
    );
  }

  // --- people and membership ------------------------------------------------

  @override
  Future<BusinessKey> createKey(String businessId, BusinessRole role) async {
    final DateTime now = DateTime.now();
    final String code = 'GS-${role.name.toUpperCase()}-${100 + _next++}';
    final BusinessKey key = BusinessKey(
      id: 'k-${_next++}',
      code: code,
      role: role,
      createdAt: now,
      expiresAt: now.add(const Duration(days: 7)),
      revoked: false,
    );
    _keys.insert(0, key);
    return key;
  }

  @override
  Future<void> revokeKey(String keyId) async {
    final int index = _keys.indexWhere((BusinessKey key) => key.id == keyId);
    if (index < 0) return;
    final BusinessKey key = _keys[index];
    _keys[index] = BusinessKey(
      id: key.id,
      code: key.code,
      role: key.role,
      createdAt: key.createdAt,
      expiresAt: key.expiresAt,
      revoked: true,
    );
  }

  @override
  Future<void> decideJoin(
    String requestId, {
    required bool approve,
    String? note,
  }) async {
    final int index = _joins.indexWhere(
      (JoinRequest join) => join.id == requestId,
    );
    if (index < 0) return;
    final JoinRequest request = _joins.removeAt(index);
    if (!approve) return;
    _team.add(
      Member(
        membershipId: 'm-${_next++}',
        userId: request.userId,
        fullName: request.memberName,
        role: request.role,
        active: true,
        joinedAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> setMemberActive(String membershipId, bool active) async {
    final int index = _team.indexWhere(
      (Member member) => member.membershipId == membershipId,
    );
    if (index < 0) return;
    final Member member = _team[index];
    _team[index] = Member(
      membershipId: member.membershipId,
      userId: member.userId,
      fullName: member.fullName,
      role: member.role,
      active: active,
      joinedAt: member.joinedAt,
    );
  }

  @override
  Future<void> requestLeave(String businessId) async {}

  @override
  Future<void> deleteBusiness(String businessId) async {}

  @override
  Future<void> decideLeave(
    String requestId, {
    required bool approve,
    String? note,
  }) async {}

  // --- internals ------------------------------------------------------------

  /// The next printed bill number for [businessId] on [at]'s day: `DDMMYY`
  /// plus the next unused daily sequence (001, 002, ...), reset by the date.
  String _nextBillNo(String businessId, DateTime at) {
    final String prefix = formatBillNo(at, 1).substring(0, 6);
    int highest = 0;
    for (final Bill bill in _bills.values) {
      final String? number = bill.billNo;
      if (number == null || number.length < 9 || !number.startsWith(prefix)) {
        continue;
      }
      final int? sequence = int.tryParse(number.substring(6));
      if (sequence != null && sequence > highest) highest = sequence;
    }
    return formatBillNo(at, highest + 1);
  }

  Bill _copyBill(
    Bill bill, {
    String? billNo,
    String? customerName,
    BillPaymentStatus? paymentStatus,
    int? outstandingPaise,
    DateTime? cancelledAt,
  }) => Bill(
    id: bill.id,
    billNo: billNo ?? bill.billNo,
    outletId: bill.outletId,
    outletName: bill.outletName,
    soldAt: bill.soldAt,
    totalPaise: bill.totalPaise,
    paymentMethod: bill.paymentMethod,
    lines: bill.lines,
    cancelledAt: cancelledAt ?? bill.cancelledAt,
    customerName: customerName ?? bill.customerName,
    paymentStatus: paymentStatus ?? bill.paymentStatus,
    outstandingPaise: outstandingPaise ?? bill.outstandingPaise,
  );

  PurchaseBalance _copyPurchase(
    PurchaseBalance purchase, {
    int? paidPaise,
    int? balancePaise,
    String? status,
    DateTime? voidedAt,
  }) => PurchaseBalance(
    id: purchase.id,
    businessId: purchase.businessId,
    supplierId: purchase.supplierId,
    supplierName: purchase.supplierName,
    invoiceNo: purchase.invoiceNo,
    purchasedAt: purchase.purchasedAt,
    dueDate: purchase.dueDate,
    totalPaise: purchase.totalPaise,
    paidPaise: paidPaise ?? purchase.paidPaise,
    balancePaise: balancePaise ?? purchase.balancePaise,
    status: status ?? purchase.status,
    voidedAt: voidedAt ?? purchase.voidedAt,
  );

  Expense _copyExpense(
    Expense expense, {
    ExpenseStatus? status,
    String? decisionNote,
    String? decidedBy,
    DateTime? decidedAt,
    DateTime? voidedAt,
    String? voidReason,
  }) => Expense(
    id: expense.id,
    businessId: expense.businessId,
    outletId: expense.outletId,
    outletName: expense.outletName,
    category: expense.category,
    payee: expense.payee,
    note: expense.note,
    amountPaise: expense.amountPaise,
    paidFrom: expense.paidFrom,
    status: status ?? expense.status,
    incurredOn: expense.incurredOn,
    createdAt: expense.createdAt,
    createdBy: expense.createdBy,
    createdByName: expense.createdByName,
    decisionNote: decisionNote ?? expense.decisionNote,
    decidedBy: decidedBy ?? expense.decidedBy,
    decidedAt: decidedAt ?? expense.decidedAt,
    voidedAt: voidedAt ?? expense.voidedAt,
    voidReason: voidReason ?? expense.voidReason,
    payerUserId: expense.payerUserId,
  );

  Customer? _customerById(String customerId) {
    for (final Customer customer in _customers) {
      if (customer.id == customerId) return customer;
    }
    return null;
  }

  _SupplierInfo _supplierById(String supplierId) {
    for (final _SupplierInfo supplier in _suppliers) {
      if (supplier.id == supplierId) return supplier;
    }
    throw const TenancyFailure('That supplier is not in this shop.');
  }

  static DateTime _day(DateTime at) => DateTime(at.year, at.month, at.day);

  /// Applies an approved change to the catalogue.
  void _applyChange(ChangeRequest request) {
    switch (request.kind) {
      case ChangeKind.add:
        final Map<String, Object?> payload = request.payload;
        final String name = (payload['name'] as String? ?? '').trim();
        if (name.isEmpty) return;
        final PricingConfig config = payload.containsKey('pricing_method')
            ? PricingConfig.fromRow(payload)
            : PricingConfig.legacy(pricePaise: _paise(payload['price_paise']));
        final ProductPrices prices = calculateProductPrices(
          pricing: config,
          manualPurchaseCostPaise: _paise(payload['cost_paise']),
        );
        _catalogue.add(
          Product(
            id: 'p-${_next++}',
            businessId: request.businessId,
            name: name,
            unit: payload['unit'] as String? ?? 'pc',
            costPaise: prices.purchasingPricePaise,
            pricePaise: prices.sellingPricePaise,
            reorderPoint: _decimal(payload['reorder_point']),
            active: true,
            createdAt: DateTime.now(),
            pricing: config,
          ),
        );
      case ChangeKind.edit:
        final String? productId = request.productId;
        if (productId == null) return;
        final int index = _catalogue.indexWhere(
          (Product product) => product.id == productId,
        );
        if (index < 0) return;
        final Map<String, Object?> payload = request.payload;
        final Product old = _catalogue[index];
        final bool hasPricing = payload.containsKey('pricing_method');
        final PricingConfig config = hasPricing
            ? PricingConfig.fromRow(payload)
            : payload.containsKey('price_paise') ||
                  payload.containsKey('cost_paise')
            ? PricingConfig.legacy(
                pricePaise: _paise(payload['price_paise'], old.pricePaise),
              )
            : old.pricingConfig;
        final ProductPrices prices = calculateProductPrices(
          pricing: config,
          manualPurchaseCostPaise: _paise(payload['cost_paise'], old.costPaise),
        );
        _catalogue[index] = Product(
          id: old.id,
          businessId: old.businessId,
          name: payload['name'] as String? ?? old.name,
          barcode: payload['barcode'] as String? ?? old.barcode,
          category: payload['category'] as String? ?? old.category,
          unit: payload['unit'] as String? ?? old.unit,
          costPaise: prices.purchasingPricePaise,
          pricePaise: prices.sellingPricePaise,
          reorderPoint: _decimal(payload['reorder_point'], old.reorderPoint),
          active: old.active,
          createdAt: old.createdAt,
          pricing: config,
        );
      case ChangeKind.delete:
        final String? productId = request.productId;
        if (productId != null) deactivateProduct(productId);
    }
  }

  /// Writes one signed movement, which is the only thing stock is made of.
  void _move({
    required Product product,
    required String outletId,
    required String kind,
    required double qty,
    required DateTime at,
    String? note,
  }) {
    final double before = _onHand(product.id, outletId);
    _movements.add(
      StockMovement(
        id: 'mv-${_next++}',
        productId: product.id,
        outletId: outletId,
        kind: kind,
        qty: qty,
        createdAt: at,
        note: note,
      ),
    );
    _stock.removeWhere(
      (StockLevel level) =>
          level.productId == product.id && level.outletId == outletId,
    );
    _stock.add(
      StockLevel(productId: product.id, outletId: outletId, qty: before + qty),
    );
    _ledger.add(
      StockLedgerEntry(
        id: 'l-${_next++}',
        productName: product.name,
        unit: product.unit,
        outletId: outletId,
        outletName: _outletById(outletId).name,
        kind: kind,
        qty: qty,
        createdAt: at,
        actorName: demoSession.fullName,
        note: note,
      ),
    );
    _stocked.add(product.id);
  }

  double _onHand(String productId, String outletId) => _stock
      .where(
        (StockLevel level) =>
            level.productId == productId && level.outletId == outletId,
      )
      .fold<double>(0, (double sum, StockLevel level) => sum + level.qty);

  int _indexOf(String productId) {
    final int index = _catalogue.indexWhere(
      (Product product) => product.id == productId,
    );
    if (index < 0) {
      throw const TenancyFailure('That product is not in this shop.');
    }
    return index;
  }

  Product _productById(String productId) => _catalogue[_indexOf(productId)];

  Outlet _outletById(String outletId) => _outlets.firstWhere(
    (Outlet outlet) => outlet.id == outletId,
    orElse: () =>
        throw const TenancyFailure('That outlet is not in this shop.'),
  );

  static int _byProductName(Product a, Product b) => a.name.compareTo(b.name);

  static int _byOutletName(Outlet a, Outlet b) => a.name.compareTo(b.name);

  static double _decimal(Object? raw, [double fallback = 0]) =>
      raw is num ? raw.toDouble() : fallback;

  static int _paise(Object? raw, [int fallback = 0]) =>
      raw is num ? raw.round() : fallback;
}

class _SupplierInfo {
  const _SupplierInfo({
    required this.id,
    required this.businessId,
    required this.name,
    required this.active,
    this.phone,
  });

  final String id;
  final String businessId;
  final String name;
  final String? phone;
  final bool active;
}

class _SupplierPaymentRecord {
  _SupplierPaymentRecord({
    required this.id,
    required this.purchaseId,
    required this.amountPaise,
    required this.paidAt,
    required this.method,
    this.reference,
    this.note,
  });

  final String id;
  final String purchaseId;
  final int amountPaise;
  final DateTime paidAt;
  final String method;
  final String? reference;
  final String? note;
  bool voided = false;
}
