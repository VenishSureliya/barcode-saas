/// Web builds never download an APK, so there is nothing to guard.
Future<bool> isOnUnmeteredLink() async => false;
