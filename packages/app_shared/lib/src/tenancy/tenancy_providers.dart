import 'package:app_core/app_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/auth_providers.dart';
import '../auth/session.dart';
import 'tenancy_repository.dart';

/// Every Supabase call that is not authentication.
final Provider<TenancyRepository> tenancyRepositoryProvider =
    Provider<TenancyRepository>(
      (Ref ref) => TenancyRepository(ref.watch(supabaseProvider)),
    );

/// The person and every business they can act in.
///
/// Rebuilt when the account changes. After redeeming a key or creating a
/// business a screen calls `ref.invalidate(sessionProvider)` to re-read it,
/// because approval is something another person does.
final FutureProvider<Session?> sessionProvider = FutureProvider<Session?>((
  Ref ref,
) async {
  final Account? account = await ref.watch(accountProvider.future);
  if (account == null) return null;
  return ref.watch(authRepositoryProvider).session();
});

/// Which of the person's businesses the shell is showing.
///
/// Held in memory only: a reload starts at the first business, which is the
/// least surprising place to land.
class SelectedBusiness extends Notifier<String?> {
  @override
  String? build() => null;

  void select(String businessId) => state = businessId;
}

final NotifierProvider<SelectedBusiness, String?> selectedBusinessProvider =
    NotifierProvider<SelectedBusiness, String?>(SelectedBusiness.new);

/// The business the screens read, already resolved against the person's list.
final Provider<Membership?> currentMembershipProvider = Provider<Membership?>((
  Ref ref,
) {
  final Session? session = ref.watch(sessionProvider).value;
  return session?.memberOf(ref.watch(selectedBusinessProvider));
});

final Provider<String?> businessIdProvider = Provider<String?>(
  (Ref ref) => ref.watch(currentMembershipProvider)?.businessId,
);

final Provider<BusinessRole?> roleProvider = Provider<BusinessRole?>(
  (Ref ref) => ref.watch(currentMembershipProvider)?.role,
);

/// The person's own requests, readable before they are a member.
final FutureProvider<List<JoinRequest>> myJoinRequestsProvider =
    FutureProvider<List<JoinRequest>>((Ref ref) async {
      final Session? session = ref.watch(sessionProvider).value;
      if (session == null) return const <JoinRequest>[];
      return ref.watch(tenancyRepositoryProvider).myJoinRequests();
    });

// --- reads, scoped to the business in view -----------------------------------

final FutureProvider<List<Outlet>> outletsProvider =
    FutureProvider<List<Outlet>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <Outlet>[];
      return ref.watch(tenancyRepositoryProvider).outlets(businessId);
    });

final FutureProvider<List<Member>> teamProvider = FutureProvider<List<Member>>((
  Ref ref,
) async {
  final String? businessId = ref.watch(businessIdProvider);
  if (businessId == null) return const <Member>[];
  return ref.watch(tenancyRepositoryProvider).team(businessId);
});

final FutureProvider<List<Product>> productsProvider =
    FutureProvider<List<Product>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <Product>[];
      return ref.watch(tenancyRepositoryProvider).products(businessId);
    });

final FutureProvider<List<StockLevel>> stockLevelsProvider =
    FutureProvider<List<StockLevel>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <StockLevel>[];
      return ref.watch(tenancyRepositoryProvider).stockLevels(businessId);
    });

/// The products that have ever moved at an outlet, keyed by that outlet.
///
/// The key is nullable on purpose: null is the whole business on one label
/// sheet, and a real id is that outlet alone. It is a family so switching
/// outlets reuses an answer instead of asking again.
final stockedProductIdsProvider = FutureProvider.family<Set<String>, String?>((
  Ref ref,
  String? outletId,
) async {
  final String? businessId = ref.watch(businessIdProvider);
  if (businessId == null) return const <String>{};
  return ref
      .watch(tenancyRepositoryProvider)
      .stockedProductIds(businessId: businessId, outletId: outletId);
});

