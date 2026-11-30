import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../../parent_management/parent_info.dart';
import '../../trip_management/trip_labels.dart';
import 'create_driver_dialog.dart';
import 'delete_driver_dialog.dart';

/// Opens the driver details dialog (kept for existing callers).
Future<void> showDriverDetailsDialog({
  required BuildContext context,
  required QueryDocumentSnapshot<Map<String, dynamic>> driver,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => DriverDetailsDialog(driverId: driver.id),
  );
}

/// Driver details: contact information, the assigned bus, and the admin
/// actions (edit, password link, delete). Updates live.
class DriverDetailsDialog extends StatefulWidget {
  const DriverDetailsDialog({super.key, required this.driverId});

  final String driverId;

  @override
  State<DriverDetailsDialog> createState() => _DriverDetailsDialogState();
}

class _DriverDetailsDialogState extends State<DriverDetailsDialog> {
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _driverStream =
      FirebaseFirestore.instance
          .collection('users')
          .doc(widget.driverId)
          .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _busStream =
      FirebaseFirestore.instance
          .collection('buses')
          .where('driverId', isEqualTo: widget.driverId)
          .limit(1)
          .snapshots();

  bool _busy = false;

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
      builder: (_) =>
          DriverFormDialog(driverId: widget.driverId, initialData: data),
    );
    if (result == 'updated') _snack('تم حفظ بيانات السائق.');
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

  Future<void> _delete(String name, String? busNumber) async {
    final navigator = Navigator.of(context);
    final deleted = await showDeleteDriverDialog(
      context: context,
      driverId: widget.driverId,
      driverName: name.isEmpty ? 'بدون اسم' : name,
      busNumber: busNumber,
    );
    if (deleted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: AuthColors.page,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680, maxHeight: 720),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: _driverStream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const _Message('تعذر تحميل بيانات السائق.');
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
              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _busStream,
                builder: (context, busSnapshot) {
                  final docs = busSnapshot.data?.docs ?? const [];
                  return _buildBody(
                    data,
                    docs.isEmpty ? null : docs.first.data(),
                    loadingBus: !busSnapshot.hasData && !busSnapshot.hasError,
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    Map<String, dynamic> data,
    Map<String, dynamic>? bus, {
    required bool loadingBus,
  }) {
    final name = textField(data, 'name');
    final email = textField(data, 'email');
    final phone = textField(data, 'phone');
    final busNumber = bus == null ? null : textField(bus, 'busNumber');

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
                    Text(
                      data['isDemo'] == true ? 'سائق · حساب تجريبي' : 'سائق',
                      style: const TextStyle(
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
                title: 'الحافلة المسندة',
                icon: Icons.directions_bus_outlined,
                child: loadingBus
                    ? const LinearProgressIndicator(color: AuthColors.blue)
                    : bus == null
                    ? const Text(
                        'غير مسند لحافلة. يمكنك إسناده من قسم «الحافلات».',
                        style: TextStyle(color: TripColors.warning),
                      )
                    : Column(
                        children: [
                          _infoRow(
                            Icons.directions_bus_outlined,
                            'رقم الحافلة',
                            ltr(busNumber ?? ''),
                          ),
                          _infoRow(
                            Icons.school_outlined,
                            'المدرسة',
                            textField(bus, 'school').isEmpty
                                ? 'غير محددة'
                                : textField(bus, 'school'),
                          ),
                          _infoRow(
                            Icons.alt_route,
                            'المسار',
                            textField(bus, 'route').isEmpty
                                ? 'غير محدد'
                                : textField(bus, 'route'),
                          ),
                        ],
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
                onPressed: _busy || loadingBus
                    ? null
                    : () => _delete(name, busNumber),
                icon: const Icon(Icons.delete_outline, size: 19),
                label: const Text('حذف السائق'),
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

class _Message extends StatelessWidget {
  const _Message(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: const TextStyle(color: AuthColors.secondary)),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }
}
