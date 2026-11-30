import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../../screens/auth/login_screen_ali.dart';
import '../trip_management/trip_labels.dart';

/// Settings (Admin): account, security, language, full audit log, logout.
class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  static const _entityFilters = <String, String>{
    'all': 'الكل',
    'trip': 'الرحلات',
    'rfid': 'أساور RFID',
    'alert': 'التنبيهات',
  };

  final User? _user = FirebaseAuth.instance.currentUser;
  String _entityFilter = 'all';
  bool _sendingReset = false;
  bool _signingOut = false;

  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _profileStream =
      FirebaseFirestore.instance
          .collection('users')
          .doc(_user?.uid ?? '_')
          .snapshots();

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _auditStream =
      FirebaseFirestore.instance
          .collection('audit_logs')
          .orderBy('createdAt', descending: true)
          .limit(100)
          .snapshots();

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _usersStream =
      FirebaseFirestore.instance.collection('users').snapshots();

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: AuthColors.page,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            const Text(
              'الإعدادات',
              style: TextStyle(
                color: AuthColors.ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'حساب المدير، والأمان، واللغة، وسجل التدقيق',
              style: TextStyle(color: AuthColors.secondary, fontSize: 14),
            ),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, constraints) {
                final account = _buildAccountPanel();
                final security = _buildSecurityPanel();
                if (constraints.maxWidth < 900) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [account, const SizedBox(height: 16), security],
                  );
                }
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: account),
                    const SizedBox(width: 16),
                    Expanded(child: security),
                  ],
                );
              },
            ),
            const SizedBox(height: 16),
            _buildAuditPanel(),
          ],
        ),
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Account
  // -------------------------------------------------------------------------

  Widget _buildAccountPanel() {
    return _Panel(
      title: 'معلومات الحساب',
      icon: Icons.person_outline,
      child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        stream: _profileStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Text(
              'تعذر تحميل بيانات الحساب',
              style: TextStyle(color: AuthColors.error),
            );
          }
          if (!snapshot.hasData) {
            return const LinearProgressIndicator(
              color: AuthColors.blue,
              backgroundColor: AuthColors.border,
            );
          }

          final profile = snapshot.data!.data() ?? const {};
          String value(Object? raw, String fallback) {
            final text = raw?.toString().trim() ?? '';
            return text.isEmpty ? fallback : text;
          }

          final role = profile['role']?.toString();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _infoRow(
                'الاسم',
                value(
                  profile['name'],
                  'غير مضاف (يمكن إضافة الحقل name لحسابك)',
                ),
              ),
              _infoRow(
                'البريد الإلكتروني',
                ltr(value(_user?.email ?? profile['email'], 'غير متوفر')),
              ),
              _infoRow('رقم الجوال', ltr(value(profile['phone'], 'غير متوفر'))),
              _infoRow(
                'الدور',
                role == 'ADMIN' || role == 'admin'
                    ? 'مدير النظام'
                    : value(role, 'غير محدد'),
              ),
              _infoRow('حالة الحساب', 'نشط'),
            ],
          );
        },
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Security, language, logout
  // -------------------------------------------------------------------------

  Widget _buildSecurityPanel() {
    final email = _user?.email;

    return _Panel(
      title: 'الأمان واللغة',
      icon: Icons.security_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'كلمة المرور',
            style: TextStyle(
              color: AuthColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            email == null
                ? 'لا يوجد بريد إلكتروني مرتبط بالحساب.'
                : 'سيُرسل رابط تغيير كلمة المرور إلى ${ltr(email)}',
            style: const TextStyle(color: AuthColors.secondary, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: email == null || _sendingReset
                  ? null
                  : _sendPasswordReset,
              icon: _sendingReset
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.lock_reset, size: 18),
              label: const Text('إرسال رابط تغيير كلمة المرور'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AuthColors.blue,
                side: const BorderSide(color: AuthColors.blue),
              ),
            ),
          ),
          const Divider(height: 28, color: AuthColors.border),
          const Text(
            'لغة اللوحة',
            style: TextStyle(
              color: AuthColors.ink,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          const _LanguageRow(
            label: 'العربية',
            trailing: Icon(Icons.check_circle, color: AuthColors.green),
          ),
          const SizedBox(height: 6),
          const _LanguageRow(
            label: 'English',
            trailing: Text(
              'ستتم إضافة اللغة الإنجليزية في المستقبل',
              style: TextStyle(color: AuthColors.secondary, fontSize: 12),
            ),
          ),
          const Divider(height: 28, color: AuthColors.border),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: FilledButton.icon(
              onPressed: _signingOut ? null : _confirmSignOut,
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('تسجيل الخروج'),
              style: FilledButton.styleFrom(
                backgroundColor: AuthColors.error,
                foregroundColor: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _sendPasswordReset() async {
    final email = _user?.email;
    if (email == null) return;

    setState(() => _sendingReset = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          backgroundColor: AuthColors.green,
          content: Text(
            'تم إرسال رابط تغيير كلمة المرور إلى بريدك الإلكتروني',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    } on FirebaseAuthException {
      if (!mounted) return;
      messenger.showSnackBar(
        const SnackBar(
          backgroundColor: AuthColors.error,
          content: Text(
            'تعذر إرسال الرابط. حاول مرة أخرى لاحقًا',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _sendingReset = false);
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          title: const Text(
            'تسجيل الخروج',
            style: TextStyle(
              color: AuthColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: const Text(
            'هل أنت متأكد من تسجيل الخروج؟',
            style: TextStyle(color: AuthColors.secondary),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(backgroundColor: AuthColors.error),
              child: const Text('تسجيل الخروج'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _signingOut = true);
    final navigator = Navigator.of(context);
    await FirebaseAuth.instance.signOut();
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreenAli()),
      (_) => false,
    );
  }

  // -------------------------------------------------------------------------
  // Audit log
  // -------------------------------------------------------------------------

  static String _actionLabel(String? action) {
    switch (action) {
      case 'trip_started_by_admin':
        return 'بدء رحلة من الإدارة';
      case 'trip_phase_changed_by_admin':
        return 'تغيير مرحلة رحلة من الإدارة';
      case 'trip_completed_by_admin':
        return 'إكمال رحلة من الإدارة';
      case 'trip_cancelled':
        return 'إلغاء رحلة';
      case 'rfid_assigned':
        return 'تعيين سوار RFID';
      case 'rfid_replaced':
        return 'استبدال سوار RFID';
      case 'alert_acknowledged':
        return 'بدء متابعة تنبيه';
      case 'alert_resolved':
        return 'معالجة تنبيه';
      default:
        return 'إجراء إداري';
    }
  }

  Widget _buildAuditPanel() {
    return _Panel(
      title: 'سجل التدقيق (آخر 100 عملية)',
      icon: Icons.fact_check_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'كل الإجراءات الإدارية الحساسة تُسجَّل هنا تلقائيًا ولا يمكن '
            'تعديلها أو حذفها من التطبيق.',
            style: TextStyle(color: AuthColors.secondary, fontSize: 13),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in _entityFilters.entries)
                ChoiceChip(
                  label: Text(entry.value),
                  selected: _entityFilter == entry.key,
                  onSelected: (_) => setState(() => _entityFilter = entry.key),
                  showCheckmark: false,
                  backgroundColor: Colors.white,
                  selectedColor: TripColors.blueBackground,
                  side: BorderSide(
                    color: _entityFilter == entry.key
                        ? AuthColors.blue
                        : AuthColors.border,
                  ),
                  labelStyle: TextStyle(
                    color: _entityFilter == entry.key
                        ? AuthColors.blue
                        : AuthColors.secondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: _usersStream,
            builder: (context, usersSnapshot) {
              // Display name for each actor: name, otherwise email.
              final names = <String, String>{
                for (final user in usersSnapshot.data?.docs ?? [])
                  user.id: _firstNonEmpty([
                    user.data()['name'],
                    user.data()['email'],
                  ]),
              };
              final currentUid = _user?.uid;
              if (currentUid != null &&
                  (names[currentUid] ?? '').isEmpty &&
                  (_user?.email ?? '').isNotEmpty) {
                names[currentUid] = _user!.email!;
              }

              return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _auditStream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return const Text(
                      'تعذر تحميل سجل التدقيق',
                      style: TextStyle(color: AuthColors.error),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const LinearProgressIndicator(
                      color: AuthColors.blue,
                      backgroundColor: AuthColors.border,
                    );
                  }

                  final logs = snapshot.data!.docs.where((log) {
                    return _entityFilter == 'all' ||
                        log.data()['entity'] == _entityFilter;
                  }).toList();

                  if (logs.isEmpty) {
                    return const Text(
                      'لا توجد عمليات مسجلة.',
                      style: TextStyle(color: AuthColors.secondary),
                    );
                  }

                  return Column(
                    children: [
                      for (final log in logs) _auditRow(log.data(), names),
                    ],
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _auditRow(Map<String, dynamic> log, Map<String, String> names) {
    final actorUid = log['actorUid']?.toString() ?? '';
    final actorName = actorUid == 'manual'
        ? 'إدخال يدوي'
        : (names[actorUid]?.isNotEmpty == true
              ? names[actorUid]!
              : 'غير معروف');

    final details = <String>[
      if (log['reason'] != null) 'السبب: ${log['reason']}',
      if (log['note'] != null) 'الملاحظة: ${log['note']}',
      if (log['oldPhase'] != null || log['newPhase'] != null)
        'المرحلة: '
            '${tripStatusStyle('active', log['oldPhase']?.toString()).label}'
            ' ← '
            '${tripStatusStyle('active', log['newPhase']?.toString()).label}',
      if (log['newRfidMasked'] != null)
        'السوار: ${ltr(log['newRfidMasked'].toString())}',
      if (log['alertType'] != null)
        'التنبيه: ${alertTypeLabel(log['alertType']?.toString())}',
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.task_alt_outlined, color: AuthColors.blue),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _actionLabel(log['action']?.toString()),
                  style: const TextStyle(
                    color: AuthColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'بواسطة: $actorName · '
                  '${ltr(formatRiyadhTimestamp(log['createdAt']) ?? '—')}',
                  style: const TextStyle(
                    color: AuthColors.secondary,
                    fontSize: 12,
                  ),
                ),
                for (final line in details)
                  Text(
                    line,
                    style: const TextStyle(
                      color: AuthColors.secondary,
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static String _firstNonEmpty(List<Object?> values) {
    for (final value in values) {
      final text = value?.toString().trim() ?? '';
      if (text.isNotEmpty) return text;
    }
    return '';
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: const TextStyle(color: AuthColors.secondary),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AuthColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LanguageRow extends StatelessWidget {
  const _LanguageRow({required this.label, required this.trailing});

  final String label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: AuthColors.ink)),
          ),
          Flexible(child: trailing),
        ],
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.icon, required this.child});

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuthColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: AuthColors.blue, size: 22),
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
}
