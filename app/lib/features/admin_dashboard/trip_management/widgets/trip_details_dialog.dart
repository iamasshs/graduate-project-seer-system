import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../trip_labels.dart';
import 'trip_admin_actions.dart';

/// Opens the read-only trip details dialog.
Future<void> showTripDetailsDialog({
  required BuildContext context,
  required String tripId,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => TripDetailsDialog(tripId: tripId),
  );
}

/// Read-only trip details. Everything here is live (Firestore snapshots).
///
/// Reads only what the existing security rules allow for ADMIN:
/// trips, students, studentTransportState, transportEvents, and
/// busLocations (only while the trip is active). Alerts and device data
/// are shown as "not enabled yet" until their rules are added.
class TripDetailsDialog extends StatelessWidget {
  const TripDetailsDialog({super.key, required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: AuthColors.page,
        surfaceTintColor: AuthColors.page,
        insetPadding: const EdgeInsets.all(24),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AuthColors.border),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860, maxHeight: 820),
          child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('trips')
                .doc(tripId)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return _message(context, 'تعذر تحميل بيانات الرحلة');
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
                return _message(context, 'الرحلة غير موجودة');
              }
              return _TripDetailsBody(tripId: tripId, data: data);
            },
          ),
        ),
      ),
    );
  }

  Widget _message(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(text, style: const TextStyle(color: AuthColors.error)),
          const SizedBox(height: 16),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }
}

class _TripDetailsBody extends StatelessWidget {
  const _TripDetailsBody({required this.tripId, required this.data});

  final String tripId;
  final Map<String, dynamic> data;

  String _text(String field) {
    final value = data[field]?.toString().trim();
    return value == null || value.isEmpty ? 'غير متوفر' : value;
  }

  int _int(String field) {
    final value = data[field];
    return value is num ? value.toInt() : 0;
  }

  @override
  Widget build(BuildContext context) {
    final status = data['status']?.toString();
    final phase = data['phase']?.toString();
    final expected = data['expectedStudentIds'];
    final expectedIds = expected is List
        ? expected.whereType<String>().toList()
        : <String>[];

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(context, status, phase),
        const Divider(height: 1, color: AuthColors.border),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Section(
                  title: 'إجراءات الإدارة',
                  icon: Icons.admin_panel_settings_outlined,
                  child: TripAdminActions(
                    tripId: tripId,
                    status: status ?? '',
                    phase: phase,
                  ),
                ),
                const SizedBox(height: 16),
                _infoSection(),
                const SizedBox(height: 16),
                _tallySection(status),
                const SizedBox(height: 16),
                _Section(
                  title: 'الطلاب (${expectedIds.length})',
                  icon: Icons.people_alt_outlined,
                  child: _StudentsList(
                    tripId: tripId,
                    tripDay: data['day']?.toString() ?? '',
                    tripStatus: status ?? '',
                    studentIds: expectedIds,
                  ),
                ),
                if (_guestCount(data) > 0) ...[
                  const SizedBox(height: 16),
                  _Section(
                    title: 'طلاب لأول مرة (${_guestCount(data)})',
                    icon: Icons.person_add_alt_1_outlined,
                    child: _GuestsList(tripId: tripId),
                  ),
                ],
                const SizedBox(height: 16),
                _Section(
                  title: 'أحداث الرحلة',
                  icon: Icons.history_outlined,
                  child: _EventsList(tripId: tripId),
                ),
                const SizedBox(height: 16),
                _Section(
                  title: 'موقع الحافلة',
                  icon: Icons.location_on_outlined,
                  child: _LocationView(
                    busId: data['busId']?.toString() ?? '',
                    tripId: tripId,
                    isActive: status == 'active',
                  ),
                ),
                const SizedBox(height: 16),
                _Section(
                  title: 'التنبيهات',
                  icon: Icons.notifications_active_outlined,
                  child: _AlertsList(tripId: tripId),
                ),
                const SizedBox(height: 16),
                _Section(
                  title: 'جهاز الحافلة (ESP32 / RFID / GPS)',
                  icon: Icons.memory_outlined,
                  child: _DeviceStatusView(
                    busId: data['busId']?.toString() ?? '',
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context, String? status, String? phase) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 12, 18),
      child: Row(
        children: [
          const Icon(Icons.route_outlined, size: 32, color: AuthColors.blue),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'رحلة الحافلة ${_text('busNumber')}',
                  style: const TextStyle(
                    color: AuthColors.ink,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${tripDirectionLabel(data['direction']?.toString())}'
                  ' · ${ltr(_text('day'))}',
                  style: const TextStyle(
                    color: AuthColors.secondary,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          TripBadge(style: tripStatusStyle(status, phase)),
          const SizedBox(width: 4),
          IconButton(
            tooltip: 'إغلاق',
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, color: AuthColors.secondary),
          ),
        ],
      ),
    );
  }

