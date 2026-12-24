import 'dart:io';

/// Ends the process cleanly. The next tap on GStock starts a fresh process,
/// which is what makes the Shorebird engine pick up the downloaded patch.
/// Finishing the activity alone can leave the old process cached on Android.
Future<void> restartApp() async {
  exit(0);
}
