import 'dart:io';

/// Android names its Wi-Fi interfaces `wlan*` and its wired/hotspot ones
/// `eth*` / `ap*`; mobile data is `rmnet*` or `ccmni*`. Treating the former as
/// unmetered is a heuristic - a Wi-Fi hotspot can itself be metered - but it
/// is the only signal available without a native plugin, and it keeps the
/// pre-fetch away from a phone's mobile data.
Future<bool> isOnUnmeteredLink() async {
  try {
    final List<NetworkInterface> interfaces = await NetworkInterface.list(
      includeLoopback: false,
      includeLinkLocal: false,
    );
    return interfaces.any((NetworkInterface interface) {
      final String name = interface.name;
      return name.startsWith('wlan') ||
          name.startsWith('swlan') ||
          name.startsWith('eth') ||
          name.startsWith('ap') ||
          name.startsWith('rndis');
    });
  } on Exception {
    return false;
  }
}
