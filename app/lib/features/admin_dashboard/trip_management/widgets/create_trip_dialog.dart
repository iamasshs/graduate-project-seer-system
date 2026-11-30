import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../services/admin_trip_service.dart';
import '../trip_labels.dart';

/// Dialog for creating a scheduled trip.
///
/// Driver and school are read-only: the backend always takes them from the
/// selected bus, so the trip stays consistent with the driver and parent
/// apps (trip.driverUid == bus.driverId).
class CreateTripDialog extends StatefulWidget {
  const CreateTripDialog({super.key});

  @override
  State<CreateTripDialog> createState() => _CreateTripDialogState();
}

class _CreateTripDialogState extends State<CreateTripDialog> {
  static const int _maxDaysAhead = 30;

  final _formKey = GlobalKey<FormState>();

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _busesStream =
      FirebaseFirestore.instance.collection('buses').snapshots();

  String? _busId;
  String _direction = 'to_school';
  late DateTime _day = _riyadhToday();
  TimeOfDay _time = const TimeOfDay(hour: 6, minute: 30);
  bool _isSubmitting = false;

  /// Today's calendar date in Riyadh (UTC+3, no daylight saving).
  /// The backend checks the same rule with the server clock.
  static DateTime _riyadhToday() {
    final riyadhNow = DateTime.now().toUtc().add(const Duration(hours: 3));
    return DateTime(riyadhNow.year, riyadhNow.month, riyadhNow.day);
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  String get _dayValue => '${_day.year}-${_two(_day.month)}-${_two(_day.day)}';

  String get _timeValue => '${_two(_time.hour)}:${_two(_time.minute)}';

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
        title: const Text(
          'إنشاء رحلة جديدة',
          style: TextStyle(
            color: AuthColors.ink,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(
          width: 460,
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _busesStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text(
                  'تعذر تحميل قائمة الحافلات',
                  style: TextStyle(color: AuthColors.error),
                );
              }
              if (!snapshot.hasData) {
                return const LinearProgressIndicator(
                  color: AuthColors.blue,
                  backgroundColor: AuthColors.border,
                );
              }

              final buses = [...snapshot.data!.docs]
                ..sort((a, b) {
                  final aNumber = a.data()['busNumber']?.toString() ?? '';
                  final bNumber = b.data()['busNumber']?.toString() ?? '';
                  return aNumber.compareTo(bNumber);
                });

              QueryDocumentSnapshot<Map<String, dynamic>>? selectedBus;
              for (final bus in buses) {
                if (bus.id == _busId) selectedBus = bus;
              }

              return Form(
                key: _formKey,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (buses.isEmpty)
                        const Text(
                          'لا توجد حافلات مسجلة. أضف حافلة أولاً.',
                          style: TextStyle(color: AuthColors.secondary),
                        )
                      else
                        _buildBusDropdown(buses, selectedBus),
                      if (selectedBus != null) ...[
                        const SizedBox(height: 12),
                        _BusInfoCard(bus: selectedBus),
                      ],
                      const SizedBox(height: 12),
                      _buildDirectionDropdown(),
                      const SizedBox(height: 12),
                      _pickerTile(
                        icon: Icons.calendar_today_outlined,
                        label: 'تاريخ الرحلة',
                        value: _dayValue,
                        onTap: _pickDay,
                      ),
                      const SizedBox(height: 12),
                      _pickerTile(
                        icon: Icons.schedule_outlined,
                        label: 'الوقت المجدول',
                        value: _timeValue,
                        onTap: _pickTime,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'السائق والمدرسة يُحدَّدان تلقائياً من بيانات '
                        'الحافلة. ستُنشأ الرحلة بحالة "لم تبدأ".',
                        style: TextStyle(
                          color: AuthColors.secondary,
                          fontSize: 12,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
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
                : const Text(
                    'إنشاء الرحلة',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusDropdown(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> buses,
    QueryDocumentSnapshot<Map<String, dynamic>>? selectedBus,
  ) {
    return DropdownButtonFormField<String>(
      initialValue: selectedBus?.id,
      isExpanded: true,
      decoration: _inputDecoration('الحافلة'),
      style: const TextStyle(color: AuthColors.ink, fontSize: 14),
      dropdownColor: Colors.white,
      items: [
        for (final bus in buses)
          DropdownMenuItem<String>(
            value: bus.id,
            child: Text(_busLabel(bus.data()), overflow: TextOverflow.ellipsis),
          ),
      ],
      validator: (value) {
        if (value == null) return 'اختر الحافلة';
        final bus = buses.where((item) => item.id == value);
        if (bus.isEmpty) return 'اختر الحافلة';
        if (!_busIsReady(bus.first.data())) {
          return 'أكمل بيانات الحافلة والسائق أولاً';
        }
        return null;
      },
      onChanged: _isSubmitting
          ? null
          : (value) => setState(() => _busId = value),
    );
  }

  Widget _buildDirectionDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _direction,
      decoration: _inputDecoration('اتجاه الرحلة'),
      style: const TextStyle(color: AuthColors.ink, fontSize: 14),
      dropdownColor: Colors.white,
      items: [
        for (final direction in const ['to_school', 'to_home'])
          DropdownMenuItem<String>(
            value: direction,
            child: Text(tripDirectionLabel(direction)),
          ),
      ],
      onChanged: _isSubmitting
          ? null
          : (value) {
              if (value != null) setState(() => _direction = value);
            },
    );
  }

  Widget _pickerTile({
    required IconData icon,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: _isSubmitting ? null : onTap,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: _inputDecoration(
          label,
        ).copyWith(suffixIcon: Icon(icon, color: AuthColors.secondary)),
        child: Text(
          value,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          style: const TextStyle(color: AuthColors.ink, fontSize: 14),
        ),
      ),
    );
  }

  Future<void> _pickDay() async {
    final today = _riyadhToday();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day.isBefore(today) ? today : _day,
      firstDate: today,
      lastDate: today.add(const Duration(days: _maxDaysAhead)),
      helpText: 'اختر تاريخ الرحلة',
      cancelText: 'إلغاء',
      confirmText: 'تأكيد',
    );
    if (picked != null && mounted) {
      setState(() => _day = picked);
    }
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time,
      helpText: 'اختر الوقت المجدول',
      cancelText: 'إلغاء',
      confirmText: 'تأكيد',
      builder: (context, child) {
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
    if (picked != null && mounted) {
      setState(() => _time = picked);
    }
  }

  static String _busLabel(Map<String, dynamic> data) {
    final number = data['busNumber']?.toString().trim() ?? '';
    final school = data['school']?.toString().trim() ?? '';
    final title = number.isEmpty ? 'حافلة دون رقم' : 'الحافلة $number';
    return school.isEmpty ? title : '$title — $school';
  }

  static bool _busIsReady(Map<String, dynamic> data) {
    final school = data['school']?.toString().trim() ?? '';
    final driverId = data['driverId']?.toString().trim() ?? '';
    final gender = data['gender']?.toString();
    return school.isNotEmpty &&
        driverId.isNotEmpty &&
        (gender == 'male' || gender == 'female');
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final busId = _busId;
    if (busId == null) return;

    setState(() => _isSubmitting = true);

    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final result = await AdminTripService.createTrip(
        busId: busId,
        day: _dayValue,
        direction: _direction,
        scheduledTime: _timeValue,
      );

      if (!mounted) return;
      navigator.pop(true);

      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AuthColors.green,
          content: Text(
            'تم إنشاء الرحلة بنجاح '
            '(${result.expectedStudentCount} طالب مسند للحافلة)',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;

      final message = switch (error.code) {
        'already-exists' => 'توجد رحلة بنفس الحافلة والتاريخ والاتجاه مسبقًا',
        'failed-precondition' =>
          'تحقق من اكتمال بيانات الحافلة وأن لها سائقًا صالحًا',
        'permission-denied' => 'ليست لديك صلاحية إنشاء الرحلات',
        'unauthenticated' => 'يرجى تسجيل الدخول مرة أخرى',
        'invalid-argument' =>
          'يرجى التحقق من التاريخ (اليوم حتى 30 يومًا) والوقت والاتجاه',
        'not-found' => 'تعذر العثور على الحافلة المختارة',
        _ => 'تعذر إنشاء الرحلة. حاول مرة أخرى',
      };

      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AuthColors.error,
          content: Text(message, style: const TextStyle(color: Colors.white)),
        ),
      );
    } catch (_) {
      if (!mounted) return;

      messenger.showSnackBar(
        const SnackBar(
          backgroundColor: AuthColors.error,
          content: Text(
            'حدث خطأ غير متوقع أثناء إنشاء الرحلة',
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
}

/// Read-only summary of the selected bus: school, category, and driver.
class _BusInfoCard extends StatelessWidget {
  const _BusInfoCard({required this.bus});

  final QueryDocumentSnapshot<Map<String, dynamic>> bus;

  @override
  Widget build(BuildContext context) {
    final data = bus.data();
    final school = data['school']?.toString().trim() ?? '';
    final gender = data['gender']?.toString();
    final driverId = data['driverId']?.toString().trim() ?? '';
    final genderLabel = gender == 'male'
        ? 'بنين'
        : gender == 'female'
        ? 'بنات'
        : 'غير محددة';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AuthColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row('المدرسة', school.isEmpty ? 'غير متوفرة' : school),
          _row('الفئة', genderLabel),
          if (driverId.isEmpty)
            const Text(
              'لا يوجد سائق مسند لهذه الحافلة. أسند سائقًا من '
              'إدارة الحافلات قبل إنشاء رحلة.',
              style: TextStyle(color: AuthColors.error, fontSize: 13),
            )
          else
            FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              future: FirebaseFirestore.instance
                  .collection('users')
                  .doc(driverId)
                  .get(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return _row('السائق', 'جاري التحميل...');
                }
                final name =
                    snapshot.data?.data()?['name']?.toString().trim() ?? '';
                return _row(
                  'السائق',
                  name.isEmpty ? 'تعذر تحميل اسم السائق' : name,
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          color: AuthColors.ink,
          fontSize: 14,
          height: 1.5,
        ),
      ),
    );
  }
}
