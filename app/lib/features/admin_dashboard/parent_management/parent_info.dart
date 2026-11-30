import 'package:cloud_firestore/cloud_firestore.dart';

/// Small helpers shared by the parent management screens.

typedef FirestoreDoc = QueryDocumentSnapshot<Map<String, dynamic>>;

/// Student IDs linked to a parent profile (studentIds + legacy studentId).
List<String> linkedStudentIds(Map<String, dynamic> parent) {
  final ids = <String>{};
  final list = parent['studentIds'];
  if (list is List) {
    for (final id in list) {
      if (id is String && id.isNotEmpty) ids.add(id);
    }
  }
  final single = parent['studentId'];
  if (single is String && single.isNotEmpty) ids.add(single);
  return ids.toList();
}

/// Up to two initials for an avatar, e.g. "سعيد علي" -> "س ع".
String nameInitials(String name) {
  final parts = name
      .trim()
      .split(RegExp(r'\s+'))
      // Skip separators such as "-" so "مرافق - سعيد" gives "م س".
      .where(
        (part) =>
            part.isNotEmpty &&
            RegExp(r'[^\W\d_]|[\u0600-\u06FF]').hasMatch(part),
      )
      .toList();
  if (parts.isEmpty) return '؟';
  if (parts.length == 1) return parts.first.substring(0, 1);
  return '${parts.first.substring(0, 1)} ${parts[1].substring(0, 1)}';
}

/// Trimmed string field, or '' when missing.
String textField(Map<String, dynamic> data, String key) {
  return (data[key] ?? '').toString().trim();
}

/// Saudi mobile in display form: +966551234567 -> 0551234567.
String displayPhone(String phone) {
  if (phone.startsWith('+966') && phone.length == 13) {
    return '0${phone.substring(4)}';
  }
  return phone;
}
