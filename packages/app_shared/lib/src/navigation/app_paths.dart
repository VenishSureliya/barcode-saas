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

  /// People, outlets, keys and approval queues, owned by the owner.
  static const String manage = '/manage';

  /// The root address of each tab, which is what a tab tap goes to.
  static const Map<NavSection, String> roots = <NavSection, String>{
    NavSection.dashboard: dashboard,
    NavSection.inventory: inventory,
    NavSection.reports: reports,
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
    if (path == dashboard) return dashboard;
    if (path == cart || path == account || path == manage) return dashboard;
    if (path == salesHistory) return reports;
    if (path.startsWith('/sales/bill/')) return salesHistory;
    if (path == newProduct ||
        path == catalogueImport ||
        path == labels ||
        path == prices ||
        path == stockLedger) {
      return inventory;
    }
    if (path.startsWith('$inventory/product/')) {
      final String rest = path.substring('$inventory/product/'.length);
      final int slash = rest.indexOf('/');
      if (slash < 0) return inventory;
      return product(rest.substring(0, slash));
    }
    if (path == restock) return dashboard;
    if (roots.containsValue(path)) return dashboard;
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
    if (path == dashboard) return 'Dashboard';
    if (path == restock) return 'Restock plan';
    if (path == cart) return 'Cart';
    if (path == account) return 'Account';
    if (path == salesHistory) return 'Sales history';
    if (path.startsWith('/sales/bill/')) return 'Bill';
    if (path == inventory) return 'Inventory';
    if (path == newProduct) return 'Add a product';
    if (path == catalogueImport) return 'Import catalogue';
    if (path == labels) return 'Barcode labels';
    if (path == prices) return 'Price changes';
    if (path == stockLedger) return 'Stock ledger';
    if (path.startsWith('$inventory/product/')) {
      if (path.endsWith('/edit')) return 'Edit product';
      if (path.endsWith('/stock')) return 'Stock';
      return 'Product';
    }
    if (path == reports) return 'Reports';
    if (path == manage) return 'Manage';
    return 'GStock';
  }

  /// The tab a page belongs to, so the rail stays lit while a detail page is
  /// open: a product is still Inventory, a stock ledger is still Reports.
  ///
  /// Pages reached from the frame controls rather than a tab - Cart, Account,
  /// Sales history and a Bill - return null so no wrong tab is highlighted.
  static NavSection? sectionOf(String path) {
    if (_under(path, dashboard) || _under(path, restock)) {
      return NavSection.dashboard;
    }
    if (_under(path, inventory)) return NavSection.inventory;
    if (_under(path, reports)) return NavSection.reports;
    if (_under(path, manage)) return NavSection.manage;
    return null;
  }

  /// `/inventory` and `/inventory/anything`, but not `/inventory-x`.
  static bool _under(String path, String root) =>
      path == root || path.startsWith('$root/');
}
