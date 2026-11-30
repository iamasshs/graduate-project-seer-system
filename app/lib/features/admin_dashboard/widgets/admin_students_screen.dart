import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

class AdminStudentsScreen extends StatelessWidget {
  const AdminStudentsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFFF5F8FC),
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance.collection('students').snapshots(),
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
              const Text(
                'إدارة الطلاب',
                style: TextStyle(
                  color: Color(0xFF17283B),
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'إجمالي الطلاب: ${students.length}',
                style: const TextStyle(color: Color(0xFF64768A), fontSize: 14),
              ),
              const SizedBox(height: 24),
              if (students.isEmpty) const Text('لا يوجد طلاب مسجلون حتى الآن.'),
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
                      'المدرسة: ${student.data()['school'] ?? 'غير محددة'}'
                      '\nالصف: ${student.data()['grade'] ?? 'غير محدد'}'
                      '\nرقم الطالب: '
                      '${student.data()['studentNumber'] ?? student.id}',
                    ),
                    isThreeLine: true,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
