import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Forces the release build to subset every Lucide font.
///
/// Flutter's icon tree shaker only shrinks the fonts an app actually draws, and
/// bundles the other Lucide weights whole - about 3 MB of glyphs nobody sees.
/// Referencing one glyph per font lets the shaker drop the rest.
///
/// No-op at runtime; call it once before `runApp`.
void trimIconFonts() => LucideIcons.forceCompileTimeTreeShaking();
