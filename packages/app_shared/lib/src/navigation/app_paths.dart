import '../widgets/shell/nav_destination.dart';

/// The address of every page inside the signed-in business.
///
/// One list, so a link on the dashboard and a tab in the rail cannot disagree
/// about where a page lives. The paths read like the page, which is what a
/// browser address is for: `/inventory/product/<id>` is a product, and
/// `/inventory/new` is the form that makes one.
abstract final class AppPath {
  static const String dashboard = '/dashboard';

  /// The single sell-and-checkout page. Product search on it adds to the same
  /// cart that the checkout below it reads.
  static const String cart = '/cart';

  /// Accounts, appearance and app updates.
  static const String account = '/account';

  /// The complete sales record, reached from Reports.
  static const String salesHistory = '/sales/history';
  static String bill(String saleId) => '/sales/bill/$saleId';

  static const String inventory = '/inventory';
  static const String newProduct = '/inventory/new';
  static String product(String productId) => '/inventory/product/$productId';
  static String editProduct(String productId) =>
      '/inventory/product/$productId/edit';
  static String productStock(String productId) =>
      '/inventory/product/$productId/stock';
  static const String catalogueImport = '/inventory/import';
  static const String labels = '/inventory/labels';
  static const String prices = '/inventory/prices';
  static const String stockLedger = '/inventory/ledger';

  static const String restock = '/restock';
  static const String reports = '/reports';

  /// Finance: customer udhaar, supplier bills, shop expenses and reports. It is
  /// the Money destination at the top level, so opening it keeps that tab lit
  /// and Back returns to Money after a refresh or shared link.
  static const String finance = '/finance';

  /// The full-page form for a new shop expense.
  static const String newExpense = '/finance/expenses/new';

  /// A Finance section opened directly, e.g. `/finance?tab=udhaar`.
  static String financeTab(String tab) => '$finance?tab=$tab';

  /// One customer's khata: their bills and what they still owe.
  static String customerKhata(String customerId) =>
      '$finance/udhaar/$customerId';

  /// People, outlets, keys and approval queues, owned by the owner.
  static const String manage = '/manage';

  /// The root address of each tab, which is what a tab tap goes to.
  static const Map<NavSection, String> roots = <NavSection, String>{
    NavSection.dashboard: dashboard,
    NavSection.inventory: inventory,
    NavSection.reports: finance,
    NavSection.manage: manage,
  };

  /// The page one step above [path].
  ///
  /// A page is an address, so going back is going to the address above it: the
  /// product behind a product's edit form, the catalogue behind a product.
  /// A tab root goes to the dashboard, which is the page every tab returns to.
  ///
  /// A page that was opened from somewhere else passes that address along as
  /// the route's `extra`, and [backTarget] prefers it. This map is the answer
  /// when there is no such hint - after a refresh, a shared link, or a browser
  /// Back.
  static String parentOf(String path) {
    final String clean = _withoutQuery(path);
    if (clean == dashboard) return dashboard;
    if (clean == cart || clean == account || clean == manage) return dashboard;
    if (clean == salesHistory) return reports;
    if (clean.startsWith('/sales/bill/')) return salesHistory;
    if (clean == finance) return dashboard;
    if (clean == reports) return finance;
    if (clean == newExpense) return financeTab('expenses');
    if (clean.startsWith('$finance/udhaar/')) return financeTab('udhaar');
    if (clean.startsWith('$finance/')) return finance;
    if (clean == newProduct ||
        clean == catalogueImport ||
        clean == labels ||
        clean == prices ||
        clean == stockLedger) {
      return inventory;
    }
    if (clean.startsWith('$inventory/product/')) {
      final String rest = clean.substring('$inventory/product/'.length);
      final int slash = rest.indexOf('/');
      if (slash < 0) return inventory;
      return product(rest.substring(0, slash));
    }
    if (clean == restock) return dashboard;
    if (roots.containsValue(clean)) return dashboard;
    return dashboard;
  }

  /// Where a page's back control goes, given the address and the optional hint
  /// its opener left behind.
  static String backTarget(String path, Object? hint) =>
      hint is String && hint.startsWith('/') ? hint : parentOf(path);

  /// The page's own name, which the top bar carries.
  ///
  /// A page no longer spends its first hundred pixels announcing itself, so the
  /// name has to live somewhere constant: the bar that never scrolls away. A
  /// detail page names itself with its kind ("Product", "Bill") rather than its
  /// record, because the record is on the page.
  static String titleOf(String path) {
    final String clean = _withoutQuery(path);
    if (clean == dashboard) return 'Dashboard';
    if (clean == restock) return 'Restock plan';
    if (clean == cart) return 'Cart';
    if (clean == account) return 'Account';
    if (clean == salesHistory) return 'Sales history';
    if (clean.startsWith('/sales/bill/')) return 'Bill';
    if (clean == inventory) return 'Inventory';
    if (clean == newProduct) return 'Add a product';
    if (clean == catalogueImport) return 'Import catalogue';
    if (clean == labels) return 'Barcode labels';
    if (clean == prices) return 'Price changes';
    if (clean == stockLedger) return 'Stock ledger';
    if (clean.startsWith('$inventory/product/')) {
      if (clean.endsWith('/edit')) return 'Edit product';
      if (clean.endsWith('/stock')) return 'Stock';
      return 'Product';
    }
    if (clean == reports) return 'Reports';
    if (clean == finance) return 'Money';
    if (clean == newExpense) return 'Add expense';
    if (clean.startsWith('$finance/udhaar/')) return 'Khata';
    if (clean.startsWith('$finance/')) return 'Money';
    if (clean == manage) return 'Manage';
    return 'GStock';
  }

  /// The tab a page belongs to, so the rail stays lit while a detail page is
  /// open: a product is still Inventory, and Money, Reports and every Finance
  /// page stay under the Money destination.
  ///
  /// Pages reached from the frame controls rather than a tab - Cart, Account,
  /// Sales history and a Bill - return null so no wrong tab is highlighted.
  static NavSection? sectionOf(String path) {
    final String clean = _withoutQuery(path);
    if (_under(clean, dashboard) || _under(clean, restock)) {
      return NavSection.dashboard;
    }
    if (_under(clean, inventory)) return NavSection.inventory;
    if (_under(clean, reports) || _under(clean, finance)) {
      return NavSection.reports;
    }
    if (_under(clean, manage)) return NavSection.manage;
    return null;
  }

  /// `/inventory` and `/inventory/anything`, but not `/inventory-x`.
  static bool _under(String path, String root) =>
      path == root || path.startsWith('$root/');

  /// A path without its `?tab=...` query, so an address and its query name the
  /// same page.
  static String _withoutQuery(String path) {
    final int query = path.indexOf('?');
    return query < 0 ? path : path.substring(0, query);
  }
}
