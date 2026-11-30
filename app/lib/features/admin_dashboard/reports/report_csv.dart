/// Builds a tab-separated table for Excel.
///
/// Excel opens a UTF-16 (little-endian, with BOM) tab-separated file and
/// splits it into columns correctly on any regional setting (Arabic or
/// English Windows), and Arabic text stays readable. Fields that contain a
/// tab, quote or line break are wrapped in double quotes.
String buildCsv(List<String> headers, List<List<Object?>> rows) {
  String escape(Object? value) {
    final text = value?.toString() ?? '';
    final needsQuotes =
        text.contains('\t') ||
        text.contains('"') ||
        text.contains('\n') ||
        text.contains('\r');
    if (!needsQuotes) return text;
    return '"${text.replaceAll('"', '""')}"';
  }

  final lines = <String>[
    headers.map(escape).join('\t'),
    for (final row in rows) row.map(escape).join('\t'),
  ];
  return '${lines.join('\r\n')}\r\n';
}
