import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../trip_management/trip_labels.dart';
import 'parent_info.dart';
import 'parent_school_grouping.dart';
import 'widgets/create_parent_dialog.dart';
import 'widgets/parent_details_dialog.dart';

/// Parents management: summary, smart search and parent cards grouped by
/// school, showing contact details and linked children with their bus.
class AdminParentsScreen extends StatefulWidget {
  const AdminParentsScreen({super.key});

  @override
  State<AdminParentsScreen> createState() => _AdminParentsScreenState();
}

class _AdminParentsScreenState extends State<AdminParentsScreen> {
  final _searchController = TextEditingController();
  String _searchQuery = '';

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _parentsStream =
      FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: 'parent')
          .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _studentsStream =
      FirebaseFirestore.instance.collection('students').snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _busesStream =
      FirebaseFirestore.instance.collection('buses').snapshots();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCreateDialog(List<FirestoreDoc> students) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => CreateParentDialog(students: students),
    );
    if (!mounted || result == null) return;

    final message = result == 'created'
        ? 'تم إنشاء الحساب وإرسال رسالة تعيين كلمة المرور.'
        : 'تم إنشاء الحساب، لكن تعذر إرسال رسالة تعيين كلمة المرور.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, textDirection: TextDirection.rtl)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: AuthColors.page,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _parentsStream,
          builder: (context, parentSnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _studentsStream,
              builder: (context, studentSnapshot) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _busesStream,
                  builder: (context, busSnapshot) {
                    if (parentSnapshot.hasError ||
                        studentSnapshot.hasError ||
                        busSnapshot.hasError) {
                      return const Center(
                        child: Text(
                          'تعذر تحميل بيانات أولياء الأمور',
                          style: TextStyle(color: AuthColors.error),
                        ),
                      );
                    }
                    if (!parentSnapshot.hasData ||
                        !studentSnapshot.hasData ||
                        !busSnapshot.hasData) {
                      return const Center(
                        child: CircularProgressIndicator(
                          color: AuthColors.blue,
                        ),
                      );
                    }
                    return _buildContent(
                      parentSnapshot.data!.docs,
                      studentSnapshot.data!.docs,
                      busSnapshot.data!.docs,
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent(
    List<FirestoreDoc> parents,
    List<FirestoreDoc> students,
    List<FirestoreDoc> buses,
  ) {
    final studentsById = {for (final s in students) s.id: s.data()};
    final busNumbers = {
      for (final bus in buses) bus.id: textField(bus.data(), 'busNumber'),
    };

    final linkedChildren = <String>{
      for (final parent in parents) ...linkedStudentIds(parent.data()),
    };
    final missingPhone = parents
        .where((p) => textField(p.data(), 'phone').isEmpty)
        .length;

    final query = _searchQuery.trim().toLowerCase();
    final filtered = parents.where((parent) {
      if (query.isEmpty) return true;
      final data = parent.data();
      final childNames = linkedStudentIds(
        data,
      ).map((id) => textField(studentsById[id] ?? const {}, 'name'));
      final values = [
        textField(data, 'name'),
        textField(data, 'email'),
        textField(data, 'phone'),
        displayPhone(textField(data, 'phone')),
        ...childNames,
      ];
      return values.any((value) => value.toLowerCase().contains(query));
    }).toList();

    final groups = groupParentsBySchool(parents: filtered, students: students);

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'أولياء الأمور',
                style: TextStyle(
                  color: AuthColors.ink,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: () => _openCreateDialog(students),
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('إضافة ولي أمر'),
              style: FilledButton.styleFrom(
                backgroundColor: AuthColors.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'حسابات أولياء الأمور وبيانات التواصل والأبناء المرتبطين',
          style: TextStyle(color: AuthColors.secondary, fontSize: 14),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _summaryCard(
              icon: Icons.family_restroom_outlined,
              label: 'إجمالي أولياء الأمور',
              value: parents.length,
              color: AuthColors.blue,
            ),
            _summaryCard(
              icon: Icons.child_care_outlined,
              label: 'الأبناء المرتبطون',
              value: linkedChildren.length,
              color: AuthColors.green,
            ),
            _summaryCard(
              icon: Icons.phone_disabled_outlined,
              label: 'بدون رقم جوال',
              value: missingPhone,
              color: missingPhone > 0
                  ? TripColors.warning
                  : AuthColors.secondary,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildSearchField(),
        const SizedBox(height: 20),
        if (parents.isEmpty)
          _emptyState('لا يوجد أولياء أمور مسجلون حتى الآن.')
        else if (filtered.isEmpty)
          _emptyState('لا توجد نتائج مطابقة للبحث.')
        else
          for (final entry in groups.entries) ...[
            _buildSchoolHeading(entry.key, entry.value.length),
            for (final parent in entry.value)
              _ParentCard(
                parent: parent,
                studentsById: studentsById,
                busNumbers: busNumbers,
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (_) => ParentDetailsDialog(
                    parentId: parent.id,
                    students: students,
                    busNumbers: busNumbers,
                  ),
                ),
              ),
            const SizedBox(height: 8),
          ],
      ],
    );
  }

  Widget _summaryCard({
    required IconData icon,
    required String label,
    required int value,
    required Color color,
  }) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AuthColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: TextField(
        controller: _searchController,
        textDirection: TextDirection.rtl,
        style: const TextStyle(color: AuthColors.ink, fontSize: 16),
        cursorColor: AuthColors.blue,
        onChanged: (value) => setState(() => _searchQuery = value),
        decoration: const InputDecoration(
          hintText: 'ابحث بالاسم أو البريد أو الجوال أو اسم أحد الأبناء...',
          hintStyle: TextStyle(color: AuthColors.secondary),
          prefixIcon: Icon(Icons.search, color: AuthColors.secondary),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }

  Widget _buildSchoolHeading(String school, int count) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, top: 8),
      child: Row(
        children: [
          const Icon(Icons.school_outlined, color: AuthColors.blue),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              school,
              style: const TextStyle(
                color: AuthColors.ink,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            '$count ولي أمر',
            style: const TextStyle(color: AuthColors.secondary, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _emptyState(String message) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AuthColors.secondary),
      ),
    );
  }
}

class _ParentCard extends StatelessWidget {
  const _ParentCard({
    required this.parent,
    required this.studentsById,
    required this.busNumbers,
    required this.onTap,
  });

  final FirestoreDoc parent;
  final VoidCallback onTap;
  final Map<String, Map<String, dynamic>> studentsById;
  final Map<String, String> busNumbers;

  @override
  Widget build(BuildContext context) {
    final data = parent.data();
    final name = textField(data, 'name');
    final email = textField(data, 'email');
    final phone = textField(data, 'phone');
    final childIds = linkedStudentIds(data);

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AuthColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: TripColors.blueBackground,
                  child: Text(
                    nameInitials(name),
                    style: const TextStyle(
                      color: AuthColors.blue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'بدون اسم' : name,
                        style: const TextStyle(
                          color: AuthColors.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 18,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _contact(
                            Icons.email_outlined,
                            email.isEmpty ? 'لا يوجد بريد' : ltr(email),
                          ),
                          if (phone.isEmpty)
                            const TripBadge(
                              style: TripBadgeStyle(
                                label: 'لا يوجد رقم جوال',
                                foreground: TripColors.warning,
                                background: TripColors.warningBackground,
                                icon: Icons.phone_disabled_outlined,
                              ),
                            )
                          else
                            _contact(
                              Icons.phone_outlined,
                              ltr(displayPhone(phone)),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (childIds.isEmpty)
                        const Text(
                          'لا يوجد أبناء مرتبطون',
                          style: TextStyle(
                            color: AuthColors.secondary,
                            fontSize: 13,
                          ),
                        )
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [for (final id in childIds) _childChip(id)],
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left, color: AuthColors.secondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _contact(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AuthColors.secondary),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(color: AuthColors.secondary, fontSize: 14),
        ),
      ],
    );
  }

  Widget _childChip(String studentId) {
    final student = studentsById[studentId];
    final name = student == null ? '' : textField(student, 'name');
    final busId = student == null ? '' : textField(student, 'busId');
    final busNumber = busNumbers[busId] ?? '';

    final label = student == null
        ? 'طالب محذوف'
        : busNumber.isEmpty
        ? '$name · بدون حافلة'
        : '$name · حافلة ${ltr(busNumber)}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.child_care_outlined,
            size: 16,
            color: AuthColors.blue,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(color: AuthColors.ink, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
