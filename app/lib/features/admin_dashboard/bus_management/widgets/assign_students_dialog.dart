import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../services/admin_bus_service.dart';

class AssignStudentsDialog extends StatefulWidget {
  const AssignStudentsDialog({
    super.key,
    required this.busId,
    required this.busNumber,
    required this.school,
    required this.gender,
  });

  final String busId;
  final String busNumber;
  final String school;
  final String gender;

  @override
  State<AssignStudentsDialog> createState() => _AssignStudentsDialogState();
}

class _AssignStudentsDialogState extends State<AssignStudentsDialog> {
  final Set<String> _selectedStudentIds = {};

  bool _isAssigning = false;
  String? _processingStudentId;

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _studentsStream;

  @override
  void initState() {
    super.initState();

    _studentsStream = FirebaseFirestore.instance
        .collection('students')
        .where('school', isEqualTo: widget.school)
        .snapshots();
  }

  bool _isMatchingGender(Map<String, dynamic> student) {
    return student['gender'] == widget.gender;
  }

  bool _isAssignedToThisBus(Map<String, dynamic> student) {
    return student['busId'] == widget.busId;
  }

  bool _isAvailable(Map<String, dynamic> student) {
    final busId = student['busId'];

    return busId == null || busId.toString().trim().isEmpty;
  }

  String _studentName(Map<String, dynamic> student) {
    final name = student['name']?.toString().trim();

    return name == null || name.isEmpty ? 'بدون اسم' : name;
  }

  String _studentNumber(Map<String, dynamic> student, String studentId) {
    return student['studentNumber']?.toString() ?? studentId;
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AuthColors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 650, maxHeight: 720),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _buildHeader(),
                const SizedBox(height: 20),
                Expanded(
                  child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    stream: _studentsStream,
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Center(
                          child: Text(
                            'تعذر تحميل بيانات الطلاب.',
                            style: TextStyle(color: AuthColors.error),
                          ),
                        );
                      }

                      if (snapshot.connectionState == ConnectionState.waiting) {
                        return const Center(
                          child: CircularProgressIndicator(
                            color: AuthColors.blue,
                          ),
                        );
                      }

                      final students = snapshot.data?.docs ?? [];

                      final matchingStudents = students.where(
                        (student) => _isMatchingGender(student.data()),
                      );

                      final assignedStudents = matchingStudents
                          .where(
                            (student) => _isAssignedToThisBus(student.data()),
                          )
                          .toList();

                      final availableStudents = matchingStudents
                          .where((student) => _isAvailable(student.data()))
                          .toList();

