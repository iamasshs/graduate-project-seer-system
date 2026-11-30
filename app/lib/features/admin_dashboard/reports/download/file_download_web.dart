import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

/// Browser download of a text file encoded as UTF-16 little-endian with a
/// byte order mark (FF FE). Excel reads this encoding reliably, so Arabic
/// text and tab-separated columns open correctly.
Future<void> downloadTextFile({
  required String fileName,
  required String content,
  String mimeType = 'text/csv;charset=utf-16le',
}) async {
  final units = content.codeUnits;
  final bytes = Uint8List(2 + units.length * 2);
  bytes[0] = 0xFF;
  bytes[1] = 0xFE;
  for (var i = 0; i < units.length; i++) {
    bytes[2 + i * 2] = units[i] & 0xFF;
    bytes[3 + i * 2] = (units[i] >> 8) & 0xFF;
  }

  final blob = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);

  final anchor = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName
    ..style.display = 'none';

  web.document.body?.appendChild(anchor);
  anchor.click();
  anchor.remove();
  web.URL.revokeObjectURL(url);
}
