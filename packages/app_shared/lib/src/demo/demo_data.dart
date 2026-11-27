import 'package:flutter/widgets.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

/// Static, made-up data for the dashboard demo.
///
/// Everything here is presentation-only: no network, no persistence. When the
/// Supabase schema lands, these records are replaced by rows and the widgets
/// keep their shape.

// --- formatting -------------------------------------------------------------

final NumberFormat _inr = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

String money(num value) => _inr.format(value);

/// Indian short form: 1,11,00,000 -> ₹1.11Cr, 4,87,235 -> ₹4.9L.
String compactMoney(num value) {
  if (value >= 10000000) return '₹${(value / 10000000).toStringAsFixed(2)}Cr';
  if (value >= 100000) return '₹${(value / 100000).toStringAsFixed(1)}L';
  if (value >= 1000) return '₹${(value / 1000).toStringAsFixed(0)}k';
  return money(value);
}

// --- metrics ----------------------------------------------------------------

class Kpi {
  const Kpi({
    required this.label,
    required this.value,
    required this.delta,
    required this.hint,
    required this.icon,
    this.alert = false,
  });

  final String label;
  final String value;
  final String delta;
  final String hint;
  final IconData icon;
  final bool alert;
}

const List<Kpi> kpis = <Kpi>[
  Kpi(
    label: 'Stock value',
    value: '₹48.7L',
    delta: '+8.2%',
    hint: '1,248 SKUs',
    icon: LucideIcons.circleDollarSign,
  ),
  Kpi(
    label: 'Profit after sales',
    value: '₹6.84L',
    delta: '+12.4%',
    hint: 'Net of returns',
    icon: LucideIcons.trendingUp,
  ),
  Kpi(
    label: 'Units sold',
    value: '1,284',
    delta: '+5.1%',
    hint: '30 days',
    icon: LucideIcons.shoppingCart,
  ),
  Kpi(
    label: 'Low stock items',
    value: '14',
    delta: '+3',
    hint: '6 out of stock',
    icon: LucideIcons.triangleAlert,
    alert: true,
  ),
];

// --- sales trend ------------------------------------------------------------

class SalesPoint {
  const SalesPoint(this.label, this.value);

  final String label;
  final num value;
}

const int _lakh = 100000;

/// Twelve weeks of revenue, ending 23 Nov.
const List<SalesPoint> salesTrend = <SalesPoint>[
  SalesPoint('7 Sep', 6.2 * _lakh),
  SalesPoint('14 Sep', 7.1 * _lakh),
  SalesPoint('21 Sep', 6.8 * _lakh),
  SalesPoint('28 Sep', 8.4 * _lakh),
  SalesPoint('5 Oct', 7.9 * _lakh),
  SalesPoint('12 Oct', 9.2 * _lakh),
  SalesPoint('19 Oct', 8.6 * _lakh),
  SalesPoint('26 Oct', 10.1 * _lakh),
  SalesPoint('2 Nov', 9.4 * _lakh),
  SalesPoint('9 Nov', 11.2 * _lakh),
  SalesPoint('16 Nov', 10.6 * _lakh),
  SalesPoint('23 Nov', 11.8 * _lakh),
];

// --- categories -------------------------------------------------------------

class CategoryStock {
  const CategoryStock(this.name, this.value, this.share);

  final String name;
  final num value;
  final double share;
}

const List<CategoryStock> categories = <CategoryStock>[
  CategoryStock('Electronics', 2044000, 0.42),
  CategoryStock('Apparel', 1267000, 0.26),
  CategoryStock('Home & kitchen', 779000, 0.16),
  CategoryStock('Sports', 487000, 0.10),
  CategoryStock('Other', 292000, 0.06),
];

// --- activity ---------------------------------------------------------------

class ActivityEntry {
  const ActivityEntry({
    required this.title,
    required this.detail,
    required this.trailing,
    required this.time,
    this.inbound = false,
  });

  final String title;
  final String detail;
  final String trailing;
  final String time;
  final bool inbound;
}

const List<ActivityEntry> recentlySold = <ActivityEntry>[
  ActivityEntry(
    title: 'Aurora Wireless Earbuds',
    detail: 'EL-1042 · 3 units',
    trailing: '₹4,497',
    time: '2 min ago',
  ),
  ActivityEntry(
    title: 'Nimbus Running Shoes',
    detail: 'AP-2288 · 1 unit',
    trailing: '₹3,299',
    time: '18 min ago',
  ),
  ActivityEntry(
    title: 'Vertex 65% Keyboard',
    detail: 'EL-3390 · 2 units',
    trailing: '₹11,998',
    time: '42 min ago',
  ),
  ActivityEntry(
    title: 'Terra Ceramic Mug Set',
    detail: 'HK-5510 · 6 units',
    trailing: '₹2,394',
    time: '1 hr ago',
  ),
  ActivityEntry(
    title: 'Pulse Smart Watch',
    detail: 'EL-7712 · 1 unit',
    trailing: '₹8,999',
    time: '2 hr ago',
  ),
];

const List<ActivityEntry> recentlyStocked = <ActivityEntry>[
  ActivityEntry(
    title: 'Nimbus Office Chair',
    detail: 'GR-2201 · +18 units',
    trailing: '+18',
    time: '10 min ago',
    inbound: true,
  ),
  ActivityEntry(
    title: 'Solstice Desk Lamp',
    detail: 'HK-1180 · +40 units',
    trailing: '+40',
    time: '35 min ago',
    inbound: true,
  ),
  ActivityEntry(
    title: 'Aurora Wireless Earbuds',
    detail: 'EL-1042 · +60 units',
    trailing: '+60',
    time: '1 hr ago',
    inbound: true,
  ),
  ActivityEntry(
    title: 'Kinetic Yoga Mat',
    detail: 'SP-4402 · +25 units',
    trailing: '+25',
    time: '2 hr ago',
    inbound: true,
  ),
  ActivityEntry(
    title: 'Terra Ceramic Mug Set',
    detail: 'HK-5510 · +48 units',
    trailing: '+48',
    time: '3 hr ago',
    inbound: true,
  ),
];

// --- restocking -------------------------------------------------------------

class RestockItem {
  const RestockItem(this.name, this.sku, this.left, this.reorderAt);

  final String name;
  final String sku;
  final int left;
  final int reorderAt;

  bool get outOfStock => left == 0;
}

const List<RestockItem> needsRestocking = <RestockItem>[
  RestockItem('Basalt 65% Keyboard', 'EL-3392', 0, 12),
  RestockItem('Solstice Desk Lamp', 'HK-1180', 3, 20),
  RestockItem('Halo Yoga Block', 'SP-4415', 5, 15),
  RestockItem('Nimbus Trail Jacket', 'AP-2290', 7, 18),
  RestockItem('Vertex Monitor Stand', 'EL-8820', 9, 25),
];
