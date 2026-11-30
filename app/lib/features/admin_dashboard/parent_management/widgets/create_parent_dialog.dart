import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../parent_admin_service.dart';
import '../parent_info.dart';

/// Add a new parent (kept for existing callers). See [ParentFormDialog].
class CreateParentDialog extends StatelessWidget {
  const CreateParentDialog({super.key, required this.students});

  final List<QueryDocumentSnapshot<Map<String, dynamic>>> students;

  @override
  Widget build(BuildContext context) {
    return ParentFormDialog(students: students);
  }
}

/// Create or edit a parent: name, sign-in email, mandatory Saudi
/// mobile number and the linked children (searchable list).
///
/// Create: pops 'created' or 'created_no_email'.
/// Edit:   pops 'updated'.
class ParentFormDialog extends StatefulWidget {
  const ParentFormDialog({
    super.key,
    required this.students,
    this.parentId,
    this.initialData,
  });

  final List<QueryDocumentSnapshot<Map<String, dynamic>>> students;

  /// Set when editing an existing parent.
  final String? parentId;
  final Map<String, dynamic>? initialData;

  bool get isEdit => parentId != null;

  @override
  State<ParentFormDialog> createState() => _ParentFormDialogState();
}

class _ParentFormDialogState extends State<ParentFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;
  final _search = TextEditingController();
  late final Set<String> _selected;

  bool _loading = false;
  bool _accountCreated = false;
  String? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    final data = widget.initialData ?? const <String, dynamic>{};
    _name = TextEditingController(text: textField(data, 'name'));
    _email = TextEditingController(text: textField(data, 'email'));
    _phone = TextEditingController(
      text: displayPhone(textField(data, 'phone')),
    );
    _selected = linkedStudentIds(data).toSet();
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_accountCreated) {
      if (!(_formKey.currentState?.validate() ?? false)) return;
      if (_selected.isEmpty) {
        setState(() => _error = 'يرجى اختيار طالب واحد على الأقل.');
        return;
      }
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final email = _email.text.trim().toLowerCase();

    try {
      if (widget.isEdit) {
        await ParentAdminService.updateParent(
          parentId: widget.parentId!,
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          email: email,
          studentIds: _selected.toList(),
        );
        if (mounted) Navigator.of(context).pop('updated');
        return;
      }

      if (!_accountCreated) {
        await ParentAdminService.createParent(
          name: _name.text.trim(),
          email: email,
          phone: _phone.text.trim(),
          studentIds: _selected.toList(),
        );
        _accountCreated = true;
      }

      try {
        await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
        if (mounted) Navigator.of(context).pop('created');
      } on FirebaseAuthException {
        if (mounted) Navigator.of(context).pop('created_no_email');
      }
    } catch (error) {
      if (mounted) {
        setState(() => _error = ParentAdminService.errorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _decoration(String label, {String? hint, IconData? icon}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: icon == null
          ? null
          : Icon(icon, color: AuthColors.secondary, size: 20),
      labelStyle: const TextStyle(color: AuthColors.secondary),
      filled: true,
      fillColor: AuthColors.page,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AuthColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AuthColors.border),
      ),
    );
  }

  List<QueryDocumentSnapshot<Map<String, dynamic>>> get _visibleStudents {
    final query = _query.trim().toLowerCase();
    final list = widget.students.where((student) {
      if (query.isEmpty) return true;
      final data = student.data();
      return textField(data, 'name').toLowerCase().contains(query) ||
          textField(data, 'school').toLowerCase().contains(query);
    }).toList();
    // Selected children first, then alphabetical.
    list.sort((a, b) {
      final selectedA = _selected.contains(a.id) ? 0 : 1;
      final selectedB = _selected.contains(b.id) ? 0 : 1;
      if (selectedA != selectedB) return selectedA - selectedB;
      return textField(a.data(), 'name').compareTo(textField(b.data(), 'name'));
    });
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final locked = _loading || _accountCreated;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(
          widget.isEdit ? 'تعديل بيانات ولي الأمر' : 'إضافة ولي أمر',
          style: const TextStyle(
            color: AuthColors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextFormField(
                    controller: _name,
                    enabled: !locked,
                    maxLength: 150,
                    style: const TextStyle(color: AuthColors.ink),
                    decoration: _decoration(
                      'اسم ولي الأمر',
                      icon: Icons.person_outline,
                    ).copyWith(counterText: ''),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'يرجى إدخال الاسم.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _email,
                    enabled: !locked,
                    keyboardType: TextInputType.emailAddress,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: AuthColors.ink),
                    decoration: _decoration(
                      widget.isEdit
                          ? 'البريد الإلكتروني (يُستخدم لتسجيل الدخول)'
                          : 'البريد الإلكتروني',
                      icon: Icons.email_outlined,
                    ),
                    validator: (value) {
                      final email = value?.trim() ?? '';
                      return RegExp(
                            r'^[^\s@]+@[^\s@]+\.[^\s@]+$',
                          ).hasMatch(email)
                          ? null
                          : 'يرجى إدخال بريد إلكتروني صحيح.';
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _phone,
                    enabled: !locked,
                    keyboardType: TextInputType.phone,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(color: AuthColors.ink),
                    decoration: _decoration(
                      'رقم الجوال',
                      hint: '05XXXXXXXX',
                      icon: Icons.phone_outlined,
                    ),
                    validator: (value) =>
                        ParentAdminService.isValidPhone(value ?? '')
                        ? null
                        : 'أدخل رقم جوال سعودي صحيح يبدأ بـ 05.',
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'الأبناء المرتبطون (${_selected.length})',
                    style: const TextStyle(
                      color: AuthColors.ink,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _search,
                    enabled: !locked,
                    style: const TextStyle(color: AuthColors.ink),
                    onChanged: (value) => setState(() => _query = value),
                    decoration: _decoration(
                      'ابحث باسم الطالب أو المدرسة',
                      icon: Icons.search,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 260),
                    decoration: BoxDecoration(
                      border: Border.all(color: AuthColors.border),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final student in _visibleStudents)
                          CheckboxListTile(
                            value: _selected.contains(student.id),
                            activeColor: AuthColors.blue,
                            dense: true,
                            title: Text(
                              textField(student.data(), 'name').isEmpty
                                  ? 'بدون اسم'
                                  : textField(student.data(), 'name'),
                              style: const TextStyle(color: AuthColors.ink),
                            ),
                            subtitle: Text(
                              [
                                textField(student.data(), 'school'),
                                textField(student.data(), 'grade'),
                              ].where((v) => v.isNotEmpty).join(' · '),
                              style: const TextStyle(
                                color: AuthColors.secondary,
                              ),
                            ),
                            onChanged: locked
                                ? null
                                : (checked) => setState(() {
                                    if (checked == true) {
                                      _selected.add(student.id);
                                    } else {
                                      _selected.remove(student.id);
                                    }
                                  }),
                          ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(color: AuthColors.error),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: _loading ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: _loading ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: AuthColors.blue,
              foregroundColor: Colors.white,
            ),
            child: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    widget.isEdit
                        ? 'حفظ التعديلات'
                        : _accountCreated
                        ? 'إعادة إرسال رسالة تعيين كلمة المرور'
                        : 'إنشاء الحساب',
                  ),
          ),
        ],
      ),
    );
  }
}
