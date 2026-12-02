import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers which permissions have been put in front of this device, so a
/// declined or dismissed ask is not repeated every launch.
///
/// The set is what makes a permission added in a later build work: its id is
/// not in the set, so it is asked for once, after that build is installed and
/// launched.
class PermissionStore {
  static const String storageKey = 'gstock.permissions.v1';

  Future<Set<String>> readAsked() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(storageKey) ?? const <String>[]).toSet();
  }

  Future<void> markAsked(String id) async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final List<String> asked =
        prefs.getStringList(storageKey) ?? const <String>[];
    if (asked.contains(id)) return;
    final List<String> next = <String>[...asked, id]..sort();
    await prefs.setStringList(storageKey, next);
  }
}

final Provider<PermissionStore> permissionStoreProvider =
    Provider<PermissionStore>((Ref ref) => PermissionStore());
