/// Reading a catalogue out of a spreadsheet.
///
/// Onboarding a shop means typing a few hundred products, which nobody does by
/// hand twice. The file is parsed and planned here, before anything is sent:
/// the screen shows exactly what will be created, updated or refused, and only
/// then does one call write it. A half-applied import is not a state this code
/// can produce.
library;

import 'entities.dart';
import 'product_pricing.dart';

/// The columns a useful file has. Printed in the import screen and used as the
/// "copy this shape" hint, so the two cannot drift.
const String catalogueCsvTemplate =
    'name,unit,barcode,category,cost,price,reorder,opening_qty,outlet\n';

/// One record of a CSV file, with its header names already normalised.
class CsvRow {
  const CsvRow({required this.line, required this.values});

  /// The line in the file, counting the header as 1.
  final int line;
  final Map<String, String> values;

  String? value(String key) {
    final String? raw = values[key];
    if (raw == null) return null;
    final String trimmed = raw.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// A parsed file: its headers and its records.
class CsvSheet {
  const CsvSheet({required this.headers, required this.rows});

  final List<String> headers;
  final List<CsvRow> rows;
}

/// Reads RFC-4180-style CSV: quoted fields, doubled quotes, commas and line
/// breaks inside quotes, CRLF or LF, and a UTF-8 BOM.
///
/// A malformed file is refused with a [FormatException] rather than guessed at.
CsvSheet parseCsv(String source) {
  final String text = source.startsWith('\uFEFF')
      ? source.substring(1)
      : source;
  final List<List<String>> records = <List<String>>[];
  List<String> cells = <String>[];
  final StringBuffer cell = StringBuffer();
  bool quoted = false;

  void endCell() {
    cells.add(cell.toString().trim());
    cell.clear();
  }

  void endRecord() {
    endCell();
    // A blank line is not a record.
    if (cells.any((String value) => value.isNotEmpty)) {
      records.add(List<String>.of(cells));
    }
    cells = <String>[];
  }

  for (int i = 0; i < text.length; i++) {
    final String ch = text[i];
    if (quoted) {
      if (ch == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          cell.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        cell.write(ch);
      }
      continue;
    }
    if (ch == '"') {
      quoted = true;
    } else if (ch == ',') {
      endCell();
    } else if (ch == '\n') {
      endRecord();
    } else if (ch != '\r') {
      cell.write(ch);
    }
  }

  if (quoted) {
    throw const FormatException('A quoted value is never closed.');
  }
  if (cell.isNotEmpty || cells.isNotEmpty) endRecord();
  if (records.isEmpty) {
    throw const FormatException('The file is empty.');
  }

  final List<String> headers = <String>[
    for (final String header in records.first) _normaliseHeader(header),
  ];
  if (headers.toSet().length != headers.length) {
    throw const FormatException('Two columns have the same name.');
  }
  if (!headers.any(_nameKeys.contains)) {
    throw const FormatException('The file needs a name column.');
  }

  return CsvSheet(
    headers: headers,
    rows: <CsvRow>[
      for (int i = 1; i < records.length; i++)
        CsvRow(
          line: i + 1,
          values: <String, String>{
            for (int c = 0; c < headers.length; c++)
              if (headers[c].isNotEmpty && c < records[i].length)
                headers[c]: records[i][c],
          },
        ),
    ],
  );
}

String _normaliseHeader(String raw) => raw
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[\s\-]+'), '_')
    .replaceAll(RegExp(r'[^a-z0-9_]'), '');

const List<String> _nameKeys = <String>[
  'name',
  'product',
  'product_name',
  'item',
];

/// What an import will do to one row.
enum ImportAction {
  create,
  update,

  /// Already identical; shown so the count adds up, but never written.
  unchanged,
}

/// One product the file describes, matched against the catalogue.
class ImportLine {
  const ImportLine({
    required this.line,
    required this.existing,
    required this.name,
    required this.unit,
    required this.barcode,
    required this.category,
    required this.costPaise,
    required this.pricePaise,
    required this.pricing,
    required this.reorderPoint,
    required this.openingQty,
    required this.outletId,
    required this.action,
  });

  final int line;
  final Product? existing;
  final String name;
  final String unit;
  final String? barcode;
  final String? category;
  final int costPaise;
  final int pricePaise;
  final PricingConfig pricing;
  final double reorderPoint;
  final double openingQty;
  final String? outletId;
  final ImportAction action;

  bool get isNew => existing == null;

  /// The row the database function receives. An update carries the id; a new
  /// product carries the outlet and quantity for its opening movement.
  Map<String, Object?> toRow() => <String, Object?>{
    if (existing case final Product product) 'product_id': product.id,
    'name': name,
    'unit': unit,
    'barcode': barcode,
    'category': category,
    'cost_paise': costPaise,
    'price_paise': pricePaise,
    ...pricing.toRow(),
    'reorder_point': reorderPoint,
    'opening_qty': openingQty,
    if (outletId case final String id) 'outlet_id': id,
  };
}

/// A row the import cannot use, with the line that needs fixing.
class ImportProblem {
  const ImportProblem({required this.line, required this.message});

  final int line;
  final String message;
}

/// Everything the file would change, before anything is written.
class ImportPlan {
  const ImportPlan({required this.lines, required this.problems});

  final List<ImportLine> lines;
  final List<ImportProblem> problems;

  int get creates => lines
      .where((ImportLine line) => line.action == ImportAction.create)
      .length;

  int get updates => lines
      .where((ImportLine line) => line.action == ImportAction.update)
      .length;

  int get unchanged => lines
      .where((ImportLine line) => line.action == ImportAction.unchanged)
      .length;

  int get stockMoves => lines
      .where((ImportLine line) => line.isNew && line.openingQty > 0)
      .length;

  double get openingUnits => lines
      .where((ImportLine line) => line.isNew)
      .fold(0, (double sum, ImportLine line) => sum + line.openingQty);

  bool get canApply => problems.isEmpty && (creates + updates) > 0;

  List<Map<String, Object?>> get applyRows => <Map<String, Object?>>[
    for (final ImportLine line in lines)
      if (line.action != ImportAction.unchanged) line.toRow(),
  ];
}

/// Builds the plan: match, validate, and say what would happen.
///
/// A product is matched by barcode first, because that is the identity a
/// supplier prints on the box, then by name ignoring case and extra spaces.
/// Inactive products match too, so the file updates the existing row instead of
/// creating a duplicate beside it; it does not reactivate them, because
/// deactivation was a deliberate act.
ImportPlan planImport({
  required CsvSheet sheet,
  required List<Product> products,
  required List<Outlet> outlets,
  String? defaultOutletId,
}) {
  final Map<String, Product> byBarcode = <String, Product>{};
  final Map<String, Product> byName = <String, Product>{};
  for (final Product product in products) {
    final String? barcode = _clean(product.barcode);
    if (barcode != null) byBarcode.putIfAbsent(barcode, () => product);
    byName.putIfAbsent(_nameKey(product.name), () => product);
  }

  final Map<String, int> seenBarcode = <String, int>{};
  final Map<String, int> seenName = <String, int>{};
  final List<ImportLine> lines = <ImportLine>[];
  final List<ImportProblem> problems = <ImportProblem>[];

  void problem(int line, String message) =>
      problems.add(ImportProblem(line: line, message: message));

  for (final CsvRow row in sheet.rows) {
    final String? rawName = _first(row, _nameKeys);
    if (rawName == null) {
      problem(row.line, 'This row has no product name.');
      continue;
    }
    final String name = _collapse(rawName);
    final String nameKey = _nameKey(name);

    final String? fileBarcode = _clean(
      _first(row, const <String>['barcode', 'ean']),
    );

    final int? duplicateAt = fileBarcode == null
        ? seenName[nameKey]
        : seenBarcode[fileBarcode] ?? seenName[nameKey];
    if (duplicateAt != null) {
      final String what =
          fileBarcode != null && seenBarcode.containsKey(fileBarcode)
          ? 'barcode $fileBarcode'
          : name;
      problem(row.line, '$what already appears on line $duplicateAt.');
      continue;
    }
    if (fileBarcode != null) seenBarcode[fileBarcode] = row.line;
    seenName[nameKey] = row.line;

    final Product? existing = fileBarcode == null
        ? byName[nameKey]
        : byBarcode[fileBarcode] ?? byName[nameKey];

    // A file that leaves the barcode out must not wipe the one the product
    // already carries: the barcode is how the product is found next time.
    final String? barcode = fileBarcode ?? existing?.barcode;

    try {
      final String unit =
          _first(row, const <String>['unit', 'uom']) ?? existing?.unit ?? 'pc';
      final String? category =
          _first(row, const <String>['category', 'group']) ??
          existing?.category;
      final String? pricingMethodRaw = _first(row, const <String>[
        'pricing_method',
        'method',
        'pricing',
      ]);
      final String? pricingMethodName = pricingMethodRaw == null
          ? null
          : _collapse(pricingMethodRaw).toLowerCase();
      if (pricingMethodName != null &&
          pricingMethodName != 'margin' &&
          pricingMethodName != 'discount') {
        problem(row.line, '"$pricingMethodRaw" is not margin or discount.');
        continue;
      }

      final int costPaise;
      final int pricePaise;
      final PricingConfig pricing;
      if (pricingMethodName != null) {
        final int? mrpPaise =
            _money(
              row,
              const <String>['mrp_paise'],
              const <String>['mrp'],
              'MRP',
            ) ??
            existing?.pricingConfig.mrpPaise;
        if (mrpPaise == null) {
          problem(row.line, 'A $pricingMethodName product needs an MRP.');
          continue;
        }
        final double gst =
            _number(
              _first(row, const <String>['gst_percentage', 'gst']),
              'GST',
            ) ??
            (existing == null
                ? PricingConfig.defaultGstPercentage
                : existing.pricingConfig.gstPercentage);
        final ProductPrices prices;
        if (pricingMethodName == 'margin') {
          final double margin =
              _number(
                _first(row, const <String>['margin_percentage', 'margin']),
                'margin',
              ) ??
              (existing == null
                  ? 0
                  : existing.pricingConfig.marginPercentage ?? 0);
          final int manualCost =
              _money(
                row,
                const <String>['cost_paise'],
                const <String>['cost', 'cost_price', 'buy_price'],
                'cost',
              ) ??
              existing?.costPaise ??
              0;
          pricing = PricingConfig.margin(
            mrpPaise: mrpPaise,
            gstPercentage: gst,
            marginPercentage: margin,
          );
          final String? error = pricing.validationError(
            manualPurchaseCostPaise: manualCost,
          );
          if (error != null) {
            problem(row.line, error);
            continue;
          }
          prices = calculateProductPrices(
            pricing: pricing,
            manualPurchaseCostPaise: manualCost,
          );
        } else {
          final bool existingDiscount =
              existing?.pricingConfig.method == PricingMethod.discount;
          final double selling =
              _number(
                _first(row, const <String>[
                  'selling_discount_percentage',
                  'selling_discount',
                ]),
                'selling discount',
              ) ??
              (existingDiscount
                  ? existing!.pricingConfig.sellingDiscountPercentage ?? 0
                  : 0);
          final double purchasing =
              _number(
                _first(row, const <String>[
                  'purchasing_discount_percentage',
                  'purchasing_discount',
                ]),
                'purchasing discount',
              ) ??
              (existingDiscount
                  ? existing!.pricingConfig.purchasingDiscountPercentage ?? 0
                  : 0);
          pricing = PricingConfig.discount(
            mrpPaise: mrpPaise,
            gstPercentage: gst,
            sellingDiscountPercentage: selling,
            purchasingDiscountPercentage: purchasing,
          );
          final String? error = pricing.validationError();
          if (error != null) {
            problem(row.line, error);
            continue;
          }
          prices = calculateProductPrices(
            pricing: pricing,
            manualPurchaseCostPaise: 0,
          );
        }
        costPaise = prices.purchasingPricePaise;
        pricePaise = prices.sellingPricePaise;
      } else {
        final int? rowCost = _money(
          row,
          const <String>['cost_paise'],
          const <String>['cost', 'cost_price', 'buy_price'],
          'cost',
        );
        final int? rowPrice = _money(
          row,
          const <String>['price_paise'],
          const <String>['price', 'selling_price', 'sale_price', 'mrp'],
          'price',
        );
        if (existing != null && rowCost == null && rowPrice == null) {
          // A file that only renames or reorders a product must not reset the
          // pricing method the product already has.
          pricing = existing.pricingConfig;
          costPaise = existing.costPaise;
          pricePaise = existing.pricePaise;
        } else {
          costPaise = rowCost ?? existing?.costPaise ?? 0;
          pricePaise = rowPrice ?? existing?.pricePaise ?? 0;
          if (costPaise < 0 || pricePaise < 0) {
            problem(row.line, 'Cost and price cannot be negative.');
            continue;
          }
          // Old files carry a price and a cost directly. Treating the price as
          // MRP with 0 % margin/GST reproduces them in the pricing model.
          pricing = PricingConfig.legacy(pricePaise: pricePaise);
        }
      }
      final double reorder =
          _number(
            _first(row, const <String>[
              'reorder',
              'reorder_point',
              'reorder_level',
              'min_stock',
            ]),
            'reorder point',
          ) ??
          existing?.reorderPoint ??
          0;
      final double opening =
          _number(
            _first(row, const <String>[
              'opening_qty',
              'opening_stock',
              'qty',
              'quantity',
              'stock',
            ]),
            'opening quantity',
          ) ??
          0;

      if (reorder < 0) {
        problem(row.line, 'The reorder point cannot be negative.');
        continue;
      }
      if (opening < 0) {
        problem(row.line, 'Opening stock cannot be negative.');
        continue;
      }
      if (existing != null && opening > 0) {
        problem(
          row.line,
          'Opening stock is only for a new product. Record a purchase for '
          '${existing.name} instead.',
        );
        continue;
      }

      String? outletId;
      if (existing == null && opening > 0) {
        outletId = _outletFor(row, outlets) ?? defaultOutletId;
        if (outletId == null) {
          problem(
            row.line,
            'Say which outlet this opening stock is at, or pick one above.',
          );
          continue;
        }
      }

      final ImportAction action = existing == null
          ? ImportAction.create
          : _sameAs(
              existing,
              name: name,
              unit: unit,
              barcode: barcode,
              category: category,
              costPaise: costPaise,
              pricePaise: pricePaise,
              pricing: pricing,
              reorderPoint: reorder,
            )
          ? ImportAction.unchanged
          : ImportAction.update;

      lines.add(
        ImportLine(
          line: row.line,
          existing: existing,
          name: name,
          unit: unit,
          barcode: barcode,
          category: category,
          costPaise: costPaise,
          pricePaise: pricePaise,
          pricing: pricing,
          reorderPoint: reorder,
          openingQty: opening,
          outletId: outletId,
          action: action,
        ),
      );
    } on FormatException catch (error) {
      problem(row.line, error.message);
    }
  }

  return ImportPlan(lines: lines, problems: problems);
}

/// The result of applying a plan, as the database counted it.
class ImportOutcome {
  const ImportOutcome({
    required this.created,
    required this.updated,
    required this.movements,
  });

  final int created;
  final int updated;
  final int movements;

  int get products => created + updated;
}

String? _outletFor(CsvRow row, List<Outlet> outlets) {
  final String? name = _first(row, const <String>[
    'outlet',
    'opening_outlet',
    'location',
  ]);
  if (name == null) return null;
  final String key = _collapse(name).toLowerCase();
  for (final Outlet outlet in outlets) {
    if (_collapse(outlet.name).toLowerCase() == key) return outlet.id;
  }
  throw FormatException('There is no outlet called "$name".');
}

int? _money(
  CsvRow row,
  List<String> paiseKeys,
  List<String> rupeeKeys,
  String label,
) {
  final String? paise = _first(row, paiseKeys);
  if (paise != null) {
    final double? value = _amount(paise);
    if (value == null) throw FormatException('"$paise" is not a $label.');
    return value.round();
  }
  final String? rupees = _first(row, rupeeKeys);
  if (rupees == null) return null;
  final double? value = _amount(rupees);
  if (value == null) throw FormatException('"$rupees" is not a $label.');
  return (value * 100).round();
}

double? _number(String? raw, String label) {
  if (raw == null) return null;
  final double? value = _amount(raw);
  if (value == null) throw FormatException('"$raw" is not a $label.');
  return value;
}

/// `₹1,200.50`, `1200.50` and `1200` all read as 1200.50 or 1200.
double? _amount(String raw) {
  final String cleaned = raw
      .replaceAll(RegExp(r'^rs\.?\s*', caseSensitive: false), '')
      .replaceAll('₹', '')
      .replaceAll(' ', '')
      .replaceAll(',', '')
      .replaceAll('/-', '');
  return double.tryParse(cleaned);
}

String _nameKey(String name) => _collapse(name).toLowerCase();

String _collapse(String raw) => raw.trim().replaceAll(RegExp(r'\s+'), ' ');

String? _clean(String? raw) {
  final String? value = raw?.trim();
  return value == null || value.isEmpty ? null : value;
}

String? _first(CsvRow row, List<String> keys) {
  for (final String key in keys) {
    final String? value = row.value(key);
    if (value != null) return value;
  }
  return null;
}

bool _sameAs(
  Product product, {
  required String name,
  required String unit,
  required String? barcode,
  required String? category,
  required int costPaise,
  required int pricePaise,
  required PricingConfig pricing,
  required double reorderPoint,
}) =>
    product.name == name &&
    product.unit == unit &&
    product.barcode == barcode &&
    product.category == category &&
    product.costPaise == costPaise &&
    product.pricePaise == pricePaise &&
    _samePricing(product.pricingConfig, pricing) &&
    product.reorderPoint == reorderPoint;

bool _samePricing(PricingConfig a, PricingConfig b) =>
    a.method == b.method &&
    a.mrpPaise == b.mrpPaise &&
    a.gstPercentage == b.gstPercentage &&
    a.marginPercentage == b.marginPercentage &&
    a.sellingDiscountPercentage == b.sellingDiscountPercentage &&
    a.purchasingDiscountPercentage == b.purchasingDiscountPercentage;
