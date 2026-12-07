import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'tenancy_providers.dart';

/// Remembers the quantities an owner typed into a restock plan.
///
/// The suggestion is a starting point; a real order is often rounded to a
/// supplier's pack size. Keeping the working list means stepping away to check
/// the shelf does not lose the numbers, and it survives a relaunch because it
/// is stored per business on the device. It is not sent to the server: until
/// the order is placed, this is a note, not a fact about stock.
class RestockDraftStore {
  static String keyFor(String businessId) => 'gstock.restock.v1.$businessId';

  Future<Map<String, double>> read(String businessId) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(keyFor(businessId));
    if (raw == null) return const <String, double>{};
    try {
      final Object? decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return const <String, double>{};
      return <String, double>{
        for (final MapEntry<String, dynamic> entry in decoded.entries)
          if (entry.value is num) entry.key: (entry.value as num).toDouble(),
      };
    } on FormatException {
      // A half-written value is not worth failing a page over; an empty draft
      // only means the suggestions show again.
      return const <String, double>{};
    }
  }

  Future<void> write(String businessId, Map<String, double> draft) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    if (draft.isEmpty) {
      await prefs.remove(keyFor(businessId));
      return;
    }
    await prefs.setString(keyFor(businessId), jsonEncode(draft));
  }
}

final Provider<RestockDraftStore> restockDraftStoreProvider =
    Provider<RestockDraftStore>((Ref ref) => RestockDraftStore());

/// The quantities typed for the current business, loaded once.
class RestockDraft extends AsyncNotifier<Map<String, double>> {
  @override
  Future<Map<String, double>> build() async {
    final String? businessId = ref.watch(businessIdProvider);
    if (businessId == null) return const <String, double>{};
    return ref.watch(restockDraftStoreProvider).read(businessId);
  }

  Future<void> setQty(String productId, double qty) async {
    final String? businessId = ref.read(businessIdProvider);
    final Map<String, double> next = <String, double>{
      ...(state.value ?? const <String, double>{}),
      productId: qty,
    };
    state = AsyncData(next);
    if (businessId != null) {
      await ref.read(restockDraftStoreProvider).write(businessId, next);
    }
  }

  Future<void> clear() async {
    final String? businessId = ref.read(businessIdProvider);
    state = const AsyncData(<String, double>{});
    if (businessId != null) {
      await ref.read(restockDraftStoreProvider).write(
        businessId,
        const <String, double>{},
      );
    }
  }
}

final AsyncNotifierProvider<RestockDraft, Map<String, double>>
restockDraftProvider =
    AsyncNotifierProvider<RestockDraft, Map<String, double>>(RestockDraft.new);
