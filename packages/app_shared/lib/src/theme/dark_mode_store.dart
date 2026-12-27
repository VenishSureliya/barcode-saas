import 'package:shared_preferences/shared_preferences.dart';

/// The device-local light/dark preference.
///
/// It is a display choice, not a secret, so plain `SharedPreferences` is
/// enough. Missing or unreadable storage means light: the default theme must
/// never fail to launch because preferences are unavailable.
class DarkModeStore {
  static const String key = 'gstock.darkMode';

  Future<bool> read() async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      return prefs.getBool(key) ?? false;
    } on Object {
      return false;
    }
  }

  Future<void> write(bool dark) async {
    try {
      final SharedPreferences prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, dark);
    } on Object {
      // A device without working preferences keeps the choice for this session.
    }
  }
}