/// What the stock on hand would bring in if every last unit sold at list price.
///
/// This is the dashboard's opening number: it turns a pile of goods into one
/// rupee figure without inventing a forecast. It reads the catalogue and the
/// outlet counts that Inventory already shows, so it moves the moment either
/// does; the aggregate dashboard call cannot answer it because it sums stock at
/// cost, not at the price on the product.
typedef StockAtList = ({int paise, double items, int products, int outlets});

final Provider<AsyncValue<StockAtList>> expectedStockRevenueProvider =
    Provider<AsyncValue<StockAtList>>((Ref ref) {
      final AsyncValue<List<Product>> products = ref.watch(productsProvider);
      final AsyncValue<List<StockLevel>> levels = ref.watch(
        stockLevelsProvider,
      );
      for (final AsyncValue<Object?> read in <AsyncValue<Object?>>[
        products,
        levels,
      ]) {
        if (read.hasError) {
          return AsyncValue<StockAtList>.error(
            read.error!,
            read.stackTrace ?? StackTrace.empty,
          );
        }
      }

      final List<Product>? catalogue = products.value;
      final List<StockLevel>? onHand = levels.value;
      if (catalogue == null || onHand == null) {
        return const AsyncValue<StockAtList>.loading();
      }

      final Map<String, Product> byId = <String, Product>{
        for (final Product product in catalogue)
          if (product.active) product.id: product,
      };

      int paise = 0;
      double items = 0;
      final Set<String> productIds = <String>{};
      final Set<String> outletIds = <String>{};
      for (final StockLevel level in onHand) {
        final Product? product = byId[level.productId];
        if (product == null || level.qty <= 0) continue;
        paise += (level.qty * product.pricePaise).round();
        items += level.qty;
        productIds.add(product.id);
        outletIds.add(level.outletId);
      }

      return AsyncValue<StockAtList>.data((
        paise: paise,
        items: items,
        products: productIds.length,
        outlets: outletIds.length,
      ));
    });

/// The ledger for one product, read by its detail page.
final stockMovementsProvider =
    FutureProvider.family<List<StockMovement>, String>((
      Ref ref,
      String productId,
    ) async {
      if (ref.watch(businessIdProvider) == null) return const <StockMovement>[];
      return ref.watch(tenancyRepositoryProvider).stockMovements(productId);
    });

final FutureProvider<List<JoinRequest>> joinRequestsProvider =
    FutureProvider<List<JoinRequest>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null || ref.watch(roleProvider) != BusinessRole.owner) {
        return const <JoinRequest>[];
      }
      return ref.watch(tenancyRepositoryProvider).joinRequests(businessId);
    });

final FutureProvider<List<ChangeRequest>> changeRequestsProvider =
    FutureProvider<List<ChangeRequest>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null || ref.watch(roleProvider) != BusinessRole.owner) {
        return const <ChangeRequest>[];
      }
      return ref.watch(tenancyRepositoryProvider).changeRequests(businessId);
    });

/// The employee's own proposals, so they can see what an owner decided.
final FutureProvider<List<ChangeRequest>> myChangeRequestsProvider =
    FutureProvider<List<ChangeRequest>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      final String? userId = ref.watch(sessionProvider).value?.account.id;
      if (businessId == null || userId == null) return const <ChangeRequest>[];
      return ref
          .watch(tenancyRepositoryProvider)
          .changeRequests(businessId, requestedBy: userId);
    });

final FutureProvider<List<BusinessKey>> businessKeysProvider =
    FutureProvider<List<BusinessKey>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null || ref.watch(roleProvider) != BusinessRole.owner) {
        return const <BusinessKey>[];
      }
      return ref.watch(tenancyRepositoryProvider).businessKeys(businessId);
    });

/// How many things are waiting for an owner: joins and catalogue changes.
final Provider<int> pendingApprovalsProvider = Provider<int>((Ref ref) {
  if (ref.watch(roleProvider) != BusinessRole.owner) return 0;
  final int joins = ref.watch(joinRequestsProvider).value?.length ?? 0;
  final int changes = ref.watch(changeRequestsProvider).value?.length ?? 0;
  return joins + changes;
});

