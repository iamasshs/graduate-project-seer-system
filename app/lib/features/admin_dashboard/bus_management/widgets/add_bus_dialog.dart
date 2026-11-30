import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../services/admin_bus_service.dart';

class AddBusDialog extends StatefulWidget {
  final QueryDocumentSnapshot<Map<String, dynamic>>? bus;

  const AddBusDialog({super.key, this.bus});

  @override
  State<AddBusDialog> createState() => _AddBusDialogState();
}

class _AddBusDialogState extends State<AddBusDialog> {
  final _formKey = GlobalKey<FormState>();
  final _busNumberController = TextEditingController();
  final _schoolController = TextEditingController();
  final _routeController = TextEditingController();

  String _gender = 'male';
  String? _driverId;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();

    final bus = widget.bus;

    if (bus != null) {
      final data = bus.data();

      _busNumberController.text = data['busNumber']?.toString() ?? '';

      _schoolController.text = data['school']?.toString() ?? '';

      _routeController.text = data['route']?.toString() ?? '';

      final gender = data['gender']?.toString();

      if (gender == 'male' || gender == 'female') {
        _gender = gender!;
      }

      final driverId = data['driverId']?.toString().trim();

      _driverId = driverId == null || driverId.isEmpty ? null : driverId;
    }
  }

  @override
  void dispose() {
    _busNumberController.dispose();
    _schoolController.dispose();
    _routeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
          widget.bus == null ? 'إضافة حافلة جديدة' : 'تعديل بيانات الحافلة',
          style: const TextStyle(
            color: AuthColors.ink,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(
          width: 440,
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _field(_busNumberController, 'رقم الحافلة'),
                  _buildSchoolDropdown(),
                  _field(_routeController, 'مسار الحافلة'),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _gender,
                    decoration: _inputDecoration('الفئة'),
                    style: const TextStyle(color: AuthColors.ink, fontSize: 14),
                    dropdownColor: Colors.white,
                    items: const [
                      DropdownMenuItem(value: 'male', child: Text('بنين')),
                      DropdownMenuItem(value: 'female', child: Text('بنات')),
                    ],
                    onChanged: _isSubmitting
                        ? null
                        : (value) {
                            if (value != null) {
                              setState(() => _gender = value);
                            }
                          },
                  ),
                  const SizedBox(height: 12),
                  _buildDriverDropdown(),
                ],
              ),
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
        actions: [
          TextButton(
            onPressed: _isSubmitting ? null : () => Navigator.pop(context),
            style: TextButton.styleFrom(foregroundColor: AuthColors.secondary),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: _isSubmitting ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: AuthColors.blue,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 19,
                    height: 19,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    widget.bus == null ? 'حفظ الحافلة' : 'حفظ التعديلات',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _field(TextEditingController controller, String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        enabled: !_isSubmitting,
        style: const TextStyle(color: AuthColors.ink, fontSize: 14),
        decoration: _inputDecoration(label),
        validator: (value) {
          if (value == null || value.trim().isEmpty) {
            return 'هذا الحقل مطلوب';
          }
          return null;
        },
      ),
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AuthColors.secondary),
      floatingLabelStyle: const TextStyle(
        color: AuthColors.blue,
        fontWeight: FontWeight.w600,
      ),
      filled: true,
      fillColor: AuthColors.page,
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
      errorStyle: const TextStyle(color: AuthColors.error, fontSize: 12),
    );
  }

  static String _normalizeSchool(Object? value) =>
      (value?.toString() ?? '').trim().replaceAll(RegExp(r'\s+'), ' ');

  /// School picker: registered schools plus schools known from student
  /// records (same list as the Schools page). Picking from a list prevents
  /// spelling mistakes that would detach the bus from its students. When
  /// editing, the bus's current school is always kept as an option.
  Widget _buildSchoolDropdown() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('schools').snapshots(),
      builder: (context, schoolsSnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance.collection('students').snapshots(),
          builder: (context, studentsSnapshot) {
            if (studentsSnapshot.hasError) {
              return const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'تعذر تحميل قائمة المدارس',
                  style: TextStyle(color: AuthColors.error, fontSize: 13),
                ),
              );
            }

            if (!studentsSnapshot.hasData ||
                (!schoolsSnapshot.hasData && !schoolsSnapshot.hasError)) {
              return const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: LinearProgressIndicator(
                  color: AuthColors.blue,
                  backgroundColor: AuthColors.border,
                ),
              );
            }

            final names = <String, String>{};
            void add(Object? raw) {
              final name = _normalizeSchool(raw);
              if (name.isNotEmpty) names.putIfAbsent(name, () => name);
            }

            if (!schoolsSnapshot.hasError) {
              for (final doc in schoolsSnapshot.data!.docs) {
                add(doc.data()['name']);
              }
            }
            for (final doc in studentsSnapshot.data!.docs) {
              add(doc.data()['school']);
            }

            // Keep the bus's current school exactly as stored.
            final current = _schoolController.text;
            final currentKey = _normalizeSchool(current);
            if (currentKey.isNotEmpty) names[currentKey] = current;

            final options = names.entries.toList()
              ..sort((a, b) => a.key.compareTo(b.key));

            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: DropdownButtonFormField<String>(
                initialValue: currentKey.isEmpty ? null : current,
                isExpanded: true,
                decoration: _inputDecoration('المدرسة').copyWith(
                  helperText: options.isEmpty
                      ? 'أضف المدرسة أولاً من قسم «المدارس».'
                      : 'لا تجد المدرسة؟ أضفها أولاً من قسم «المدارس».',
                  helperStyle: const TextStyle(
                    color: AuthColors.secondary,
                    fontSize: 12,
                  ),
                ),
                style: const TextStyle(color: AuthColors.ink, fontSize: 14),
                dropdownColor: Colors.white,
                items: [
                  for (final option in options)
                    DropdownMenuItem<String>(
                      value: option.value,
                      child: Text(
                        option.value,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                validator: (value) => value == null || value.trim().isEmpty
                    ? 'يرجى اختيار المدرسة'
                    : null,
                onChanged: _isSubmitting
                    ? null
                    : (value) => _schoolController.text = value ?? '',
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildDriverDropdown() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: 'driver')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Align(
            alignment: Alignment.centerRight,
            child: Text(
              'تعذر تحميل قائمة السائقين',
              style: TextStyle(color: AuthColors.error, fontSize: 13),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const LinearProgressIndicator(
            color: AuthColors.blue,
            backgroundColor: AuthColors.border,
          );
        }

        final drivers = snapshot.data!.docs
          ..sort((a, b) {
            final aName = a.data()['name'] as String? ?? '';
            final bName = b.data()['name'] as String? ?? '';
            return aName.compareTo(bName);
          });

        final availableIds = drivers.map((driver) => driver.id).toSet();

        final selectedDriverId =
            _driverId != null && availableIds.contains(_driverId)
            ? _driverId
            : null;

        return DropdownButtonFormField<String?>(
          initialValue: selectedDriverId,
          decoration: _inputDecoration('السائق (اختياري)'),
          style: const TextStyle(color: AuthColors.ink, fontSize: 14),
          dropdownColor: Colors.white,
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('دون سائق'),
            ),
            ...drivers.map((driver) {
              final name = (driver.data()['name'] as String? ?? '').trim();

              return DropdownMenuItem<String?>(
                value: driver.id,
                child: Text(
                  name.isEmpty ? 'سائق دون اسم' : name,
                  overflow: TextOverflow.ellipsis,
                ),
              );
            }),
          ],
          onChanged: _isSubmitting
              ? null
              : (value) => setState(() => _driverId = value),
        );
      },
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    final existingBus = widget.bus;
    final isEditing = existingBus != null;

    try {
      if (isEditing) {
        await AdminBusService.updateBus(
          busId: existingBus.id,
          busNumber: _busNumberController.text,
          school: _schoolController.text,
          route: _routeController.text,
          gender: _gender,
          driverId: _driverId,
        );
      } else {
        await AdminBusService.createBus(
          busNumber: _busNumberController.text,
          school: _schoolController.text,
          route: _routeController.text,
          gender: _gender,
          driverId: _driverId,
        );
      }

      if (!mounted) return;

      Navigator.pop(context, true);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AuthColors.green,
          content: Text(
            isEditing
                ? 'تم تحديث بيانات الحافلة بنجاح'
                : 'تمت إضافة الحافلة بنجاح',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;

      final message = switch (error.code) {
        'already-exists' => 'رقم الحافلة مسجل مسبقًا',
        'failed-precondition' =>
          'تعذر تنفيذ العملية بسبب تعارض في بيانات السائق أو الفئة',
        'permission-denied' => 'ليست لديك صلاحية تنفيذ هذه العملية',
        'unauthenticated' => 'يرجى تسجيل الدخول مرة أخرى',
        'invalid-argument' => 'يرجى التحقق من بيانات الحافلة',
        'not-found' => 'تعذر العثور على الحافلة أو السائق المختار',
        _ => 'تعذر حفظ بيانات الحافلة. حاول مرة أخرى',
      };

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AuthColors.error,
          content: Text(message, style: const TextStyle(color: Colors.white)),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          backgroundColor: AuthColors.error,
          content: Text(
            'حدث خطأ غير متوقع أثناء حفظ بيانات الحافلة',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }
}
