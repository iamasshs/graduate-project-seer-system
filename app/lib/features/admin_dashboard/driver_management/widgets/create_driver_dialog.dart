import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../../parent_management/parent_info.dart';
import '../services/admin_driver_service.dart';

/// Add a new driver (kept for existing callers). See [DriverFormDialog].
class CreateDriverDialog extends StatelessWidget {
  const CreateDriverDialog({super.key});

  @override
  Widget build(BuildContext context) => const DriverFormDialog();
}

/// Create or edit a driver: name, sign-in email and Saudi mobile number.
///
/// Create: pops 'created' or 'created_no_email'.
/// Edit:   pops 'updated'.
class DriverFormDialog extends StatefulWidget {
  const DriverFormDialog({super.key, this.driverId, this.initialData});

  final String? driverId;
  final Map<String, dynamic>? initialData;

  bool get isEdit => driverId != null;

  @override
  State<DriverFormDialog> createState() => _DriverFormDialogState();
}

class _DriverFormDialogState extends State<DriverFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _email;
  late final TextEditingController _phone;

  bool _loading = false;
  bool _accountCreated = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final data = widget.initialData ?? const <String, dynamic>{};
    _name = TextEditingController(text: textField(data, 'name'));
    _email = TextEditingController(text: textField(data, 'email'));
    _phone = TextEditingController(
      text: displayPhone(textField(data, 'phone')),
    );
  }

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_accountCreated && !_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    final email = _email.text.trim().toLowerCase();

    try {
      if (widget.isEdit) {
        await AdminDriverService.updateDriver(
          driverId: widget.driverId!,
          name: _name.text,
          phone: _phone.text,
          email: email,
        );
        if (mounted) Navigator.of(context).pop('updated');
        return;
      }

      if (!_accountCreated) {
        await AdminDriverService.createDriver(
          name: _name.text,
          email: email,
          phone: _phone.text,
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
        setState(() => _error = AdminDriverService.errorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _decoration(String label, IconData icon, {String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, color: AuthColors.secondary, size: 20),
      labelStyle: const TextStyle(color: AuthColors.secondary),
      floatingLabelStyle: const TextStyle(
        color: AuthColors.blue,
        fontWeight: FontWeight.w600,
      ),
      filled: true,
      fillColor: AuthColors.page,
      counterText: '',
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
      errorStyle: const TextStyle(color: AuthColors.error, fontSize: 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    final locked = _loading || _accountCreated;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AuthColors.border),
        ),
        title: Text(
          widget.isEdit ? 'تعديل بيانات السائق' : 'إضافة سائق',
          style: const TextStyle(
            color: AuthColors.ink,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Form(
              key: _formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _name,
                    enabled: !locked,
                    maxLength: 150,
                    style: const TextStyle(color: AuthColors.ink),
                    decoration: _decoration('اسم السائق', Icons.person_outline),
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'يرجى إدخال اسم السائق.'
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
                      Icons.email_outlined,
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
                      Icons.phone_outlined,
                      hint: '05XXXXXXXX',
                    ),
                    validator: (value) =>
                        AdminDriverService.isValidPhone(value ?? '')
                        ? null
                        : 'يرجى إدخال رقم جوال سعودي صحيح '
                              '(مثل 0551234567).',
                  ),
                  if (!widget.isEdit) ...[
                    const SizedBox(height: 12),
                    const Text(
                      'سيصل إلى السائق بريد لتعيين كلمة المرور بنفسه.',
                      style: TextStyle(
                        color: AuthColors.secondary,
                        fontSize: 12,
                      ),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AuthColors.errorBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        _error!,
                        style: const TextStyle(color: AuthColors.error),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
        actions: [
          TextButton(
            onPressed: _loading ? null : () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(foregroundColor: AuthColors.secondary),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            onPressed: _loading ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: AuthColors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            icon: _loading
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
              widget.isEdit
                  ? 'حفظ التغييرات'
                  : _accountCreated
                  ? 'إعادة إرسال رسالة كلمة المرور'
                  : 'إنشاء الحساب',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }
}
