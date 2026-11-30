import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../../screens/auth/login_screen_ali.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../../driver/widgets/driver_ui.dart';
import '../services/parent_overview_service.dart';

/// Parent account: profile, notification settings, language, security
/// (password reset link) and logout. The app reads its preferences
/// directly (own document) and saves them through saveParentPreferences.
class ParentAccountTab extends StatefulWidget {
  const ParentAccountTab({super.key, required this.controller});

  final ParentOverviewController controller;

  @override
  State<ParentAccountTab> createState() => _ParentAccountTabState();
}

class _ParentAccountTabState extends State<ParentAccountTab> {
  static const _keys = [
    'notificationsEnabled',
    'boarding',
    'alighting',
    'tripUpdates',
  ];

  final String? _uid = FirebaseAuth.instance.currentUser?.uid;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>>? _prefsStream =
      _uid == null
      ? null
      : FirebaseFirestore.instance
            .collection('parentPreferences')
            .doc(_uid)
            .snapshots();

  /// Values being saved, shown immediately until the backend confirms.
  Map<String, bool>? _pending;
  bool _saving = false;
  bool _sendingReset = false;
  bool _signingOut = false;

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, textDirection: TextDirection.rtl),
        backgroundColor: error ? AuthColors.error : AuthColors.green,
      ),
    );
  }

  Map<String, bool> _current(Map<String, dynamic>? stored) {
    // Default ON: only an explicit false turns a category off.
    return {for (final key in _keys) key: stored?[key] != false};
  }

  Future<void> _save(Map<String, bool> values) async {
    setState(() {
      _pending = values;
      _saving = true;
    });
    try {
      await FirebaseFunctions.instanceFor(region: 'us-central1')
          .httpsCallable('saveParentPreferences')
          .call<Map<String, dynamic>>(values);
    } catch (_) {
      _snack('تعذر حفظ الإعدادات. حاول مجدداً.', error: true);
    } finally {
      if (mounted) {
        setState(() {
          _pending = null;
          _saving = false;
        });
      }
    }
  }

  Future<void> _sendPasswordReset(String email) async {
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
      _snack('تم إرسال رابط تغيير كلمة المرور إلى بريدك الإلكتروني.');
    } on FirebaseAuthException {
      _snack('تعذر إرسال الرابط. حاول مجدداً لاحقاً.', error: true);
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
    return ValueListenableBuilder<ParentOverviewState>(
      valueListenable: widget.controller.state,
      builder: (context, state, _) {
        final data = state.data;
        final authEmail = FirebaseAuth.instance.currentUser?.email ?? '';
        final email = (data?.parentEmail ?? '').trim().isNotEmpty
            ? data!.parentEmail!.trim()
            : authEmail.trim();

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const DriverSectionTitle(title: 'حسابي'),
            const SizedBox(height: 16),
            _ProfileCard(data: data, email: email),
            const SizedBox(height: 16),
            _buildNotificationSettings(),
            const SizedBox(height: 16),
            const _LanguageCard(),
            const SizedBox(height: 16),
            DriverCard(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const DriverCardTitle('الأمان'),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.lock_reset,
                      color: AuthColors.blue,
                    ),
                    title: const Text(
                      'تغيير كلمة المرور',
                      style: TextStyle(color: AuthColors.ink, fontSize: 15),
                    ),
                    subtitle: const Text(
                      'يصلك رابط التغيير على بريدك الإلكتروني',
                      style: TextStyle(
                        color: AuthColors.secondary,
                        fontSize: 13,
                      ),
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
                    onTap: _sendingReset || email.isEmpty
                        ? null
                        : () => _sendPasswordReset(email),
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
      },
    );
  }

  Widget _buildNotificationSettings() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _prefsStream,
      builder: (context, snapshot) {
        final values = _pending ?? _current(snapshot.data?.data());
        final enabled = values['notificationsEnabled'] == true;

        Widget toggle(
          String key,
          String title,
          IconData icon, {
          bool dependent = true,
        }) {
          final active = !dependent || enabled;
          return SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: values[key] == true && active,
            activeThumbColor: AuthColors.blue,
            secondary: Icon(
              icon,
              color: active ? AuthColors.blue : AuthColors.secondary,
            ),
            title: Text(
              title,
              style: TextStyle(
                color: active ? AuthColors.ink : AuthColors.secondary,
                fontSize: 15,
              ),
            ),
            onChanged: _saving || !active || snapshot.hasError
                ? null
                : (value) => _save({...values, key: value}),
          );
        }

        return DriverCard(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const DriverCardTitle('إعدادات الإشعارات'),
              const SizedBox(height: 4),
              if (snapshot.hasError)
                const DriverMessageView(
                  icon: Icons.error_outline,
                  color: AuthColors.error,
                  message: 'تعذر تحميل الإعدادات.',
                )
              else ...[
                toggle(
                  'notificationsEnabled',
                  'تفعيل إشعارات النقل',
                  Icons.notifications_active_outlined,
                  dependent: false,
                ),
                const Divider(height: 1, color: AuthColors.border),
                toggle('boarding', 'إشعارات صعود الطالب', Icons.login_rounded),
                toggle(
                  'alighting',
                  'إشعارات نزول الطالب ووصوله',
                  Icons.logout_rounded,
                ),
                toggle(
                  'tripUpdates',
                  'تحديثات حالة الرحلة',
                  Icons.directions_bus_outlined,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.data, required this.email});

  final ParentOverview? data;
  final String email;

  @override
  Widget build(BuildContext context) {
    final name = (data?.parentName ?? '').trim();
    final phone = (data?.parentPhone ?? '').trim();
    final displayPhone = phone.startsWith('+966') && phone.length == 13
        ? '0${phone.substring(4)}'
        : phone;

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
                      name.isEmpty ? 'ولي الأمر' : name,
                      style: const TextStyle(
                        color: AuthColors.navy,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const TripBadge(
                      style: TripBadgeStyle(
                        label: 'ولي أمر',
                        foreground: AuthColors.blue,
                        background: TripColors.blueBackground,
                        icon: Icons.family_restroom_outlined,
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
            value: displayPhone.isEmpty ? 'غير محدد' : ltr(displayPhone),
          ),
          DriverInfoRow(
            icon: Icons.email_outlined,
            label: 'البريد',
            value: email.isEmpty ? 'غير محدد' : ltr(email),
          ),
          DriverInfoRow(
            icon: Icons.child_care_outlined,
            label: 'الأبناء المرتبطون',
            value: data == null ? '—' : '${data!.children.length}',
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

class _LanguageCard extends StatelessWidget {
  const _LanguageCard();

  @override
  Widget build(BuildContext context) {
    return const DriverCard(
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
                  style: TextStyle(color: AuthColors.secondary, fontSize: 14),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
