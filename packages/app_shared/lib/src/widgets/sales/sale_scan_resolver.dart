import 'package:app_core/app_core.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../feedback.dart';
import '../../navigation/app_paths.dart';
import '../../tenancy/tenancy_providers.dart';
import '../ui/app_toast.dart';

/// What happened when a raw scan or lookup was checked for a bill.
enum SaleScanOutcome {
  /// The value is not a bill scan; keep the ordinary product flow.
  notSale,

  /// The bill resolved and the router moved to it.
  opened,

  /// The sale token named a bill this business does not have (or may not see).
  notFound,

  /// The lookup failed, for example because the network is down.
  failed,

  /// The same bill is already being resolved; this repeat was ignored.
  duplicate,
}

/// Reads a typed bill number or scanned code into the stored bill number.
///
/// Spaces, hyphens, lower case and an optional `GSB` prefix are accepted:
/// `261226001`, `261-226-001` and `GSB261226001` all become `261226001`.
/// Returns null when the value is not a valid bill number.
String? parseBillNumberInput(String raw) {
  String normalised = normaliseBillNoInput(raw);
  if (normalised.startsWith('GSB')) {
    normalised = normalised.substring(3);
  }
  return RegExp(r'^\d{9,}$').hasMatch(normalised) ? normalised : null;
}

/// Opens the bill encoded by a `GSB...` sale barcode, once per lookup.
///
/// Both the bottom-bar camera scan and the shell's hardware/camera scan
/// stream use this resolver, so a sale token is recognised the same way from
/// any screen and can never leak into the product scan queue. Product barcodes
/// return [SaleScanOutcome.notSale] and the caller keeps doing what it did
/// before.
class SaleScanResolver {
  final Set<String> _inFlight = <String>{};

  /// Whether [raw] names a bill whose lookup is still running.
  bool isResolving(String raw) {
    final String? billNo = parseSaleScanToken(raw);
    return billNo != null && _inFlight.contains(billNo);
  }

  Future<SaleScanOutcome> open(
    BuildContext context,
    WidgetRef ref, {
    required String raw,
    required String origin,
    bool announce = true,
  }) async {
    final String? billNo = parseSaleScanToken(raw);
    if (billNo == null) return SaleScanOutcome.notSale;
    if (!_inFlight.add(billNo)) return SaleScanOutcome.duplicate;

    try {
      String? businessId = ref.read(businessIdProvider);
      if (businessId == null) {
        final session = await ref.read(sessionProvider.future);
        if (!context.mounted) return SaleScanOutcome.failed;
        businessId = session
            ?.memberOf(ref.read(selectedBusinessProvider))
            ?.businessId;
      }
      if (businessId == null) {
        if (announce && context.mounted) _announceMissing(context, billNo);
        return SaleScanOutcome.notFound;
      }

      final String? saleId;
      try {
        saleId = await ref
            .read(tenancyRepositoryProvider)
            .saleIdByBillNumber(businessId: businessId, billNo: billNo);
      } on Object catch (error) {
        if (announce && context.mounted) _announceFailure(context, error);
        return SaleScanOutcome.failed;
      }

      if (!context.mounted) return SaleScanOutcome.failed;
      if (saleId == null) {
        if (announce) _announceMissing(context, billNo);
        return SaleScanOutcome.notFound;
      }

      GoRouter.of(context).go(AppPath.bill(saleId), extra: origin);
      return SaleScanOutcome.opened;
    } finally {
      _inFlight.remove(billNo);
    }
  }

  void _announceMissing(BuildContext context, String billNo) {
    showAppToast(
      context,
      title: 'Bill not found',
      description:
          'No bill in this business matches $billNo. Check the number or scan '
          'the code again.',
      tone: AppToastTone.info,
    );
  }

  void _announceFailure(BuildContext context, Object error) {
    showAppToast(
      context,
      title: 'Could not open that bill',
      description: readFailureMessage(
        error,
        fallback:
            'Could not open that bill. Check your connection and try again.',
      ),
      tone: AppToastTone.info,
    );
  }
}

final Provider<SaleScanResolver> saleScanResolverProvider =
    Provider<SaleScanResolver>((Ref ref) => SaleScanResolver());

/// Resolves a bill scan and opens its bill with [origin] as the Back target.
///
/// Callers that handle product scans must stop when the result is anything
/// other than [SaleScanOutcome.notSale].
Future<SaleScanOutcome> openSaleBillScan(
  BuildContext context,
  WidgetRef ref, {
  required String raw,
  required String origin,
  bool announce = true,
}) {
  return ref
      .read(saleScanResolverProvider)
      .open(context, ref, raw: raw, origin: origin, announce: announce);
}