  Widget _infoSection() {
    String time(String field) => formatRiyadhTimestamp(data[field]) ?? '—';

    return _Section(
      title: 'معلومات الرحلة',
      icon: Icons.info_outline,
      child: Wrap(
        spacing: 24,
        runSpacing: 4,
        children: [
          _InfoItem('التاريخ', ltr(_text('day'))),
          _InfoItem('الوقت المجدول', ltr(_text('scheduledTime'))),
          _InfoItem('السائق', _text('driverName')),
          _InfoItem('المدرسة', _text('school')),
          _InfoItem('الفئة', data['gender'] == 'female' ? 'بنات' : 'بنين'),
          _InfoItem('وقت الإنشاء', ltr(time('createdAt'))),
          _InfoItem('وقت البدء', ltr(time('startedAt'))),
          _InfoItem('وقت الإكمال', ltr(time('completedAt'))),
          _InfoItem('معرّف الرحلة', ltr(tripId)),
          if (data['status'] == 'cancelled')
            _InfoItem('سبب الإلغاء', _text('cancelReason')),
        ],
      ),
    );
  }

  Widget _tallySection(String? status) {
    final boarded = _int('boardedCount');
    final alighted = _int('alightedCount');
    final onboard = _int('onboardCount');
    final showSafety = status == 'active' || status == 'completed';

    return _Section(
      title: 'عدّاد السلامة (صعد = نزل)',
      icon: Icons.health_and_safety_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _CountBox(label: 'صعد', value: boarded),
              const SizedBox(width: 12),
              _CountBox(label: 'نزل', value: alighted),
              const SizedBox(width: 12),
              _CountBox(
                label: 'داخل الحافلة',
                value: onboard,
                highlight: onboard > 0,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (showSafety)
            TripBadge(
              style: tripLiveSafetyStyle(
                status: status,
                safetyStatus: data['safetyStatus']?.toString(),
                boarded: boarded,
                alighted: alighted,
                onboard: onboard,
              ),
            )
          else
            const Text(
              'تُحسب حالة السلامة بعد بدء الرحلة.',
              style: TextStyle(color: AuthColors.secondary, fontSize: 13),
            ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Students
// ---------------------------------------------------------------------------

class _StudentsList extends StatelessWidget {
  const _StudentsList({
    required this.tripId,
    required this.tripDay,
    required this.tripStatus,
    required this.studentIds,
  });

  final String tripId;
  final String tripDay;
  final String tripStatus;
  final List<String> studentIds;

  /// Firestore "whereIn" accepts at most 30 values per query.
  static const int _chunkSize = 30;

  @override
  Widget build(BuildContext context) {
    if (studentIds.isEmpty) {
      return const Text(
        'لم يكن هناك طلاب مسندون للحافلة عند إنشاء الرحلة.',
        style: TextStyle(color: AuthColors.secondary),
      );
    }

    final chunks = <List<String>>[];
    for (var i = 0; i < studentIds.length; i += _chunkSize) {
      final end = i + _chunkSize < studentIds.length
          ? i + _chunkSize
          : studentIds.length;
      chunks.add(studentIds.sublist(i, end));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final chunk in chunks)
          _StudentChunk(
            tripId: tripId,
            tripDay: tripDay,
            tripStatus: tripStatus,
            ids: chunk,
          ),
      ],
    );
  }
}

class _StudentChunk extends StatelessWidget {
  const _StudentChunk({
    required this.tripId,
    required this.tripDay,
    required this.tripStatus,
    required this.ids,
  });

  final String tripId;
  final String tripDay;
  final String tripStatus;
  final List<String> ids;

  @override
  Widget build(BuildContext context) {
    final db = FirebaseFirestore.instance;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('students')
          .where(FieldPath.documentId, whereIn: ids)
          .snapshots(),
      builder: (context, studentsSnapshot) {
        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: db
              .collection('studentTransportState')
              .where(FieldPath.documentId, whereIn: ids)
              .snapshots(),
          builder: (context, statesSnapshot) {
            if (studentsSnapshot.hasError || statesSnapshot.hasError) {
              return const Text(
                'تعذر تحميل بيانات الطلاب',
                style: TextStyle(color: AuthColors.error),
              );
            }
            if (!studentsSnapshot.hasData || !statesSnapshot.hasData) {
              return const LinearProgressIndicator(
                color: AuthColors.blue,
                backgroundColor: AuthColors.border,
              );
            }

            final students = {
              for (final doc in studentsSnapshot.data!.docs) doc.id: doc.data(),
            };
            final states = {
              for (final doc in statesSnapshot.data!.docs) doc.id: doc.data(),
            };

            return Column(
              children: [
                for (final id in ids) _studentRow(id, students[id], states[id]),
              ],
            );
          },
        );
      },
    );
  }

  Widget _studentRow(
    String id,
    Map<String, dynamic>? student,
    Map<String, dynamic>? state,
  ) {
    final name = student?['name']?.toString().trim() ?? '';
    final grade = student?['grade']?.toString().trim() ?? '';
    final badge = _stateStyle(state);
    Object? boardedAt;
    Object? alightedAt;
    if (state != null && state['tripId'] == tripId) {
      boardedAt = state['boardedAt'];
      alightedAt = state['alightedAt'];
    }
    final times = [
      if (formatRiyadhTimestamp(boardedAt, timeOnly: true) != null)
        'صعد ${ltr(formatRiyadhTimestamp(boardedAt, timeOnly: true)!)}',
      if (formatRiyadhTimestamp(alightedAt, timeOnly: true) != null)
        'نزل ${ltr(formatRiyadhTimestamp(alightedAt, timeOnly: true)!)}',
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.person_outline, color: AuthColors.secondary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  student == null
                      ? 'طالب غير موجود (${ltr(id)})'
                      : (name.isEmpty ? 'طالب دون اسم' : name),
                  style: const TextStyle(
                    color: AuthColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (grade.isNotEmpty || times.isNotEmpty)
                  Text(
                    [
                      if (grade.isNotEmpty) grade,
                      if (times.isNotEmpty) times,
                    ].join(' · '),
                    style: const TextStyle(
                      color: AuthColors.secondary,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
          TripBadge(style: badge),
        ],
      ),
    );
  }

  /// Student state for THIS trip, from studentTransportState.
  TripBadgeStyle _stateStyle(Map<String, dynamic>? state) {
    final status = state?['status']?.toString();

    if (state != null && state['tripId'] == tripId) {
      switch (status) {
        case 'on_bus':
          return const TripBadgeStyle(
            label: 'داخل الحافلة',
            foreground: AuthColors.blue,
            background: TripColors.blueBackground,
            icon: Icons.directions_bus_outlined,
          );
        case 'off_bus':
          return const TripBadgeStyle(
            label: 'نزل',
            foreground: AuthColors.green,
            background: TripColors.greenBackground,
            icon: Icons.check_circle_outline,
          );
        case 'arrived':
          return const TripBadgeStyle(
            label: 'وصل ونزل',
            foreground: AuthColors.green,
            background: TripColors.greenBackground,
            icon: Icons.flag_outlined,
          );
      }
    }

    if (state != null && state['day'] == tripDay && status == 'absent') {
      return const TripBadgeStyle(
        label: 'غائب',
        foreground: TripColors.warning,
        background: TripColors.warningBackground,
        icon: Icons.event_busy_outlined,
      );
    }

    if (tripStatus == 'cancelled') {
      return const TripBadgeStyle(
        label: 'أُلغيت الرحلة',
        foreground: TripColors.neutral,
        background: TripColors.neutralBackground,
        icon: Icons.cancel_outlined,
      );
    }

    if (tripStatus == 'not_started') {
      return const TripBadgeStyle(
        label: 'بانتظار بدء الرحلة',
        foreground: TripColors.neutral,
        background: TripColors.neutralBackground,
        icon: Icons.schedule_outlined,
      );
    }

    return const TripBadgeStyle(
      label: 'لم يصعد',
      foreground: TripColors.neutral,
      background: TripColors.neutralBackground,
      icon: Icons.remove_circle_outline,
    );
  }
}

// ---------------------------------------------------------------------------
// Events
// ---------------------------------------------------------------------------

class _EventsList extends StatelessWidget {
  const _EventsList({required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context) {
    // Single equality filter (no composite index needed); sorted locally.
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('transportEvents')
          .where('tripId', isEqualTo: tripId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text(
            'تعذر تحميل أحداث الرحلة',
            style: TextStyle(color: AuthColors.error),
          );
        }
        if (!snapshot.hasData) {
          return const LinearProgressIndicator(
            color: AuthColors.blue,
            backgroundColor: AuthColors.border,
          );
        }

        final events = [...snapshot.data!.docs]
          ..sort((a, b) {
            final aTime = a.data()['occurredAt'];
            final bTime = b.data()['occurredAt'];
            if (aTime is Timestamp && bTime is Timestamp) {
              return bTime.compareTo(aTime);
            }
            return 0;
          });

        if (events.isEmpty) {
          return const Text(
            'لا توجد أحداث مسجلة لهذه الرحلة بعد.',
            style: TextStyle(color: AuthColors.secondary),
          );
        }

        return Column(
          children: [for (final event in events) _eventRow(event.data())],
        );
      },
    );
  }

  Widget _eventRow(Map<String, dynamic> event) {
    final type = event['type']?.toString();
    final time = formatRiyadhTimestamp(event['occurredAt'], timeOnly: true);
    final studentId = event['studentId']?.toString();
    final guestName = event['guestName']?.toString().trim() ?? '';
    final isGuest = event['guestId'] != null;
    final isBoarding = type == 'boarding';
    final isAlighting = type == 'alighting' || type == 'arrival';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(
            isBoarding
                ? Icons.login_outlined
                : isAlighting
                ? Icons.logout_outlined
                : Icons.circle_outlined,
            size: 20,
            color: isBoarding || isAlighting
                ? AuthColors.green
                : AuthColors.blue,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              [
                transportEventLabel(type),
                if (studentId != null && studentId.isNotEmpty)
                  'الطالب ${ltr(studentId)}',
                if (isGuest)
                  'طالب لأول مرة: ${guestName.isEmpty ? '—' : guestName}',
                transportSourceLabel(event['source']?.toString()),
              ].join(' · '),
              style: const TextStyle(color: AuthColors.ink, fontSize: 14),
            ),
          ),
          Text(
            time == null ? '—' : ltr(time),
            style: const TextStyle(color: AuthColors.secondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Number of first-time students recorded on the trip (0 when missing).
int _guestCount(Map<String, dynamic> data) {
  final value = data['guestCount'];
  return value is int && value > 0 ? value : 0;
}

// ---------------------------------------------------------------------------
// First-time students (trip guests): recorded by the driver for students
// without a wristband. Read-only here.
// ---------------------------------------------------------------------------

class _GuestsList extends StatelessWidget {
  const _GuestsList({required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('tripGuests')
          .where('tripId', isEqualTo: tripId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text(
            'تعذر تحميل طلاب أول مرة',
            style: TextStyle(color: AuthColors.error),
          );
        }
        if (!snapshot.hasData) {
          return const LinearProgressIndicator(
            color: AuthColors.blue,
            backgroundColor: AuthColors.border,
          );
        }

        final guests = snapshot.data!.docs;
        if (guests.isEmpty) {
          return const Text(
            'لا يوجد طلاب لأول مرة في هذه الرحلة.',
            style: TextStyle(color: AuthColors.secondary),
          );
        }

        return Column(
          children: [for (final guest in guests) _guestRow(guest.data())],
        );
      },
    );
  }

  Widget _guestRow(Map<String, dynamic> guest) {
    final name = (guest['name'] ?? '').toString().trim();
    final details = [
      (guest['school'] ?? '').toString().trim(),
      (guest['grade'] ?? '').toString().trim(),
      (guest['stop'] ?? '').toString().trim(),
    ].where((value) => value.isNotEmpty).join(' · ');
    final onBus = guest['status'] == 'on_bus';

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(Icons.person_outline, size: 20, color: AuthColors.blue),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              [
                name.isEmpty ? '—' : name,
                if (details.isNotEmpty) details,
              ].join(' · '),
              style: const TextStyle(color: AuthColors.ink, fontSize: 14),
            ),
          ),
          Text(
            onBus ? 'داخل الحافلة' : 'نزل',
            style: TextStyle(
              color: onBus ? AuthColors.blue : AuthColors.green,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Location
// ---------------------------------------------------------------------------

class _LocationView extends StatelessWidget {
  const _LocationView({
    required this.busId,
    required this.tripId,
    required this.isActive,
  });

  final String busId;
  final String tripId;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    // busLocations is readable only while the trip is active (existing rule).
    if (!isActive || busId.isEmpty) {
      return const Text(
        'يظهر موقع الحافلة أثناء الرحلة النشطة فقط.',
        style: TextStyle(color: AuthColors.secondary),
      );
    }

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('busLocations')
          .doc(busId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text(
            'موقع الحافلة غير متاح حالياً.',
            style: TextStyle(color: AuthColors.secondary),
          );
        }
        if (!snapshot.hasData) {
          return const LinearProgressIndicator(
            color: AuthColors.blue,
            backgroundColor: AuthColors.border,
          );
        }

        final location = snapshot.data!.data();
        final lat = location?['latitude'];
        final lng = location?['longitude'];

        if (location == null ||
            location['tripId'] != tripId ||
            lat is! num ||
            lng is! num) {
          return const Text(
            'لم يصل أي موقع GPS لهذه الرحلة بعد.',
            style: TextStyle(color: AuthColors.secondary),
          );
        }

        final updated = formatRiyadhTimestamp(location['updatedAt']);

        return Wrap(
          spacing: 24,
          runSpacing: 4,
          children: [
            _InfoItem(
              'الإحداثيات',
              ltr('${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}'),
            ),
            _InfoItem('آخر تحديث', ltr(updated ?? '—')),
            _InfoItem(
              'المصدر',
              transportSourceLabel(location['source']?.toString()),
            ),
          ],
        );
      },
    );
  }
}

// ---------------------------------------------------------------------------
// Alerts
// ---------------------------------------------------------------------------

class _AlertsList extends StatelessWidget {
  const _AlertsList({required this.tripId});

  final String tripId;

  @override
  Widget build(BuildContext context) {
    // Single equality filter (no composite index needed); sorted locally.
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('alerts')
          .where('tripId', isEqualTo: tripId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text(
            'تعذر تحميل التنبيهات',
            style: TextStyle(color: AuthColors.error),
          );
        }
        if (!snapshot.hasData) {
          return const LinearProgressIndicator(
            color: AuthColors.blue,
            backgroundColor: AuthColors.border,
          );
        }

        final alerts = [...snapshot.data!.docs]
          ..sort((a, b) {
            final aTime = a.data()['createdAt'];
            final bTime = b.data()['createdAt'];
            if (aTime is Timestamp && bTime is Timestamp) {
              return bTime.compareTo(aTime);
            }
            return 0;
          });

        if (alerts.isEmpty) {
          return const Text(
            'لا توجد تنبيهات لهذه الرحلة.',
            style: TextStyle(color: AuthColors.secondary),
          );
        }

        return Column(
          children: [for (final alert in alerts) _alertRow(alert.data())],
        );
      },
    );
  }

