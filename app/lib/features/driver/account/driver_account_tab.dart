import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../../screens/auth/login_screen_ali.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../services/driver_session_service.dart';
import '../widgets/driver_ui.dart';

/// Driver account: profile, assigned bus, security (password reset by
/// email), language and logout. Read-only except Firebase Auth actions.
class DriverAccountTab extends StatefulWidget {
  const DriverAccountTab({super.key});

  @override
  State<DriverAccountTab> createState() => _DriverAccountTabState();
}

class _DriverAccountTabState extends State<DriverAccountTab> {
  final String? _uid = DriverSessionService.currentUid;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _profileStream;
  Stream<QueryDocumentSnapshot<Map<String, dynamic>>?>? _busStream;
  bool _signingOut = false;
  bool _sendingReset = false;

  @override
  void initState() {
    super.initState();
    final uid = _uid;
    if (uid != null) {
      _profileStream = DriverSessionService.profileStream(uid);
      _busStream = DriverSessionService.busStream(uid);
    }
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, textDirection: TextDirection.rtl),
        backgroundColor: error ? AuthColors.error : AuthColors.green,
      ),
    );
  }

  Future<void> _sendPasswordReset() async {
    final email = FirebaseAuth.instance.currentUser?.email?.trim() ?? '';
    if (email.isEmpty) {
      _showMessage('لا يوجد بريد إلكتروني مرتبط بحسابك.', error: true);
      return;
    }

    final confirmed = await showDriverConfirmDialog(
      context,
      title: 'تغيير كلمة المرور',
      confirmLabel: 'إرسال الرابط',
      content: Text(
        'سيتم إرسال رابط تغيير كلمة المرور إلى بريدك:\n${ltr(email)}',
        style: const TextStyle(height: 1.6),
      ),
    );
    if (!confirmed) return;

    setState(() => _sendingReset = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      _showMessage('تم إرسال رابط تغيير كلمة المرور إلى بريدك الإلكتروني.');
    } on FirebaseAuthException {
      _showMessage('تعذر إرسال الرابط. حاول مجدداً لاحقاً.', error: true);
    } finally {
      if (mounted) setState(() => _sendingReset = false);
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDriverConfirmDialog(
      context,
      title: 'تسجيل الخروج',
      confirmLabel: 'تسجيل الخروج',
      confirmColor: AuthColors.error,
      content: const Text('هل أنت متأكد من تسجيل الخروج؟'),
    );
    if (!confirmed || !mounted) return;

    setState(() => _signingOut = true);
    final navigator = Navigator.of(context);
    await FirebaseAuth.instance.signOut();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreenAli()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_uid == null) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: DriverErrorView(message: 'انتهت الجلسة. سجّل الدخول مجدداً.'),
      );
    }

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const DriverSectionTitle(title: 'حسابي'),
        const SizedBox(height: 16),
        StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _profileStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return DriverErrorView(
                message: DriverSessionService.errorMessage(snapshot.error),
              );
            }
            if (!snapshot.hasData) {
              return const DriverCard(
                child: DriverLoadingView(
                  message: 'جاري تحميل بيانات الحساب...',
                ),
              );
            }
            return _ProfileCard(data: snapshot.data!.data() ?? const {});
          },
        ),
        const SizedBox(height: 16),
        StreamBuilder<QueryDocumentSnapshot<Map<String, dynamic>>?>(
          stream: _busStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return DriverErrorView(
                message: DriverSessionService.errorMessage(snapshot.error),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const DriverCard(
                child: DriverLoadingView(message: 'جاري تحميل الحافلة...'),
              );
            }
            final bus = snapshot.data?.data();
            final busNumber = (bus?['busNumber'] ?? '').toString().trim();
            final school = (bus?['school'] ?? '').toString().trim();
            return DriverCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const DriverCardTitle('الحافلة المسندة'),
                  const SizedBox(height: 8),
                  DriverInfoRow(
                    icon: Icons.directions_bus_outlined,
                    label: 'الحافلة',
                    value: busNumber.isEmpty ? 'غير مسندة' : ltr(busNumber),
                  ),
                  DriverInfoRow(
                    icon: Icons.school_outlined,
                    label: 'المدرسة',
                    value: school.isEmpty ? 'غير محدد' : school,
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        DriverCard(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DriverCardTitle('الأمان'),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.lock_reset, color: AuthColors.blue),
                title: const Text(
                  'تغيير كلمة المرور',
                  style: TextStyle(color: AuthColors.ink, fontSize: 15),
                ),
                subtitle: const Text(
                  'يصلك رابط التغيير على بريدك الإلكتروني',
                  style: TextStyle(color: AuthColors.secondary, fontSize: 13),
                ),
                trailing: _sendingReset
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      )
                    : const Icon(
                        Icons.chevron_left,
                        color: AuthColors.secondary,
                      ),
                onTap: _sendingReset ? null : _sendPasswordReset,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        const DriverCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DriverCardTitle('لغة التطبيق'),
              SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.check_circle, color: AuthColors.green, size: 20),
                  SizedBox(width: 8),
                  Text(
                    'العربية',
                    style: TextStyle(
                      color: AuthColors.ink,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    Icons.radio_button_unchecked,
                    color: AuthColors.secondary,
                    size: 20,
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'اللغة الإنجليزية — ستتم إضافة اللغة الإنجليزية في '
                      'المستقبل.',
                      style: TextStyle(
                        color: AuthColors.secondary,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 52,
          child: OutlinedButton.icon(
            onPressed: _signingOut ? null : _confirmSignOut,
            icon: const Icon(Icons.logout, color: AuthColors.error),
            label: const Text(
              'تسجيل الخروج',
              style: TextStyle(color: AuthColors.error, fontSize: 16),
            ),
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: AuthColors.error),
              backgroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
      ],
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final name = (data['name'] ?? '').toString().trim();
    final phone = (data['phone'] ?? '').toString().trim();
    final email =
        (data['email'] ?? FirebaseAuth.instance.currentUser?.email ?? '')
            .toString()
            .trim();

    return DriverCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 28,
                backgroundColor: TripColors.blueBackground,
                child: Icon(Icons.person, color: AuthColors.blue, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? 'غير محدد' : name,
                      style: const TextStyle(
                        color: AuthColors.navy,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const TripBadge(
                      style: TripBadgeStyle(
                        label: 'سائق',
                        foreground: AuthColors.blue,
                        background: TripColors.blueBackground,
                        icon: Icons.badge_outlined,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DriverInfoRow(
            icon: Icons.phone_outlined,
            label: 'رقم الجوال',
            // +966551234567 is shown in the familiar local form 0551234567.
            value: phone.isEmpty
                ? 'غير محدد'
                : ltr(
                    phone.startsWith('+966') && phone.length == 13
                        ? '0${phone.substring(4)}'
                        : phone,
                  ),
          ),
          DriverInfoRow(
            icon: Icons.email_outlined,
            label: 'البريد',
            value: email.isEmpty ? 'غير محدد' : ltr(email),
          ),
          const DriverInfoRow(
            icon: Icons.verified_user_outlined,
            label: 'حالة الحساب',
            value: 'نشط',
          ),
        ],
      ),
    );
  }
}
