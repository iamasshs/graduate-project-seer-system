/// Saves a text file on the user's device.
///
/// Web: triggers a browser download. Other platforms (the driver/parent
/// mobile builds of the same app): not supported, and never called there,
/// because the Reports page exists only in the Admin web dashboard.
library;

export 'file_download_stub.dart'
    if (dart.library.js_interop) 'file_download_web.dart';
