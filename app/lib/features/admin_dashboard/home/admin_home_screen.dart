import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../trip_management/trip_labels.dart';
import '../trip_management/widgets/trip_details_dialog.dart';

/// Admin home dashboard: operational overview (read-only, live).
///
/// Uses only collections that ADMIN can already read. Counts are computed
/// from live snapshots, which is fine for the size of this project.
class AdminHomeScreen extends StatelessWidget {
  const AdminHomeScreen({super.key});

  static FirebaseFirestore get _db => FirebaseFirestore.instance;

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
              'لوحة المعلومات',
              style: TextStyle(
                color: AuthColors.ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'نظرة عامة مباشرة على حالة النقل المدرسي',
              style: TextStyle(color: AuthColors.secondary, fontSize: 14),
            ),
            const SizedBox(height: 20),
            _buildStats(),
            const SizedBox(height: 24),
            LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 1000;
                final activeTrips = _Panel(
                  title: 'الرحلات النشطة الآن',
                  icon: Icons.route_outlined,
                  child: _ActiveTripsList(),
                );
                final alerts = _Panel(
                  title: 'آخر التنبيهات المفتوحة',
                  icon: Icons.notifications_active_outlined,
                  child: _OpenAlertsList(),
                );
                final devices = _Panel(
                  title: 'حالة أجهزة الحافلات',
                  icon: Icons.memory_outlined,
                  child: _DevicesList(),
                );
                final activity = _Panel(
                  title: 'آخر الأنشطة',
                  icon: Icons.history_outlined,
                  child: _RecentActivityList(),
                );

                if (!wide) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      activeTrips,
                      const SizedBox(height: 16),
                      alerts,
                      const SizedBox(height: 16),
                      devices,
                      const SizedBox(height: 16),
                      activity,
                    ],
                  );
                }

                return Column(
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: activeTrips),
                        const SizedBox(width: 16),
                        Expanded(child: alerts),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: devices),
                        const SizedBox(width: 16),
                        Expanded(child: activity),
                      ],
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStats() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        // Schools are derived from the students' "school" field, the same
        // way the Schools section does it.
        _StatCard.stream(
          icon: Icons.school_outlined,
          label: 'المدارس',
          stream: _db.collection('students').snapshots(),
          count: (docs) => docs
              .map((doc) => doc.data()['school']?.toString().trim() ?? '')
              .where((school) => school.isNotEmpty)
              .toSet()
              .length,
        ),
        _StatCard.stream(
          icon: Icons.people_alt_outlined,
          label: 'الطلاب',
          stream: _db.collection('students').snapshots(),
        ),
        _StatCard.stream(
          icon: Icons.family_restroom_outlined,
          label: 'أولياء الأمور',
          stream: _db
              .collection('users')
              .where('role', isEqualTo: 'parent')
              .snapshots(),
        ),
        _StatCard.stream(
          icon: Icons.badge_outlined,
          label: 'السائقون',
          stream: _db
              .collection('users')
              .where('role', isEqualTo: 'driver')
              .snapshots(),
        ),
        _StatCard.stream(
          icon: Icons.directions_bus_outlined,
          label: 'الحافلات',
          stream: _db.collection('buses').snapshots(),
        ),
        _StatCard.stream(
          icon: Icons.play_circle_outline,
          label: 'الرحلات النشطة',
          color: AuthColors.green,
          stream: _db
              .collection('trips')
              .where('status', isEqualTo: 'active')
              .snapshots(),
        ),
        _StatCard.stream(
          icon: Icons.wifi_tethering,
          label: 'الأجهزة المتصلة',
          color: AuthColors.green,
          stream: _db
              .collection('devices')
              .where('online', isEqualTo: true)
              .snapshots(),
        ),
        _StatCard.stream(
          icon: Icons.notifications_active_outlined,
          label: 'التنبيهات المفتوحة',
          color: AuthColors.error,
          stream: _db
              .collection('alerts')
              .where('status', isEqualTo: 'open')
              .snapshots(),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Stat card
// ---------------------------------------------------------------------------

class _StatCard extends StatelessWidget {
  const _StatCard.stream({
    required this.icon,
    required this.label,
    required this.stream,
    this.count,
    this.color = AuthColors.blue,
  });

  final IconData icon;
  final String label;
  final Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  final int Function(List<QueryDocumentSnapshot<Map<String, dynamic>>>)? count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 230,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AuthColors.page,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AuthColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: stream,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Icon(
                  Icons.error_outline,
                  color: AuthColors.error,
                  size: 20,
                );
              }
              if (!snapshot.hasData) {
                return const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AuthColors.blue,
                  ),
                );
              }
              final docs = snapshot.data!.docs;
              final value = count == null ? docs.length : count!(docs);
              return Text(
                '$value',
                style: TextStyle(
                  color: color,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Panels
// ---------------------------------------------------------------------------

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

/// Shared loading / error / empty handling for the panels.
Widget _queryList({
  required Stream<QuerySnapshot<Map<String, dynamic>>> stream,
  required String emptyText,
  required Widget Function(List<QueryDocumentSnapshot<Map<String, dynamic>>>)
  builder,
}) {
  return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
    stream: stream,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const Text(
          'تعذر تحميل البيانات',
          style: TextStyle(color: AuthColors.error),
        );
      }
      if (!snapshot.hasData) {
        return const LinearProgressIndicator(
          color: AuthColors.blue,
          backgroundColor: AuthColors.border,
        );
      }
      final docs = snapshot.data!.docs;
      if (docs.isEmpty) {
        return Text(
          emptyText,
          style: const TextStyle(color: AuthColors.secondary),
        );
      }
      return builder(docs);
    },
  );
}