                      return _buildStudentLists(
                        assignedStudents,
                        availableStudents,
                      );
                    },
                  ),
                ),
                const SizedBox(height: 16),
                _buildActions(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      children: [
        const Icon(
          Icons.directions_bus_outlined,
          color: AuthColors.blue,
          size: 30,
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'إسناد الطلاب إلى الحافلة',
                style: TextStyle(
                  color: AuthColors.ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'الحافلة ${widget.busNumber} • ${widget.school}',
                style: const TextStyle(
                  color: AuthColors.secondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: _isAssigning ? null : () => Navigator.pop(context),
          tooltip: 'إغلاق',
          icon: const Icon(Icons.close),
        ),
      ],
    );
  }

  Widget _buildStudentLists(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> assignedStudents,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> availableStudents,
  ) {
    return ListView(
      children: [
        _buildSectionTitle('الطلاب المسندون حاليًا', assignedStudents.length),
        const SizedBox(height: 8),
        if (assignedStudents.isEmpty)
          _buildEmptyMessage('لا يوجد طلاب مسندون لهذه الحافلة.')
        else
          for (final student in assignedStudents)
            _buildAssignedStudentTile(student),
        const SizedBox(height: 24),
        _buildSectionTitle('الطلاب المتاحون للإسناد', availableStudents.length),
        const SizedBox(height: 8),
        if (availableStudents.isEmpty)
          _buildEmptyMessage('لا يوجد طلاب متاحون للإسناد.')
        else
          for (final student in availableStudents)
            _buildAvailableStudentTile(student),
      ],
    );
  }

  Widget _buildSectionTitle(String title, int count) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: AuthColors.ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: AuthColors.page,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            '$count',
            style: const TextStyle(
              color: AuthColors.blue,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyMessage(String message) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        message,
        style: const TextStyle(color: AuthColors.secondary, fontSize: 13),
      ),
    );
  }

  Widget _buildAvailableStudentTile(
    QueryDocumentSnapshot<Map<String, dynamic>> student,
  ) {
    final data = student.data();
    final selected = _selectedStudentIds.contains(student.id);

    return CheckboxListTile(
      value: selected,
      onChanged: _isAssigning
          ? null
          : (value) {
              setState(() {
                if (value == true) {
                  _selectedStudentIds.add(student.id);
                } else {
                  _selectedStudentIds.remove(student.id);
                }
              });
            },
      activeColor: AuthColors.blue,
      controlAffinity: ListTileControlAffinity.leading,
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      title: Text(
        _studentName(data),
        style: const TextStyle(
          color: AuthColors.ink,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        'رقم الطالب: ${_studentNumber(data, student.id)}'
        ' • الصف: ${data['grade'] ?? 'غير محدد'}',
        style: const TextStyle(color: AuthColors.secondary, fontSize: 12),
      ),
    );
  }

  Widget _buildAssignedStudentTile(
    QueryDocumentSnapshot<Map<String, dynamic>> student,
  ) {
    final data = student.data();
    final isProcessing = _processingStudentId == student.id;

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(10),
      ),
      child: ListTile(
        dense: true,
        title: Text(
          _studentName(data),
          style: const TextStyle(
            color: AuthColors.ink,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          'رقم الطالب: ${_studentNumber(data, student.id)}',
          style: const TextStyle(color: AuthColors.secondary, fontSize: 12),
        ),
        trailing: isProcessing
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: AuthColors.blue,
                ),
              )
            : IconButton(
                tooltip: 'إلغاء الإسناد',
                onPressed: _isAssigning
                    ? null
                    : () => _unassignStudent(student.id),
                icon: const Icon(Icons.link_off, color: AuthColors.error),
              ),
      ),
    );
  }

  Widget _buildActions() {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton(
            onPressed: _isAssigning ? null : () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              foregroundColor: AuthColors.secondary,
              side: const BorderSide(color: AuthColors.border),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            child: const Text('إغلاق'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 2,
          child: FilledButton.icon(
            onPressed: _isAssigning || _selectedStudentIds.isEmpty
                ? null
                : _assignStudents,
            style: FilledButton.styleFrom(
              backgroundColor: AuthColors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: _isAssigning
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.person_add_alt_1),
            label: Text(
              _isAssigning
                  ? 'جارٍ الإسناد...'
                  : 'إسناد المحدد (${_selectedStudentIds.length})',
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _assignStudents() async {
    if (_selectedStudentIds.isEmpty || _isAssigning) return;

    setState(() => _isAssigning = true);

    try {
      await AdminBusService.assignStudentsToBus(
        busId: widget.busId,
        studentIds: _selectedStudentIds.toList(),
      );

      if (!mounted) return;

      setState(() {
        _selectedStudentIds.clear();
        _isAssigning = false;
      });

      _showMessage('تم إسناد الطلاب إلى الحافلة بنجاح.', success: true);
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;

      setState(() => _isAssigning = false);

      _showMessage(_errorMessage(error));
    } catch (_) {
      if (!mounted) return;

      setState(() => _isAssigning = false);

      _showMessage('حدث خطأ أثناء إسناد الطلاب.');
    }
  }

  Future<void> _unassignStudent(String studentId) async {
    if (_isAssigning || _processingStudentId != null) return;

    setState(() {
      _processingStudentId = studentId;
    });

    try {
      await AdminBusService.unassignStudentFromBus(
        busId: widget.busId,
        studentId: studentId,
      );

      if (!mounted) return;

      setState(() {
        _processingStudentId = null;
      });

      _showMessage('تم إلغاء إسناد الطالب بنجاح.', success: true);
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;

      setState(() {
        _processingStudentId = null;
      });

      _showMessage(_errorMessage(error));
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _processingStudentId = null;
      });

      _showMessage('حدث خطأ أثناء إلغاء إسناد الطالب.');
    }
  }

  String _errorMessage(FirebaseFunctionsException error) {
    switch (error.code) {
      case 'unauthenticated':
        return 'يرجى تسجيل الدخول أولاً.';
      case 'permission-denied':
        return 'ليست لديك صلاحية تنفيذ هذه العملية.';
      case 'not-found':
        return 'الحافلة أو الطالب غير موجود.';
      case 'invalid-argument':
        return 'بيانات الإسناد غير صحيحة.';
      case 'failed-precondition':
        return error.message ?? 'تعذر تنفيذ العملية بسبب عدم توافق البيانات.';
      default:
        return 'تعذر الاتصال بالخادم. حاول مرة أخرى.';
    }
  }

  void _showMessage(String message, {bool success = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: success ? AuthColors.green : AuthColors.error,
        content: Text(message),
      ),
    );
  }
}