final FutureProvider<DashboardData> dashboardProvider =
    FutureProvider<DashboardData>((Ref ref) async {
      final Membership? membership = ref.watch(currentMembershipProvider);
      if (membership == null) {
        throw const TenancyFailure('Pick a business first.');
      }
      return ref
          .watch(tenancyRepositoryProvider)
          .dashboard(businessId: membership.businessId, role: membership.role);
    });

// --- reports -----------------------------------------------------------------

/// The windows the comparison can be read over. There is no free date picker:
/// three answers cover the questions a shop actually asks.
enum ReportPeriod {
  today('Today'),
  week('Last 7 days'),
  month('This month');

  const ReportPeriod(this.label);

  final String label;

  /// The short name for compact controls such as the dashboard dropdown.
  String get shortLabel => switch (this) {
    ReportPeriod.today => 'Today',
    ReportPeriod.week => 'Week',
    ReportPeriod.month => 'Month',
  };

  /// `[since, until)` in local time, which is what the database expects back
  /// as an instant.
  ({DateTime since, DateTime until}) get range {
    final DateTime now = DateTime.now();
    final DateTime end = now.add(const Duration(seconds: 1));
    return switch (this) {
      ReportPeriod.today => (
        since: DateTime(now.year, now.month, now.day),
        until: end,
      ),
      ReportPeriod.week => (
        since: DateTime(
          now.year,
          now.month,
          now.day,
        ).subtract(const Duration(days: 6)),
        until: end,
      ),
      ReportPeriod.month => (since: DateTime(now.year, now.month), until: end),
    };
  }
}

class ReportPeriodChoice extends Notifier<ReportPeriod> {
  @override
  ReportPeriod build() => ReportPeriod.week;

  void choose(ReportPeriod period) => state = period;
}

final NotifierProvider<ReportPeriodChoice, ReportPeriod> reportPeriodProvider =
    NotifierProvider<ReportPeriodChoice, ReportPeriod>(ReportPeriodChoice.new);

final FutureProvider<List<OutletSnapshot>> outletComparisonProvider =
    FutureProvider<List<OutletSnapshot>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <OutletSnapshot>[];
      final ({DateTime since, DateTime until}) range = ref
          .watch(reportPeriodProvider)
          .range;
      return ref
          .watch(tenancyRepositoryProvider)
          .outletComparison(
            businessId: businessId,
            since: range.since,
            until: range.until,
          );
    });

/// When every product last sold, for the dead-stock panel.
final FutureProvider<Map<String, DateTime>> lastSoldProvider =
    FutureProvider<Map<String, DateTime>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <String, DateTime>{};
      return ref.watch(tenancyRepositoryProvider).lastSold(businessId);
    });

/// The physical flow per outlet for the selected report period.
final FutureProvider<List<OutletMovement>> movementSummaryProvider =
    FutureProvider<List<OutletMovement>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <OutletMovement>[];
      final ({DateTime since, DateTime until}) range = ref
          .watch(reportPeriodProvider)
          .range;
      return ref
          .watch(tenancyRepositoryProvider)
          .movementSummary(
            businessId: businessId,
            since: range.since,
            until: range.until,
          );
    });

/// How long a product may sit without a sale before the report calls it dead.
///
/// Kept beside the report like the period: changing the window is a reading
/// choice, not a setting the rest of the app should inherit.
class DeadStockWindow extends Notifier<int> {
  @override
  int build() => 30;

  void choose(int days) => state = days;
}

final NotifierProvider<DeadStockWindow, int> deadStockWindowProvider =
    NotifierProvider<DeadStockWindow, int>(DeadStockWindow.new);