Widget _row({
  required Widget leading,
  required String title,
  required String subtitle,
  Widget? trailing,
  VoidCallback? onTap,
}) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(10),
    child: Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AuthColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (subtitle.isNotEmpty)
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AuthColors.secondary,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    ),
  );
}

int _int(Object? value) => value is num ? value.toInt() : 0;

class _ActiveTripsList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _queryList(
      stream: FirebaseFirestore.instance
          .collection('trips')
          .where('status', isEqualTo: 'active')
          .snapshots(),
      emptyText: 'لا توجد رحلات نشطة حاليًا.',
      builder: (docs) => Column(
        children: [
          for (final trip in docs)
            Builder(
              builder: (context) {
                final data = trip.data();
                final boarded = _int(data['boardedCount']);
                final alighted = _int(data['alightedCount']);
                final onboard = _int(data['onboardCount']);
                return _row(
                  leading: const Icon(
                    Icons.directions_bus_outlined,
                    color: AuthColors.blue,
                  ),
                  title:
                      'الحافلة ${data['busNumber'] ?? ''} · '
                      '${tripDirectionLabel(data['direction']?.toString())}',
                  subtitle:
                      '${data['driverName'] ?? ''} · '
                      'صعد $boarded · نزل $alighted · داخل الحافلة $onboard',
                  trailing: TripBadge(
                    style: tripLiveSafetyStyle(
                      status: data['status']?.toString(),
                      safetyStatus: data['safetyStatus']?.toString(),
                      boarded: boarded,
                      alighted: alighted,
                      onboard: onboard,
                    ),
                  ),
                  onTap: () =>
                      showTripDetailsDialog(context: context, tripId: trip.id),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _OpenAlertsList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _queryList(
      stream: FirebaseFirestore.instance
          .collection('alerts')
          .where('status', isEqualTo: 'open')
          .snapshots(),
      emptyText: 'لا توجد تنبيهات مفتوحة.',
      builder: (docs) {
        final alerts = [...docs]
          ..sort((a, b) {
            final aTime = a.data()['createdAt'];
            final bTime = b.data()['createdAt'];
            if (aTime is Timestamp && bTime is Timestamp) {
              return bTime.compareTo(aTime);
            }
            return 0;
          });
        final shown = alerts.take(5).toList();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final alert in shown)
              _row(
                leading: Icon(
                  alertSeverityStyle(alert.data()['severity']?.toString()).icon,
                  color: alertSeverityStyle(
                    alert.data()['severity']?.toString(),
                  ).foreground,
                ),
                title: alertTypeLabel(alert.data()['type']?.toString()),
                subtitle: ltr(
                  formatRiyadhTimestamp(alert.data()['createdAt']) ?? '—',
                ),
                trailing: TripBadge(
                  style: alertSeverityStyle(
                    alert.data()['severity']?.toString(),
                  ),
                ),
              ),
            if (alerts.length > shown.length)
              Text(
                alerts.length - shown.length == 1
                    ? 'وتنبيه آخر في قسم «السلامة والتنبيهات».'
                    : 'و${alerts.length - shown.length} تنبيهات أخرى في قسم '
                          '«السلامة والتنبيهات».',
                style: const TextStyle(
                  color: AuthColors.secondary,
                  fontSize: 12,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DevicesList extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _queryList(
      stream: FirebaseFirestore.instance.collection('devices').snapshots(),
      emptyText: 'لا توجد أجهزة مسجلة.',
      builder: (docs) => Column(
        children: [
          for (final device in docs)
            Builder(
              builder: (context) {
                final data = device.data();
                final online = data['online'] == true;
                return _row(
                  leading: Icon(
                    online ? Icons.wifi_tethering : Icons.portable_wifi_off,
                    color: online ? AuthColors.green : AuthColors.error,
                  ),
                  title: ltr(device.id),
                  subtitle:
                      'آخر اتصال: '
                      '${ltr(formatRiyadhTimestamp(data['lastSeenAt']) ?? '—')}'
                      ' · RFID ${data['rfidOk'] == true ? 'يعمل' : 'لا يعمل'}'
                      ' · GPS ${data['gpsFix'] == true ? 'يعمل' : 'لا يعمل'}',
                  trailing: TripBadge(
                    style: TripBadgeStyle(
                      label: online ? 'متصل' : 'غير متصل',
                      foreground: online ? AuthColors.green : AuthColors.error,
                      background: online
                          ? TripColors.greenBackground
                          : AuthColors.errorBackground,
                      icon: online
                          ? Icons.check_circle_outline
                          : Icons.cancel_outlined,
                    ),
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _RecentActivityList extends StatelessWidget {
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

  @override
  Widget build(BuildContext context) {
    return _queryList(
      stream: FirebaseFirestore.instance
          .collection('audit_logs')
          .orderBy('createdAt', descending: true)
          .limit(8)
          .snapshots(),
      emptyText: 'لا توجد أنشطة مسجلة بعد.',
      builder: (docs) => Column(
        children: [
          for (final log in docs)
            _row(
              leading: const Icon(
                Icons.task_alt_outlined,
                color: AuthColors.blue,
              ),
              title: _actionLabel(log.data()['action']?.toString()),
              subtitle: [
                ltr(formatRiyadhTimestamp(log.data()['createdAt']) ?? '—'),
                if (log.data()['reason'] != null) '${log.data()['reason']}',
                if (log.data()['note'] != null) '${log.data()['note']}',
                if (log.data()['newRfidMasked'] != null)
                  ltr('${log.data()['newRfidMasked']}'),
              ].join(' · '),
            ),
        ],
      ),
    );
  }
}
