import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';

class AdminAddStudentDialog extends StatefulWidget {
  const AdminAddStudentDialog({super.key, required this.schoolName});

  final String schoolName;

  @override
  State<AdminAddStudentDialog> createState() => _AdminAddStudentDialogState();
}

class _AdminAddStudentDialogState extends State<AdminAddStudentDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _numberController = TextEditingController();
  final _gradeController = TextEditingController();

  String _gender = 'male';
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nameController.dispose();
    _numberController.dispose();
    _gradeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AuthColors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AuthColors.page,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.person_add_alt_1_outlined,
                            color: AuthColors.blue,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'إضافة طالب جديد',
                            style: TextStyle(
                              color: AuthColors.ink,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'إغلاق',
                          onPressed: _isSubmitting
                              ? null
                              : () => Navigator.pop(context),
                          icon: const Icon(
                            Icons.close,
                            color: AuthColors.secondary,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'أدخل بيانات الطالب لإضافته إلى المدرسة المحددة.',
                      style: TextStyle(
                        color: AuthColors.secondary,
                        fontSize: 13,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 20),
                    _field(
                      controller: _nameController,
                      label: 'اسم الطالب',
                      hint: 'أدخل الاسم الكامل',
                      icon: Icons.person_outline,
                    ),
                    const SizedBox(height: 14),
                    _field(
                      controller: _numberController,
                      label: 'رقم الطالب',
                      hint: 'أدخل رقمًا غير مستخدم',
                      icon: Icons.badge_outlined,
                    ),
                    const SizedBox(height: 14),
                    _field(
                      controller: _gradeController,
                      label: 'الصف الدراسي',
                      hint: 'مثال: الصف الرابع الابتدائي',
                      icon: Icons.school_outlined,
                    ),
                    const SizedBox(height: 14),
                    DropdownButtonFormField<String>(
                      initialValue: _gender,
                      isExpanded: true,
                      decoration: _inputDecoration(
                        label: 'الجنس',
                        icon: Icons.wc_outlined,
                      ),
                      dropdownColor: Colors.white,
                      style: const TextStyle(
                        color: AuthColors.ink,
                        fontSize: 14,
                      ),
                      items: const [
                        DropdownMenuItem(value: 'male', child: Text('ذكر')),
                        DropdownMenuItem(value: 'female', child: Text('أنثى')),
                      ],
                      onChanged: _isSubmitting
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() {
                                  _gender = value;
                                  _errorMessage = null;
                                });
                              }
                            },
                    ),
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AuthColors.page,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AuthColors.border),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.account_balance_outlined,
                            color: AuthColors.blue,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          const Text(
                            'المدرسة:',
                            style: TextStyle(
                              color: AuthColors.secondary,
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              widget.schoolName,
                              style: const TextStyle(
                                color: AuthColors.ink,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AuthColors.errorBackground,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: AuthColors.error.withValues(alpha: 0.25),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: AuthColors.error,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: const TextStyle(
                                  color: AuthColors.error,
                                  fontSize: 13,
                                  height: 1.5,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 22),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _isSubmitting
                                ? null
                                : () => Navigator.pop(context),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AuthColors.secondary,
                              side: const BorderSide(color: AuthColors.border),
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            child: const Text('إلغاء'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: _isSubmitting ? null : _submit,
                            style: FilledButton.styleFrom(
                              backgroundColor: AuthColors.blue,
                              foregroundColor: Colors.white,
                              disabledBackgroundColor: AuthColors.border,
                              disabledForegroundColor: AuthColors.secondary,
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: _isSubmitting
                                ? const SizedBox(
                                    width: 17,
                                    height: 17,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Icon(Icons.save_outlined, size: 18),
                            label: Text(
                              _isSubmitting ? 'جارٍ الحفظ' : 'حفظ الطالب',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required String hint,
    required IconData icon,
  }) {
    return TextFormField(
      controller: controller,
      enabled: !_isSubmitting,
      textDirection: TextDirection.rtl,
      textInputAction: TextInputAction.next,
      style: const TextStyle(color: AuthColors.ink, fontSize: 14),
      cursorColor: AuthColors.blue,
      decoration: _inputDecoration(label: label, hint: hint, icon: icon),
      validator: (value) {
        if (value == null || value.trim().isEmpty) {
          return 'هذا الحقل مطلوب';
        }
        return null;
      },
      onChanged: (_) {
        if (_errorMessage != null) {
          setState(() => _errorMessage = null);
        }
      },
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    String? hint,
    required IconData icon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      labelStyle: const TextStyle(color: AuthColors.secondary, fontSize: 13),
      hintStyle: const TextStyle(color: AuthColors.secondary, fontSize: 12),
      prefixIcon: Icon(icon, color: AuthColors.secondary, size: 20),
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AuthColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AuthColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AuthColors.blue, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AuthColors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: AuthColors.error, width: 1.5),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    try {
      final callable = FirebaseFunctions.instanceFor(
        region: 'us-central1',
      ).httpsCallable('createStudent');

      final result = await callable.call<Map<String, dynamic>>({
        'name': _nameController.text.trim(),
        'school': widget.schoolName.trim(),
        'grade': _gradeController.text.trim(),
        'studentNumber': _numberController.text.trim(),
        'gender': _gender,
      });

      if (result.data['success'] != true) {
        throw Exception('لم يؤكد الخادم نجاح إضافة الطالب.');
      }

      if (!mounted) return;

      Navigator.pop(context, true);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AuthColors.green,
          content: Text('تمت إضافة الطالب بنجاح'),
        ),
      );
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;

      final message = switch (error.code) {
        'already-exists' => 'رقم الطالب مسجل مسبقًا في هذه المدرسة.',
        'permission-denied' => 'ليس لديك صلاحية إضافة الطلاب.',
        'unauthenticated' => 'انتهت جلسة تسجيل الدخول. سجّل الدخول مجددًا.',
        'invalid-argument' => 'بيانات الطالب غير مكتملة أو غير صحيحة.',
        'unavailable' =>
          'الخدمة غير متاحة حاليًا. تحقق من الاتصال وحاول مجددًا.',
        'deadline-exceeded' => 'استغرق الحفظ وقتًا طويلًا. حاول مجددًا.',
        'failed-precondition' => 'تعذر إكمال العملية بسبب متطلبات غير مستوفاة.',
        _ =>
          error.message?.trim().isNotEmpty == true
              ? 'تعذر الحفظ: ${error.message}'
              : 'تعذر حفظ الطالب (${error.code}).',
      };

      setState(() {
        _errorMessage = message;
      });
    } catch (error) {
      if (!mounted) return;

      setState(() {
        _errorMessage = 'حدث خطأ أثناء حفظ الطالب. التفاصيل: $error';
      });
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }
}
