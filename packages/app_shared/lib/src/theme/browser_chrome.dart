/// Updates the browser page chrome to match the app theme. Implemented on the
/// web and a no-op elsewhere.
library;

export 'browser_chrome_stub.dart'
    if (dart.library.js_interop) 'browser_chrome_web.dart';
