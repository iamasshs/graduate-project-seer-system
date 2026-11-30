import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'admin_add_student_dialog.dart';
import '../rfid/rfid_enrollment_dialog.dart';

class AdminSchoolStudentsScreen extends StatelessWidget {
  const AdminSchoolStudentsScreen({super.key, required this.schoolName});

  final String schoolName;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      // Scaffold supplies the Material ancestor this pushed page needs
      // (without it Flutter draws yellow debug underlines under text).
      child: Scaffold(
        backgroundColor: const Color(0xFFF5F8FC),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('students')
              .where('school', isEqualTo: schoolName)
              .snapshots(),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(child: Text('تعذر تحميل بيانات الطلاب'));
            }

            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final students = snapshot.data?.docs ?? [];

            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back),
                      tooltip: 'العودة إلى المدارس',
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        schoolName,
                        style: const TextStyle(
                          color: Color(0xFF17283B),
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    FilledButton.icon(
                      onPressed: () {
                        showDialog<void>(
                          context: context,
                          builder: (dialogContext) =>
                              AdminAddStudentDialog(schoolName: schoolName),
                        );
                      },
                      icon: const Icon(Icons.person_add_alt_1),
                      label: const Text('إضافة طالب'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'عدد الطلاب: ${students.length}',
                  style: const TextStyle(
                    color: Color(0xFF64768A),
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 24),
                if (students.isEmpty)
                  const Text('لا يوجد طلاب مسجلون في هذه المدرسة.'),
                for (final student in students)
                  Card(
                    color: Colors.white,
                    elevation: 0,
                    margin: const EdgeInsets.only(bottom: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: const BorderSide(color: Color(0xFFE1E8EF)),
                    ),
                    child: ListTile(
                      leading: const Icon(
                        Icons.person_outline,
                        color: Color(0xFF376F9D),
                      ),
                      title: Text(
                        student.data()['name'] as String? ?? 'بدون اسم',
                        style: const TextStyle(
                          color: Color(0xFF17283B),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        'الصف: ${student.data()['grade'] ?? 'غير محدد'}'
                        '\nرقم الطالب: '
                        '${student.data()['studentNumber'] ?? student.id}'
                        '\nسوار RFID: '
                        '${_rfidLabel(student.data())}',
                        style: const TextStyle(
                          color: Color(0xFF64768A),
                          height: 1.6,
                        ),
                      ),
                      isThreeLine: true,
                      trailing: OutlinedButton.icon(
                        onPressed: () {
                          showDialog<void>(
                            context: context,
                            builder: (dialogContext) => RfidEnrollmentDialog(
                              studentId: student.id,
                              studentName:
                                  student.data()['name'] as String? ??
                                  'بدون اسم',
                              currentRfidMasked: _assignedRfid(student.data()),
                            ),
                          );
                        },
                        icon: const Icon(Icons.nfc_rounded, size: 18),
                        label: Text(
                          _assignedRfid(student.data()) == null
                              ? 'تعيين سوار'
                              : 'استبدال السوار',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF376F9D),
                          side: const BorderSide(color: Color(0xFF376F9D)),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Masked wristband (e.g. ****91A2) when assigned, otherwise null.
  static String? _assignedRfid(Map<String, dynamic> data) {
    final masked = data['rfidMasked']?.toString().trim() ?? '';
    if (data['rfidStatus'] == 'assigned' && masked.isNotEmpty) {
      return masked;
    }
    return null;
  }

  static String _rfidLabel(Map<String, dynamic> data) {
    final masked = _assignedRfid(data);
    return masked == null ? 'غير معيّن' : '$masked (معيّن)';
  }
}