/// The dead-stock list for the chosen window, derived from reads the app
/// already made plus the last-sale lookup.
final FutureProvider<List<DeadStockItem>> deadStockProvider =
    FutureProvider<List<DeadStockItem>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <DeadStockItem>[];
      final int days = ref.watch(deadStockWindowProvider);
      final List<Product> products = await ref.watch(productsProvider.future);
      final List<StockLevel> levels = await ref.watch(
        stockLevelsProvider.future,
      );
      final Map<String, DateTime> lastSold = await ref.watch(
        lastSoldProvider.future,
      );
      return deadStock(
        products: products,
        levels: levels,
        lastSold: lastSold,
        days: days,
        now: DateTime.now(),
      );
    });

/// What the shelves are worth, at cost, at list and by category.
final Provider<StockValue> stockValueProvider = Provider<StockValue>((Ref ref) {
  final List<Product> products =
      ref.watch(productsProvider).value ?? const <Product>[];
  final List<StockLevel> levels =
      ref.watch(stockLevelsProvider).value ?? const <StockLevel>[];
  return valueStock(products: products, levels: levels);
});

final Provider<List<CategoryValue>> categoryValueProvider =
    Provider<List<CategoryValue>>((Ref ref) {
      final List<Product> products =
          ref.watch(productsProvider).value ?? const <Product>[];
      final List<StockLevel> levels =
          ref.watch(stockLevelsProvider).value ?? const <StockLevel>[];
      return valueByCategory(products: products, levels: levels);
    });

/// The window a price history is read over.
///
/// Its own notifier, for the same reason the stock ledger has one: opening a
/// price page must not move the comparison on Reports. It defaults to the
/// month, because prices move less often than stock does.
class PricePeriodChoice extends Notifier<ReportPeriod> {
  @override
  ReportPeriod build() => ReportPeriod.month;

  void choose(ReportPeriod period) => state = period;
}

final NotifierProvider<PricePeriodChoice, ReportPeriod> pricePeriodProvider =
    NotifierProvider<PricePeriodChoice, ReportPeriod>(PricePeriodChoice.new);

final FutureProvider<List<PriceChange>> priceChangesProvider =
    FutureProvider<List<PriceChange>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <PriceChange>[];
      final ({DateTime since, DateTime until}) range = ref
          .watch(pricePeriodProvider)
          .range;
      return ref
          .watch(tenancyRepositoryProvider)
          .priceChanges(
            businessId: businessId,
            since: range.since,
            until: range.until,
          );
    });

/// Recent sales by the signed-in person, for the dashboard.
final FutureProvider<List<Map<String, dynamic>>> mySalesProvider =
    FutureProvider<List<Map<String, dynamic>>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <Map<String, dynamic>>[];
      return ref.watch(tenancyRepositoryProvider).mySales(businessId);
    });

/// The ledger's own period. Deliberately separate from the reports period:
/// looking at a day of movements must not move the comparison the reports page
/// is showing.
class LedgerPeriodChoice extends Notifier<ReportPeriod> {
  @override
  ReportPeriod build() => ReportPeriod.week;

  void choose(ReportPeriod period) => state = period;
}

final NotifierProvider<LedgerPeriodChoice, ReportPeriod> ledgerPeriodProvider =
    NotifierProvider<LedgerPeriodChoice, ReportPeriod>(LedgerPeriodChoice.new);

/// Every stock movement in the chosen window, newest first.
final FutureProvider<List<StockLedgerEntry>> stockLedgerProvider =
    FutureProvider<List<StockLedgerEntry>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <StockLedgerEntry>[];
      final ({DateTime since, DateTime until}) range = ref
          .watch(ledgerPeriodProvider)
          .range;
      return ref
          .watch(tenancyRepositoryProvider)
          .stockLedger(
            businessId: businessId,
            since: range.since,
            until: range.until,
          );
    });

