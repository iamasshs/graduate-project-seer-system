import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../school_management/create_school_dialog.dart';
import '../school_management/school_admin_service.dart';
import 'admin_school_students_screen.dart';

/// One row on the schools page: a registered school, a school known only
/// from student records (older data), or both.
class _SchoolEntry {
  _SchoolEntry(this.name);

  final String name;
  String? schoolId;
  String? stage;
  String? district;
  int students = 0;

  bool get registered => schoolId != null;
}

class AdminSchoolsScreen extends StatelessWidget {
  const AdminSchoolsScreen({super.key});

  static String _normalize(Object? value) =>
      (value?.toString() ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');

  Future<void> _addSchool(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const CreateSchoolDialog(),
    );
    if (created == true) {
      messenger.showSnackBar(
        const SnackBar(content: Text('تمت إضافة المدرسة بنجاح.')),
      );
    }
  }

  Future<void> _deleteSchool(BuildContext context, _SchoolEntry school) async {
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف المدرسة'),
          content: Text(
            'سيتم حذف «${school.name}» من قائمة المدارس. '
            'لا يمكن الحذف إذا كان مرتبطاً بها طلاب أو حافلات.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFFAF4944),
              ),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;

    try {
      await SchoolAdminService.deleteSchool(school.schoolId!);
      messenger.showSnackBar(const SnackBar(content: Text('تم حذف المدرسة.')));
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(SchoolAdminService.errorMessage(error))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('schools').snapshots(),
      builder: (context, schoolsSnapshot) {
        // If the registry cannot be read, the page still works from the
        // student records, exactly as before.
        final registry = schoolsSnapshot.hasError
            ? const <QueryDocumentSnapshot<Map<String, dynamic>>>[]
            : schoolsSnapshot.data?.docs ?? const [];

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('students').snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('تعذر تحميل بيانات الطلاب'));
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final entries = <String, _SchoolEntry>{};

            for (final doc in registry) {
              final name = _normalize(doc.data()['name']);
              if (name.isEmpty) continue;
              entries.putIfAbsent(name, () => _SchoolEntry(name))
                ..schoolId = doc.id
                ..stage = doc.data()['stage']?.toString()
                ..district = doc.data()['district']?.toString();
            }

            for (final student in snapshot.data?.docs ?? const []) {
              final name = _normalize(student.data()['school']);
              if (name.isEmpty) continue;
              entries.putIfAbsent(name, () => _SchoolEntry(name)).students++;
            }

            final schools = entries.values.toList()
              ..sort((a, b) => a.name.compareTo(b.name));

            return Container(
              color: const Color(0xFFF5F8FC),
              child: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'إدارة المدارس',
                              style: TextStyle(
                                color: Color(0xFF17283B),
                                fontSize: 26,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            SizedBox(height: 8),
                            Text(
                              'إدارة المدارس المسجلة في نظام سير',
                              style: TextStyle(
                                color: Color(0xFF64768A),
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: () => _addSchool(context),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF376F9D),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                        ),
                        icon: const Icon(Icons.add_business_outlined),
                        label: const Text('إضافة مدرسة'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  if (schools.isEmpty)
                    const Text(
                      'لا توجد مدارس مسجلة حتى الآن. '
                      'ابدأ بالضغط على «إضافة مدرسة».',
                    ),
                  for (final school in schools)
                    _buildSchoolCard(context, school),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSchoolCard(BuildContext context, _SchoolEntry school) {
    final stage = SchoolAdminService.stageLabel(school.stage);
    final details = [
      if (stage != null) stage,
      if (school.district != null && school.district!.trim().isNotEmpty)
        'حي ${school.district!.trim()}',
    ].join(' · ');

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFFE1E8EF)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AdminSchoolStudentsScreen(schoolName: school.name),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Row(
            children: [
              const Icon(
                Icons.school_outlined,
                size: 36,
                color: Color(0xFF376F9D),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      school.name,
                      style: const TextStyle(
                        color: Color(0xFF17283B),
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (details.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        details,
                        style: const TextStyle(
                          color: Color(0xFF64768A),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (school.registered && school.students == 0)
                IconButton(
                  tooltip: 'حذف المدرسة',
                  onPressed: () => _deleteSchool(context, school),
                  icon: const Icon(
                    Icons.delete_outline,
                    color: Color(0xFFAF4944),
                  ),
                ),
              const SizedBox(width: 8),
              Column(
                children: [
                  Text(
                    '${school.students}',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF376F9D),
                    ),
                  ),
                  const Text(
                    'الطلاب',
                    style: TextStyle(color: Color(0xFF64768A), fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              const Icon(Icons.chevron_right, color: Color(0xFF64768A)),
            ],
          ),
        ),
      ),
    );
  }
}
