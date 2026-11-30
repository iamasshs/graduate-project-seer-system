import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../../trip_management/trip_labels.dart';
import '../parent_admin_service.dart';
import '../parent_info.dart';
import 'create_parent_dialog.dart';

/// Parent details: contact information, linked children with today's
/// transport status, and the admin actions (edit, password link, delete).
class ParentDetailsDialog extends StatefulWidget {
  const ParentDetailsDialog({
    super.key,
    required this.parentId,
    required this.students,
    required this.busNumbers,
  });

  final String parentId;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> students;
  final Map<String, String> busNumbers;

  @override
  State<ParentDetailsDialog> createState() => _ParentDetailsDialogState();
}

class _ParentDetailsDialogState extends State<ParentDetailsDialog> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _parentStream =
      FirebaseFirestore.instance
          .collection('users')
          .doc(widget.parentId)
          .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _absencesStream =
      FirebaseFirestore.instance
          .collection('parentAbsences')
          .where('day', isEqualTo: _riyadhToday())
          .snapshots();

  bool _busy = false;

  static String _riyadhToday() {
    final now = DateTime.now().toUtc().add(const Duration(hours: 3));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${now.year}-${two(now.month)}-${two(now.day)}';
  }

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: error ? AuthColors.error : AuthColors.green,
        content: Text(message, textDirection: TextDirection.rtl),
      ),
    );
  }

  Future<void> _edit(Map<String, dynamic> data) async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => ParentFormDialog(
        students: widget.students,
        parentId: widget.parentId,
        initialData: data,
      ),
    );
    if (result == 'updated') _snack('تم حفظ بيانات ولي الأمر.');
  }

  Future<void> _sendPasswordLink(String email) async {
    setState(() => _busy = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      _snack('تم إرسال رابط تعيين كلمة المرور إلى $email');
    } on FirebaseAuthException {
      _snack('تعذر إرسال الرابط. حاول مرة أخرى.', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(String name, List<String> childNames) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: const BorderSide(color: AuthColors.border),
          ),
          title: const Text(
            'حذف ولي الأمر والأبناء',
            style: TextStyle(
              color: AuthColors.ink,
              fontSize: 21,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AuthColors.errorBackground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AuthColors.error,
                  size: 23,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'سيتم حذف حساب ولي الأمر "$name" نهائياً، '
                    'وسيتم معه حذف الأبناء المرتبطين به وإيقاف أساورهم:\n'
                    '${childNames.map((n) => '• $n').join('\n')}\n\n'
                    'الابن المرتبط بولي أمر آخر لن يُحذف، بل يُفك ارتباطه '
                    'فقط. يبقى سجل الرحلات للتدقيق. '
                    'لا يمكن التراجع عن هذا الإجراء.',
                    style: const TextStyle(
                      color: AuthColors.ink,
                      fontSize: 14,
                      height: 1.6,
                    ),
                  ),
                ),
              ],
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              style: TextButton.styleFrom(foregroundColor: AuthColors.blue),
              child: const Text(
                'إلغاء',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(
                backgroundColor: AuthColors.error,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9),
                ),
              ),
              icon: const Icon(Icons.delete_outline, size: 19),
              label: const Text(
                'حذف',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    // Captured before closing the dialog, so the message still shows.
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final result = await ParentAdminService.deleteParent(widget.parentId);
      navigator.pop();
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AuthColors.green,
          content: Text(
            result.kept > 0
                ? 'تم حذف ولي الأمر. الأبناء المحذوفون: ${result.deleted}، '
                      'والأبناء المرتبطون بولي أمر آخر (لم يُحذفوا): '
                      '${result.kept}.'
                : 'تم حذف ولي الأمر. الأبناء المحذوفون: ${result.deleted}.',
            textDirection: TextDirection.rtl,
          ),
        ),
      );
    } catch (error) {
      _snack(ParentAdminService.errorMessage(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final studentsById = {
      for (final student in widget.students) student.id: student.data(),
    };

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: AuthColors.page,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 760),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _parentStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const _Message('تعذر تحميل بيانات ولي الأمر.');
              }
              if (!snapshot.hasData) {
                return const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(
                    child: CircularProgressIndicator(color: AuthColors.blue),
                  ),
                );
              }
              final data = snapshot.data!.data();
              if (data == null) {
                return const _Message('تم حذف هذا الحساب.');
              }
              return _buildBody(data, studentsById);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    Map<String, dynamic> data,
    Map<String, Map<String, dynamic>> studentsById,
  ) {
    final name = textField(data, 'name');
    final email = textField(data, 'email');
    final phone = textField(data, 'phone');
    final childIds = linkedStudentIds(data);
    final childNames = [
      for (final id in childIds)
        textField(studentsById[id] ?? const {}, 'name').isEmpty
            ? 'طالب'
            : textField(studentsById[id]!, 'name'),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ---- header ----
        Container(
          padding: const EdgeInsets.fromLTRB(24, 20, 16, 20),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(bottom: BorderSide(color: AuthColors.border)),
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 26,
                backgroundColor: TripColors.blueBackground,
                child: Text(
                  nameInitials(name),
                  style: const TextStyle(
                    color: AuthColors.blue,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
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
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'ولي أمر',
                      style: TextStyle(
                        color: AuthColors.secondary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, color: AuthColors.secondary),
                tooltip: 'إغلاق',
              ),
            ],
          ),
        ),
        // ---- content ----
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.all(20),
            children: [
              _section(
                title: 'بيانات التواصل',
                icon: Icons.contact_phone_outlined,
                child: Column(
                  children: [
                    _infoRow(
                      Icons.email_outlined,
                      'البريد الإلكتروني',
                      email.isEmpty ? 'لا يوجد بريد' : ltr(email),
                    ),
                    _infoRow(
                      Icons.phone_outlined,
                      'رقم الجوال',
                      phone.isEmpty
                          ? 'لا يوجد رقم — أضفه من «تعديل»'
                          : ltr(displayPhone(phone)),
                      warning: phone.isEmpty,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _section(
                title: 'الأبناء المرتبطون (${childIds.length})',
                icon: Icons.child_care_outlined,
                child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _absencesStream,
                  builder: (context, absenceSnapshot) {
                    final absentIds = <String>{
                      for (final doc in absenceSnapshot.data?.docs ?? const [])
                        textField(doc.data(), 'studentId'),
                    };
                    return Column(
                      children: [
                        for (final id in childIds)
                          _ChildRow(
                            studentId: id,
                            student: studentsById[id],
                            busNumber:
                                widget.busNumbers[textField(
                                  studentsById[id] ?? const {},
                                  'busId',
                                )] ??
                                '',
                            absentToday: absentIds.contains(id),
                            today: _riyadhToday(),
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
        // ---- actions ----
        Container(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AuthColors.border)),
            borderRadius: BorderRadius.vertical(bottom: Radius.circular(18)),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  FilledButton.icon(
                    onPressed: _busy ? null : () => _edit(data),
                    icon: const Icon(Icons.edit_outlined, size: 19),
                    label: const Text('تعديل'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AuthColors.blue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _busy || email.isEmpty
                        ? null
                        : () => _sendPasswordLink(email),
                    icon: const Icon(Icons.lock_reset, size: 19),
                    label: const Text('إرسال رابط كلمة المرور'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AuthColors.blue,
                      side: const BorderSide(color: AuthColors.border),
                    ),
                  ),
                ],
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : () => _delete(name, childNames),
                icon: const Icon(Icons.delete_outline, size: 19),
                label: const Text('حذف ولي الأمر'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AuthColors.error,
                  side: const BorderSide(color: AuthColors.error),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _section({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuthColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AuthColors.blue, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: AuthColors.ink,
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _infoRow(
    IconData icon,
    String label,
    String value, {
    bool warning = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AuthColors.secondary),
          const SizedBox(width: 10),
          Text(
            '$label: ',
            style: const TextStyle(color: AuthColors.secondary, fontSize: 14),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                color: warning ? TripColors.warning : AuthColors.ink,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChildRow extends StatelessWidget {
  const _ChildRow({
    required this.studentId,
    required this.student,
    required this.busNumber,
    required this.absentToday,
    required this.today,
  });

  final String studentId;
  final Map<String, dynamic>? student;
  final String busNumber;
  final bool absentToday;
  final String today;

  @override
  Widget build(BuildContext context) {
    final data = student;
    if (data == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Text(
          'طالب محذوف من النظام',
          style: TextStyle(color: AuthColors.secondary),
        ),
      );
    }

    final details = [
      textField(data, 'school'),
      textField(data, 'grade'),
      busNumber.isEmpty ? 'بدون حافلة' : 'حافلة ${ltr(busNumber)}',
    ].where((value) => value.isNotEmpty).join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.child_care_outlined, color: AuthColors.blue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  textField(data, 'name').isEmpty
                      ? 'بدون اسم'
                      : textField(data, 'name'),
                  style: const TextStyle(
                    color: AuthColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  details,
                  style: const TextStyle(
                    color: AuthColors.secondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
          if (absentToday)
            TripBadge(
              style: _badge(
                'غائب اليوم',
                TripColors.warning,
                TripColors.warningBackground,
                Icons.event_busy_outlined,
              ),
            )
          else
            StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: FirebaseFirestore.instance
                  .collection('studentTransportState')
                  .doc(studentId)
                  .snapshots(),
              builder: (context, snapshot) {
                final state = snapshot.data?.data();
                final status = state != null && state['day'] == today
                    ? state['status']?.toString()
                    : null;
                return TripBadge(style: _statusBadge(status));
              },
            ),
        ],
      ),
    );
  }

  static TripBadgeStyle _badge(
    String label,
    Color foreground,
    Color background,
    IconData icon,
  ) {
    return TripBadgeStyle(
      label: label,
      foreground: foreground,
      background: background,
      icon: icon,
    );
  }

  static TripBadgeStyle _statusBadge(String? status) {
    switch (status) {
      case 'on_bus':
        return _badge(
          'في الحافلة',
          AuthColors.blue,
          TripColors.blueBackground,
          Icons.directions_bus_outlined,
        );
      case 'arrived':
        return _badge(
          'وصل المدرسة',
          AuthColors.green,
          TripColors.greenBackground,
          Icons.school_outlined,
        );
      case 'off_bus':
        return _badge(
          'نزل',
          AuthColors.green,
          TripColors.greenBackground,
          Icons.check_circle_outline,
        );
      case 'absent':
        return _badge(
          'غائب اليوم',
          TripColors.warning,
          TripColors.warningBackground,
          Icons.event_busy_outlined,
        );
    }
    return _badge(
      'لا توجد حركة اليوم',
      AuthColors.secondary,
      AuthColors.page,
      Icons.remove_circle_outline,
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AuthColors.secondary),
      ),
    );
  }
}