/// The purchase list the business needs, built from the catalogue and the
/// stock totals the inventory screen already reads.
final FutureProvider<RestockPlan> restockPlanProvider =
    FutureProvider<RestockPlan>((Ref ref) async {
      final List<Product> products = await ref.watch(productsProvider.future);
      final List<StockLevel> levels = await ref.watch(
        stockLevelsProvider.future,
      );
      final Map<String, double> totals = <String, double>{};
      for (final StockLevel level in levels) {
        totals[level.productId] = (totals[level.productId] ?? 0) + level.qty;
      }
      return planRestock(products: products, onHand: totals);
    });

/// The bill history's own period, separate from the ledger and the reports so
/// opening one page never moves another.
class BillPeriodChoice extends Notifier<ReportPeriod> {
  @override
  ReportPeriod build() => ReportPeriod.week;

  void choose(ReportPeriod period) => state = period;
}

final NotifierProvider<BillPeriodChoice, ReportPeriod> billPeriodProvider =
    NotifierProvider<BillPeriodChoice, ReportPeriod>(BillPeriodChoice.new);

/// Sales in the chosen window, newest first, as the database allows.
final FutureProvider<List<BillSummary>> billHistoryProvider =
    FutureProvider<List<BillSummary>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <BillSummary>[];
      final ({DateTime since, DateTime until}) range = ref
          .watch(billPeriodProvider)
          .range;
      return ref
          .watch(tenancyRepositoryProvider)
          .billHistory(
            businessId: businessId,
            since: range.since,
            until: range.until,
          );
    });

/// One sale with its lines, keyed by sale id.
final billProvider = FutureProvider.family<Bill, String>((
  Ref ref,
  String saleId,
) async {
  return ref.watch(tenancyRepositoryProvider).bill(saleId);
});

// --- finance: customers, payables and expenses -------------------------------
//
// All of these are scoped to [businessIdProvider] and cleared by
// [refreshBusiness]. Writes (recording a credit sale, taking a customer
// payment, recording a purchase or payment, creating or deciding an expense)
// should call `refreshBusiness(ref)` after they succeed.

/// Every customer with what they still owe.
final FutureProvider<List<Customer>> customersProvider =
    FutureProvider<List<Customer>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <Customer>[];
      return ref.watch(tenancyRepositoryProvider).customers(businessId);
    });

/// One customer's bills, keyed by customer id.
final customerBillsProvider = FutureProvider.family<List<CustomerBill>, String>(
  (Ref ref, String customerId) async {
    if (ref.watch(businessIdProvider) == null) {
      return const <CustomerBill>[];
    }
    return ref.watch(tenancyRepositoryProvider).customerBills(customerId);
  },
);

/// Total money customers still owe the business.
final Provider<int> outstandingReceivablesProvider = Provider<int>((Ref ref) {
  final List<Customer> customers =
      ref.watch(customersProvider).value ?? const <Customer>[];
  return customers.fold<int>(
    0,
    (int sum, Customer customer) => sum + customer.outstandingPaise,
  );
});

/// Every supplier with the balance due to them, named to match the view.
final FutureProvider<List<SupplierBalance>> supplierBalancesProvider =
    FutureProvider<List<SupplierBalance>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <SupplierBalance>[];
      return ref.watch(tenancyRepositoryProvider).suppliers(businessId);
    });

/// Purchase invoices with the balance still due, newest first.
final FutureProvider<List<PurchaseBalance>> purchaseBalancesProvider =
    FutureProvider<List<PurchaseBalance>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <PurchaseBalance>[];
      return ref.watch(tenancyRepositoryProvider).purchaseBalances(businessId);
    });

/// Total money the business still owes suppliers.
final Provider<int> payablesTotalProvider = Provider<int>((Ref ref) {
  final List<SupplierBalance> suppliers =
      ref.watch(supplierBalancesProvider).value ?? const <SupplierBalance>[];
  return suppliers.fold<int>(
    0,
    (int sum, SupplierBalance supplier) => sum + supplier.outstandingPaise,
  );
});

/// Expenses in the business, newest first.
final FutureProvider<List<Expense>> expensesProvider =
    FutureProvider<List<Expense>>((Ref ref) async {
      final String? businessId = ref.watch(businessIdProvider);
      if (businessId == null) return const <Expense>[];
      return ref.watch(tenancyRepositoryProvider).expenses(businessId);
    });

