/// Shared domain logic for every app target.
///
/// This package is intentionally free of Flutter imports so the same models
/// and services can later be reused by a Dart backend, CLI tools or tests.
library;

export 'src/config/app_config.dart';
export 'src/format/money.dart';
export 'src/models/scan_event.dart';
export 'src/services/keyboard_wedge_parser.dart';
export 'src/services/scan_service.dart';
export 'src/tenancy/barcodes.dart';
export 'src/tenancy/bills.dart';
export 'src/tenancy/catalogue.dart';
export 'src/tenancy/client_request.dart';
export 'src/tenancy/entities.dart';
export 'src/tenancy/finance.dart';
export 'src/tenancy/import.dart';
export 'src/tenancy/invariants.dart';
export 'src/tenancy/labels.dart';
export 'src/tenancy/ledger.dart';
export 'src/tenancy/permissions.dart';
export 'src/tenancy/pricing.dart';
export 'src/tenancy/product_pricing.dart';
export 'src/tenancy/reports.dart';
export 'src/tenancy/requests.dart';
export 'src/tenancy/restock.dart';
export 'src/tenancy/role.dart';
export 'src/update/update_downloader.dart';
export 'src/update/update_manifest.dart';
