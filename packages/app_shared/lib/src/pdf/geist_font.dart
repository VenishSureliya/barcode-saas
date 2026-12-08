/// The one typeface the app embeds in a generated document.
///
/// A PDF that asks for a font the reader does not have prints in a fallback,
/// and the rupee sign is the first character that disappears. Geist carries
/// U+20B9, so receipts and labels both load it here instead of each carrying
/// their own copy of the asset path.
library;

import 'package:flutter/services.dart' show ByteData, rootBundle;
import 'package:pdf/widgets.dart' as pw;

const String geistFontAsset = 'packages/app_shared/assets/fonts/Geist.ttf';

Future<pw.Font> loadGeistFont() async {
  final ByteData data = await rootBundle.load(geistFontAsset);
  return pw.Font.ttf(data);
}
