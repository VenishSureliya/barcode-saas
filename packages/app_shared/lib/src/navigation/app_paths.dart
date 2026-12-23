import '../widgets/shell/nav_destination.dart';

/// The address of every page inside the signed-in business.
///
/// One list, so a link on the dashboard and a tab in the rail cannot disagree
/// about where a page lives. The paths read like the page, which is what a
/// browser address is for: `/inventory/product/<id>` is a product, and
/// `/inventory/new` is the form that makes one.
abstract final class AppPath {
  static const String dashboard = '/dashboard';
  static const String sales = '/sales';
  static const String cart = '/sales/cart';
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
  static const String team = '/team';
  static const String outlets = '/outlets';

  /// The root address of each tab, which is what a tab tap goes to.
  static const Map<NavSection, String> roots = <NavSection, String>{
    NavSection.dashboard: dashboard,
    NavSection.sales: sales,
    NavSection.inventory: inventory,
    NavSection.reports: reports,
    NavSection.team: team,
    NavSection.outlets: outlets,
  };

  /// The page one step above [path].
  ///
  /// A page is an address, so going back is going to the address above it:
  /// the product behind a product's edit form, the catalogue behind a product.
  /// A tab root goes to the dashboard, which is the page every tab returns to.
  ///
  /// A page that was opened from somewhere else passes that address along as
  /// the route's `extra`, and [backTarget] prefers it. This map is the answer
  /// when there is no such hint — after a refresh, a shared link, or a browser
  /// Back.
  static String parentOf(String path) {
    if (path == dashboard) return dashboard;
    if (path == salesHistory || path == cart) return sales;
    if (path.startsWith('$sales/bill/')) return salesHistory;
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
    if (path == sales) return 'Sales';
    if (path == cart) return 'Cart';
    if (path == salesHistory) return 'Sales history';
    if (path.startsWith('$sales/bill/')) return 'Bill';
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
    if (path == team) return 'Team';
    if (path == outlets) return 'Outlets';
    return 'GStock';
  }

  /// The tab a page belongs to, so the rail stays lit while a detail page is
  /// open: a product is still Inventory, a bill is still Sales.
  ///
  /// A page with no tab of its own (the restock plan) keeps the tab it was
  /// opened from lit rather than leaving the rail blank.
  static NavSection sectionOf(String path) {
    if (_under(path, dashboard) || _under(path, restock)) {
      return NavSection.dashboard;
    }
    if (_under(path, sales)) return NavSection.sales;
    if (_under(path, inventory)) return NavSection.inventory;
    if (_under(path, reports)) return NavSection.reports;
    if (_under(path, team)) return NavSection.team;
    if (_under(path, outlets)) return NavSection.outlets;
    return NavSection.dashboard;
  }

  /// `/inventory` and `/inventory/anything`, but not `/inventory-x`.
  static bool _under(String path, String root) =>
      path == root || path.startsWith('$root/');
}
