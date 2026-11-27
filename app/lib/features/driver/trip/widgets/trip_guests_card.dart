import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../../../admin_dashboard/trip_management/trip_labels.dart';
import '../../services/driver_trip_service.dart';
import '../../widgets/driver_ui.dart';

/// First-time / one-time students (no wristband) for the active trip.
/// The driver records their boarding and, because they have no wristband,
/// their getting off. Both go through Cloud Functions and change the trip
/// counts, so the tally rule still blocks completion while a guest is on
/// the bus. This is not a replacement for normal student registration.
class TripGuestsCard extends StatefulWidget {
  const TripGuestsCard({
    super.key,
    required this.tripId,
    required this.phase,
    required this.guests,
  });

  final String tripId;
  final String? phase;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> guests;

  @override
  State<TripGuestsCard> createState() => _TripGuestsCardState();
}

class _TripGuestsCardState extends State<TripGuestsCard> {
  String? _busyGuestId;
  bool _adding = false;

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, textDirection: TextDirection.rtl),
        backgroundColor: error ? AuthColors.error : AuthColors.green,
      ),
    );
  }

  Future<void> _addGuest() async {
    final input = await showDialog<_GuestInput>(
      context: context,
      builder: (_) => const _AddGuestDialog(),
    );
    if (input == null || !mounted) return;

    setState(() => _adding = true);
    try {
      await DriverTripService.recordGuestBoarding(
        tripId: widget.tripId,
        name: input.name,
        school: input.school,
        grade: input.grade,
        stop: input.stop,
      );
      _showMessage('تم تسجيل صعود ${input.name}.');
    } catch (error) {
      _showMessage(DriverTripService.errorMessage(error), error: true);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _alight(String guestId, String name) async {
    final confirmed = await showDriverConfirmDialog(
      context,
      title: 'تسجيل النزول',
      confirmLabel: 'تأكيد النزول',
      confirmColor: AuthColors.green,
      content: Text('هل نزل «$name» من الحافلة؟'),
    );
    if (!confirmed || !mounted) return;

    setState(() => _busyGuestId = guestId);
    try {
      await DriverTripService.recordGuestAlighting(
        tripId: widget.tripId,
        guestId: guestId,
      );
      _showMessage('تم تسجيل نزول $name.');
    } catch (error) {
      _showMessage(DriverTripService.errorMessage(error), error: true);
    } finally {
      if (mounted) setState(() => _busyGuestId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = widget.phase != 'arrived';

    return DriverCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DriverCardTitle('طلاب لأول مرة'),
          const SizedBox(height: 4),
          const Text(
            'لطالب يركب بدون سوار. يُحتسب في عدد الصعود والنزول.',
            style: TextStyle(color: AuthColors.secondary, fontSize: 13),
          ),
          for (final guest in widget.guests) _buildGuestRow(guest),
          const SizedBox(height: 12),
          if (canAdd)
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton.icon(
                onPressed: _adding ? null : _addGuest,
                icon: _adding
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('إضافة طالب لأول مرة'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AuthColors.blue,
                  side: const BorderSide(color: AuthColors.blue),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            )
          else
            const Text(
              'لا يمكن إضافة طالب جديد بعد الوصول.',
              style: TextStyle(color: AuthColors.secondary, fontSize: 13),
            ),
        ],
      ),
    );
  }

  Widget _buildGuestRow(QueryDocumentSnapshot<Map<String, dynamic>> guest) {
    final data = guest.data();
    final name = (data['name'] ?? '').toString().trim();
    final school = (data['school'] ?? '').toString().trim();
    final onBus = data['status'] == 'on_bus';
    final busy = _busyGuestId == guest.id;

    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'طالب' : name,
                  style: const TextStyle(
                    color: AuthColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (school.isNotEmpty)
                  Text(
                    school,
                    style: const TextStyle(
                      color: AuthColors.secondary,
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
          ),
          if (onBus)
            FilledButton(
              onPressed: busy || _busyGuestId != null
                  ? null
                  : () => _alight(guest.id, name),
              style: FilledButton.styleFrom(
                backgroundColor: AuthColors.green,
                foregroundColor: Colors.white,
              ),
              child: busy
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('تسجيل النزول'),
            )
          else
            const TripBadge(
              style: TripBadgeStyle(
                label: 'نزل',
                foreground: AuthColors.green,
                background: TripColors.greenBackground,
                icon: Icons.check_circle_outline,
              ),
            ),
        ],
      ),
    );
  }
}

class _GuestInput {
  const _GuestInput({required this.name, this.school, this.grade, this.stop});

  final String name;
  final String? school;
  final String? grade;
  final String? stop;
}

class _AddGuestDialog extends StatefulWidget {
  const _AddGuestDialog();

  @override
  State<_AddGuestDialog> createState() => _AddGuestDialogState();
}

class _AddGuestDialogState extends State<_AddGuestDialog> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _school = TextEditingController();
  final _grade = TextEditingController();
  final _stop = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _school.dispose();
    _grade.dispose();
    _stop.dispose();
    super.dispose();
  }

  String? _optional(TextEditingController controller) {
    final value = controller.text.trim();
    return value.isEmpty ? null : value;
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.pop(
      context,
      _GuestInput(
        name: _name.text.trim(),
        school: _optional(_school),
        grade: _optional(_grade),
        stop: _optional(_stop),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    int maxLength = 80,
    String? Function(String?)? validator,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: controller,
        maxLength: maxLength,
        validator: validator,
        style: const TextStyle(color: AuthColors.ink),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: AuthColors.secondary),
          counterText: '',
          filled: true,
          fillColor: AuthColors.page,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AuthColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(12),
            borderSide: const BorderSide(color: AuthColors.border),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        title: const Text(
          'إضافة طالب لأول مرة',
          style: TextStyle(color: AuthColors.navy),
        ),
        content: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'تسجيل استثنائي لطالب بدون سوار، لهذه الرحلة فقط. لا يغني '
                  'عن التسجيل النظامي للطالب.',
                  style: TextStyle(
                    color: AuthColors.secondary,
                    fontSize: 13,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                _field(
                  _name,
                  'اسم الطالب *',
                  maxLength: 60,
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.length < 2) return 'اكتب اسم الطالب.';
                    return null;
                  },
                ),
                _field(_school, 'المدرسة'),
                _field(_grade, 'الصف', maxLength: 40),
                _field(_stop, 'الموقف'),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: _submit,
            style: FilledButton.styleFrom(backgroundColor: AuthColors.blue),
            child: const Text('تسجيل الصعود'),
          ),
        ],
      ),
    );
  }
}
