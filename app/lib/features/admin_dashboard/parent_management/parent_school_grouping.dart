import 'package:cloud_firestore/cloud_firestore.dart';

typedef ParentDocument = QueryDocumentSnapshot<Map<String, dynamic>>;

Map<String, List<ParentDocument>> groupParentsBySchool({
  required List<ParentDocument> parents,
  required List<ParentDocument> students,
}) {
  final studentSchools = <String, String>{};

  for (final student in students) {
    final school = student.data()['school'];
    if (school is String && school.trim().isNotEmpty) {
      studentSchools[student.id] = school.trim();
    }
  }

  final groups = <String, List<ParentDocument>>{};

  for (final parent in parents) {
    final data = parent.data();
    final linkedIds = <String>{};

    final ids = data['studentIds'];
    if (ids is List) {
      for (final id in ids) {
        if (id is String && id.isNotEmpty) {
          linkedIds.add(id);
        }
      }
    }

    final singleId = data['studentId'];
    if (singleId is String && singleId.isNotEmpty) {
      linkedIds.add(singleId);
    }

    final schools = linkedIds
        .map((id) => studentSchools[id])
        .whereType<String>()
        .toSet();

    if (schools.isEmpty) {
      groups.putIfAbsent('مدرسة غير محددة', () => []).add(parent);
      continue;
    }

    for (final school in schools) {
      groups.putIfAbsent(school, () => []).add(parent);
    }
  }

  final sortedGroups = Map<String, List<ParentDocument>>.fromEntries(
    groups.entries.toList()..sort((a, b) {
      if (a.key == 'مدرسة غير محددة') return 1;
      if (b.key == 'مدرسة غير محددة') return -1;
      return a.key.compareTo(b.key);
    }),
  );

  return sortedGroups;
}
