import 'dart:js_interop';

/// Applies the app's light/dark chrome to the browser page.
///
/// Keeps the browser/PWA theme colour, the document overscroll background and
/// the CSS colour scheme in step with [themeColor] and [colorScheme]. The
/// splash keeps its own paper background in the HTML shell, so it is untouched
/// while it fades out.
void applyBrowserChrome({
  required String themeColor,
  required String colorScheme,
}) {
  final _Element? meta = _document.querySelector('meta[name="theme-color"]');
  meta?.setAttribute('content', themeColor);
  final _Element? schemeMeta = _document.querySelector(
    'meta[name="color-scheme"]',
  );
  schemeMeta?.setAttribute('content', colorScheme);

  _document.documentElement.style
    ..backgroundColor = themeColor
    ..colorScheme = colorScheme;
  final _Element? body = _document.body;
  if (body != null) {
    body.style
      ..backgroundColor = themeColor
      ..colorScheme = colorScheme;
  }
}

@JS('document')
external _Document get _document;

extension type _Document(JSObject _) implements JSObject {
  external _Element? querySelector(String selector);
  external _Element get documentElement;
  external _Element? get body;
}

extension type _Element(JSObject _) implements JSObject {
  external _Style get style;
  external void setAttribute(String name, String value);
}

extension type _Style(JSObject _) implements JSObject {
  external set backgroundColor(String value);
  external set colorScheme(String value);
}
