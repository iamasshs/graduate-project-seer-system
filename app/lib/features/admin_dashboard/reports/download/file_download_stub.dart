/// Non-web fallback. The Admin reports page only runs on the web.
Future<void> downloadTextFile({
  required String fileName,
  required String content,
  String mimeType = 'text/csv;charset=utf-16le',
}) async {
  throw UnsupportedError('File download is only available on the web.');
}
