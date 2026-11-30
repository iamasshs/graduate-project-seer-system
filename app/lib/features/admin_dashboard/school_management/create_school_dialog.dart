import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import 'school_admin_service.dart';

/// Registers a new school: name, stage and (optional) district.
/// Pops `true` when the school was created.
class CreateSchoolDialog extends StatefulWidget {
  const CreateSchoolDialog({super.key});

  @override
  State<CreateSchoolDialog> createState() => _CreateSchoolDialogState();
}

class _CreateSchoolDialogState extends State<CreateSchoolDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _district = TextEditingController();
  String _stage = 'primary';
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _district.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_loading || !_formKey.currentState!.validate()) return;

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await SchoolAdminService.createSchool(
        name: _name.text,
        stage: _stage,
        district: _district.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() => _error = SchoolAdminService.errorMessage(error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  InputDecoration _decoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, color: AuthColors.secondary, size: 20),
      labelStyle: const TextStyle(color: AuthColors.secondary),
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            CircleAvatar(
              backgroundColor: AuthColors.page,
              child: Icon(Icons.add_business_outlined, color: AuthColors.blue),
            ),
            SizedBox(width: 12),
            Text(
              'إضافة مدرسة',
              style: TextStyle(
                color: AuthColors.ink,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'سجّل المدرسة لتتمكن من إضافة طلابها وحافلاتها. '
                  'يجب أن يكون الاسم مطابقاً للاسم الرسمي للمدرسة.',
                  style: TextStyle(color: AuthColors.secondary, height: 1.5),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _name,
                  enabled: !_loading,
                  maxLength: 120,
                  style: const TextStyle(color: AuthColors.ink),
                  decoration: _decoration('اسم المدرسة', Icons.school_outlined),
                  validator: (value) => (value ?? '').trim().length < 3
                      ? 'يرجى إدخال اسم المدرسة.'
                      : null,
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _stage,
                  style: const TextStyle(color: AuthColors.ink, fontSize: 14),
                  decoration: _decoration(
                    'المرحلة الدراسية',
                    Icons.stairs_outlined,
                  ),
                  items: [
                    for (final entry in SchoolAdminService.stages.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: _loading
                      ? null
                      : (value) => setState(() => _stage = value ?? _stage),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _district,
                  enabled: !_loading,
                  maxLength: 100,
                  style: const TextStyle(color: AuthColors.ink),
                  decoration: _decoration(
                    'الحي (اختياري)',
                    Icons.location_city_outlined,
                  ),
                ),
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
        actionsPadding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
        actions: [
          TextButton(
            onPressed: _loading ? null : () => Navigator.of(context).pop(),
            child: const Text('إلغاء'),
          ),
          FilledButton.icon(
            onPressed: _loading ? null : _save,
            style: FilledButton.styleFrom(backgroundColor: AuthColors.blue),
            icon: _loading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.save_outlined),
            label: const Text('حفظ المدرسة'),
          ),
        ],
      ),
    );
  }
}