/// How many expenses are waiting for an owner's decision.
final Provider<int> pendingExpensesProvider = Provider<int>((Ref ref) {
  final List<Expense> expenses =
      ref.watch(expensesProvider).value ?? const <Expense>[];
  return expenses
      .where((Expense expense) => expense.status == ExpenseStatus.pending)
      .length;
});

// --- developer ---------------------------------------------------------------

final FutureProvider<bool> amIPlatformAdminProvider = FutureProvider<bool>((
  Ref ref,
) async {
  final Session? session = ref.watch(sessionProvider).value;
  if (session == null) return false;
  return ref.watch(tenancyRepositoryProvider).amIPlatformAdmin();
});

final FutureProvider<List<BusinessDirectoryEntry>> developerDirectoryProvider =
    FutureProvider<List<BusinessDirectoryEntry>>((Ref ref) async {
      // Await the answer instead of reading the last one: while an account is
      // being switched the answer is still loading, and a non-developer's new
      // token must not be used with the previous account's "yes".
      if (!await ref.watch(amIPlatformAdminProvider.future)) {
        return const <BusinessDirectoryEntry>[];
      }
      return ref.watch(tenancyRepositoryProvider).developerDirectory();
    });

final FutureProvider<List<LeaveRequest>> developerLeaveQueueProvider =
    FutureProvider<List<LeaveRequest>>((Ref ref) async {
      if (!await ref.watch(amIPlatformAdminProvider.future)) {
        return const <LeaveRequest>[];
      }
      return ref.watch(tenancyRepositoryProvider).developerLeaveQueue();
    });

/// Reloads every business-scoped read. Called after a write, so the screens
/// show what the database now holds instead of an optimistic guess.
void refreshBusiness(WidgetRef ref) {
  ref.invalidate(myJoinRequestsProvider);
  ref.invalidate(dashboardProvider);
  ref.invalidate(outletsProvider);
  ref.invalidate(teamProvider);
  ref.invalidate(productsProvider);
  ref.invalidate(stockLevelsProvider);
  ref.invalidate(stockMovementsProvider);
  ref.invalidate(joinRequestsProvider);
  ref.invalidate(changeRequestsProvider);
  ref.invalidate(myChangeRequestsProvider);
  ref.invalidate(businessKeysProvider);
  ref.invalidate(outletComparisonProvider);
  ref.invalidate(movementSummaryProvider);
  ref.invalidate(lastSoldProvider);
  ref.invalidate(deadStockProvider);
  ref.invalidate(priceChangesProvider);
  ref.invalidate(mySalesProvider);
  ref.invalidate(billHistoryProvider);
  ref.invalidate(billProvider);
  ref.invalidate(customersProvider);
  ref.invalidate(customerBillsProvider);
  ref.invalidate(supplierBalancesProvider);
  ref.invalidate(purchaseBalancesProvider);
  ref.invalidate(expensesProvider);
}

/// One read a page shows. Re-run after a pull-to-refresh so the loader stays
/// open until the rows on screen have actually been replaced.
typedef PageRead = Future<Object?> Function();

/// Pull-to-refresh: invalidate the business reads, then wait for the ones this
/// page actually shows.
///
/// Waiting matters more than it looks: the pull loader keeps the page held
/// open for exactly as long as this future runs. Resolving immediately would
/// close the gap before the new rows arrive; waiting on every provider would
/// hold the page open for screens the person cannot see. A failure is swallowed
/// here because the page already renders it through its own `AsyncValue`;
/// throwing would leave the loader without a future to settle on.
Future<void> reloadBusiness(WidgetRef ref, List<PageRead> page) async {
  refreshBusiness(ref);
  try {
    await Future.wait(page.map((PageRead read) => read()));
  } on Object {
    // The page shows the failure in place.
  }
}