  Widget _alertRow(Map<String, dynamic> alert) {
    final time = formatRiyadhTimestamp(alert['createdAt'], timeOnly: true);
    final studentIds = alert['studentIds'];
    final studentCount = studentIds is List ? studentIds.length : 0;
    final rawDetails = alert['details'];
    final details = rawDetails is Map ? rawDetails : const <String, dynamic>{};
    final isTally = alert['type'] == 'tally_mismatch';

    final extra = <String>[
      if (isTally)
        'صعد ${details['boarded'] ?? 0} · نزل ${details['alighted'] ?? 0}',
      if (studentCount > 0) 'الطلاب المعنيون: $studentCount',
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  alertTypeLabel(alert['type']?.toString()),
                  style: const TextStyle(
                    color: AuthColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  [
                    if (time != null) ltr(time),
                    if (extra.isNotEmpty) extra,
                  ].join(' · '),
                  style: const TextStyle(
                    color: AuthColors.secondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          TripBadge(style: alertSeverityStyle(alert['severity']?.toString())),
          const SizedBox(width: 6),
          TripBadge(style: alertStatusStyle(alert['status']?.toString())),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Device status
// ---------------------------------------------------------------------------

class _DeviceStatusView extends StatelessWidget {
  const _DeviceStatusView({required this.busId});

  final String busId;

  @override
  Widget build(BuildContext context) {
    if (busId.isEmpty) {
      return const Text(
        'لا توجد حافلة مرتبطة بهذه الرحلة.',
        style: TextStyle(color: AuthColors.secondary),
      );
    }

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('devices')
          .where('busId', isEqualTo: busId)
          .limit(1)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Text(
            'تعذر تحميل حالة الجهاز',
            style: TextStyle(color: AuthColors.error),
          );
        }
        if (!snapshot.hasData) {
          return const LinearProgressIndicator(
            color: AuthColors.blue,
            backgroundColor: AuthColors.border,
          );
        }
        if (snapshot.data!.docs.isEmpty) {
          return const Text(
            'لا يوجد جهاز SEER مربوط بهذه الحافلة.',
            style: TextStyle(color: AuthColors.secondary),
          );
        }

        final doc = snapshot.data!.docs.first;
        final device = doc.data();
        final online = device['online'] == true;
        final lastSeen = formatRiyadhTimestamp(device['lastSeenAt']);
        final lastGps = formatRiyadhTimestamp(device['lastGpsAt']);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _statusChip('الاتصال', online),
                _statusChip('قارئ RFID', device['rfidOk'] == true),
                _statusChip('وحدة GPS', device['gpsModuleOk'] == true),
                _statusChip('إشارة GPS', device['gpsFix'] == true),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 24,
              runSpacing: 4,
              children: [
                _InfoItem('معرّف الجهاز', ltr(doc.id)),
                _InfoItem('آخر اتصال', ltr(lastSeen ?? '—')),
                _InfoItem('آخر موقع GPS', ltr(lastGps ?? '—')),
                _InfoItem('الأقمار الصناعية', '${device['satellites'] ?? 0}'),
                _InfoItem('قوة Wi-Fi', ltr('${device['wifiRssi'] ?? 0} dBm')),
                _InfoItem(
                  'إصدار البرنامج',
                  ltr(device['firmware']?.toString() ?? '—'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _statusChip(String label, bool ok) {
    return TripBadge(
      style: TripBadgeStyle(
        label: '$label: ${ok ? 'يعمل' : 'لا يعمل'}',
        foreground: ok ? AuthColors.green : AuthColors.error,
        background: ok
            ? TripColors.greenBackground
            : AuthColors.errorBackground,
        icon: ok ? Icons.check_circle_outline : Icons.cancel_outlined,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Small building blocks
// ---------------------------------------------------------------------------

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.icon,
    required this.child,
  });

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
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

class _InfoItem extends StatelessWidget {
  const _InfoItem(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          color: AuthColors.secondary,
          fontSize: 14,
          height: 1.5,
        ),
      ),
    );
  }
}

class _CountBox extends StatelessWidget {
  const _CountBox({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final int value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: highlight ? TripColors.blueBackground : AuthColors.page,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AuthColors.border),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                color: highlight ? AuthColors.blue : AuthColors.ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(color: AuthColors.secondary, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }
}
