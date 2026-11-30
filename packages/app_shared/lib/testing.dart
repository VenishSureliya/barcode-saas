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

import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'src/auth/auth_providers.dart';
import 'src/auth/session.dart';
import 'src/tenancy/tenancy_providers.dart';
import 'src/tenancy/tenancy_repository.dart';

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

final DateTime _now = DateTime(2026, 12, 1, 10);

final List<Product> demoProducts = <Product>[
  Product(
    id: 'p1',
    businessId: demoBusinessId,
    sku: 'EL-3392',
    name: 'Basalt 65% Keyboard',
    unit: 'pc',
    costPaise: 420000,
    pricePaise: 650000,
    reorderPoint: 12,
    active: true,
    createdAt: _now,
  ),
  Product(
    id: 'p2',
    businessId: demoBusinessId,
    sku: 'HK-1180',
    name: 'Solstice Desk Lamp',
    unit: 'pc',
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
  const StockLevel(
    productId: 'p1',
    outletId: demoOutletId,
    qty: 0,
  ),
  const StockLevel(
    productId: 'p2',
    outletId: demoOutletId,
    qty: 3,
  ),
  const StockLevel(
    productId: 'p2',
    outletId: demoSecondOutletId,
    qty: 9,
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
    stockValuePaise: 2400000,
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
    stockValuePaise: 1350000,
    lowStockCount: 0,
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
    stockValuePaise: 3750000,
    lowStockCount: 2,
    outletCount: 2,
    productCount: 2,
  ),
  month: const BusinessSummary(
    revenuePaise: 15000000,
    cogsPaise: 9000000,
    saleCount: 96,
    itemsSold: 184,
    stockValuePaise: 3750000,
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
}) => ProviderScope(
  overrides: [
    accountProvider.overrideWith(
      (Ref ref) => Stream<Account?>.value(
        Account(id: session.account.id, email: email),
      ),
    ),
    sessionProvider.overrideWith((Ref ref) async => session),
    dashboardProvider.overrideWith(
      (Ref ref) async => dashboard ?? demoDashboard,
    ),
    ..._emptyReads,
  ],
  child: home,
);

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
        ..._emptyReads,
      ],
      child: home,
    );

/// Nobody signed in.
Widget signedOutApp(Widget home) => ProviderScope(
  overrides: [
    accountProvider.overrideWith((Ref ref) => Stream<Account?>.value(null)),
    sessionProvider.overrideWith((Ref ref) async => null),
    ..._emptyReads,
  ],
  child: home,
);

/// Reads that screens may perform before anyone has decided to look at them.
///
/// They answer immediately with the smallest honest value, so a test never
/// waits on a network call that will not happen.
final _emptyReads = [
  myJoinRequestsProvider.overrideWith(
    (Ref ref) async => const <JoinRequest>[],
  ),
  outletsProvider.overrideWith((Ref ref) async => demoOutlets),
  teamProvider.overrideWith((Ref ref) async => demoTeam),
  productsProvider.overrideWith((Ref ref) async => demoProducts),
  stockLevelsProvider.overrideWith((Ref ref) async => demoStock),
  joinRequestsProvider.overrideWith((Ref ref) async => const <JoinRequest>[]),
  changeRequestsProvider.overrideWith(
    (Ref ref) async => const <ChangeRequest>[],
  ),
  myChangeRequestsProvider.overrideWith(
    (Ref ref) async => const <ChangeRequest>[],
  ),
  businessKeysProvider.overrideWith((Ref ref) async => const <BusinessKey>[]),
  outletComparisonProvider.overrideWith(
    (Ref ref) async => demoOutletSnapshots,
  ),
  mySalesProvider.overrideWith(
    (Ref ref) async => const <Map<String, dynamic>>[],
  ),
  amIPlatformAdminProvider.overrideWith((Ref ref) async => false),
  developerDirectoryProvider.overrideWith(
    (Ref ref) async => const <BusinessDirectoryEntry>[],
  ),
  developerLeaveQueueProvider.overrideWith(
    (Ref ref) async => const <LeaveRequest>[],
  ),
];
