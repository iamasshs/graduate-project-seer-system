import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../services/driver_session_service.dart';
import '../widgets/driver_ui.dart';

typedef _Docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>;

/// Driver home: greeting, assigned bus, current trip with live counts,
/// today's absences and safety status. Everything is read live from
/// Firestore; the home screen never writes anything.
class DriverHomeTab extends StatefulWidget {
  const DriverHomeTab({super.key, required this.onOpenTrip});

  /// Switches the bottom navigation to the Trip tab.
  final VoidCallback onOpenTrip;

  @override
  State<DriverHomeTab> createState() => _DriverHomeTabState();
}

class _DriverHomeTabState extends State<DriverHomeTab> {
  // Streams are created once so switching tabs does not resubscribe.
  final String? _uid = DriverSessionService.currentUid;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _profileStream;
  Stream<QueryDocumentSnapshot<Map<String, dynamic>>?>? _busStream;

  @override
  void initState() {
    super.initState();
    final uid = _uid;
    if (uid != null) {
      _profileStream = DriverSessionService.profileStream(uid);
      _busStream = DriverSessionService.busStream(uid);
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = _uid;
    if (uid == null) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: DriverErrorView(message: 'انتهت الجلسة. سجّل الدخول مجدداً.'),
      );
    }

    return StreamBuilder<QueryDocumentSnapshot<Map<String, dynamic>>?>(
      stream: _busStream,
      builder: (context, busSnapshot) {
        final children = <Widget>[
          _Greeting(stream: _profileStream!),
          const SizedBox(height: 16),
        ];

        if (busSnapshot.hasError) {
          children.add(
            DriverErrorView(
              message: DriverSessionService.errorMessage(busSnapshot.error),
            ),
          );
        } else if (busSnapshot.connectionState == ConnectionState.waiting) {
          children.add(
            const DriverCard(
              child: DriverLoadingView(message: 'جاري تحميل بيانات الحافلة...'),
            ),
          );
        } else if (busSnapshot.data == null) {
          children.add(
            const DriverCard(
              child: DriverMessageView(
                icon: Icons.directions_bus_outlined,
                message: 'لا توجد حافلة مرتبطة بحسابك. تواصل مع إدارة المدرسة.',
              ),
            ),
          );
        } else {
          final bus = busSnapshot.data!;
          children
            ..add(_BusCard(data: bus.data()))
            ..add(const SizedBox(height: 16))
            ..add(
              _TripAndAbsences(
                uid: uid,
                busId: bus.id,
                onOpenTrip: widget.onOpenTrip,
              ),
            );
        }

        return ListView(padding: const EdgeInsets.all(20), children: children);
      },
    );
  }
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.stream});

  final Stream<DocumentSnapshot<Map<String, dynamic>>> stream;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: stream,
      builder: (context, snapshot) {
        final name = (snapshot.data?.data()?['name'] ?? '').toString().trim();
        final greeting = name.isEmpty ? 'مرحباً' : 'مرحباً، $name';
        return DriverSectionTitle(
          title: greeting,
          subtitle: 'اليوم ${ltr(DriverSessionService.riyadhToday())}',
        );
      },
    );
  }
}

class _BusCard extends StatelessWidget {
  const _BusCard({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final busNumber = (data['busNumber'] ?? '').toString().trim();
    final school = (data['school'] ?? '').toString().trim();
    final route = (data['route'] ?? '').toString().trim();

    return DriverCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardTitle('حافلتي'),
          const SizedBox(height: 8),
          DriverInfoRow(
            icon: Icons.directions_bus_outlined,
            label: 'الحافلة',
            value: busNumber.isEmpty ? 'غير محدد' : ltr(busNumber),
          ),
          DriverInfoRow(
            icon: Icons.school_outlined,
            label: 'المدرسة',
            value: school.isEmpty ? 'غير محدد' : school,
          ),
          if (route.isNotEmpty)
            DriverInfoRow(
              icon: Icons.alt_route_outlined,
              label: 'المسار',
              value: route,
            ),
        ],
      ),
    );
  }
}

/// Loads today's trips, the bus students and today's absences, then shows
/// the current trip card and the absence card.
class _TripAndAbsences extends StatefulWidget {
  const _TripAndAbsences({
    required this.uid,
    required this.busId,
    required this.onOpenTrip,
  });

  final String uid;
  final String busId;
  final VoidCallback onOpenTrip;

  @override
  State<_TripAndAbsences> createState() => _TripAndAbsencesState();
}

class _TripAndAbsencesState extends State<_TripAndAbsences> {
  late Stream<_Docs> _tripsStream;
  late Stream<_Docs> _studentsStream;
  late Stream<_Docs> _absencesStream;

  @override
  void initState() {
    super.initState();
    _createStreams();
  }

  @override
  void didUpdateWidget(covariant _TripAndAbsences oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.busId != widget.busId || oldWidget.uid != widget.uid) {
      _createStreams();
    }
  }

  void _createStreams() {
    _tripsStream = DriverSessionService.todayTripsStream(widget.uid);
    _studentsStream = DriverSessionService.busStudentsStream(widget.busId);
    _absencesStream = DriverSessionService.todayAbsencesStream(widget.busId);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<_Docs>(
      stream: _tripsStream,
      builder: (context, tripsSnapshot) {
        return StreamBuilder<_Docs>(
          stream: _studentsStream,
          builder: (context, studentsSnapshot) {
            return StreamBuilder<_Docs>(
              stream: _absencesStream,
              builder: (context, absencesSnapshot) {
                return _buildContent(
                  tripsSnapshot,
                  studentsSnapshot,
                  absencesSnapshot,
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildContent(
    AsyncSnapshot<_Docs> tripsSnapshot,
    AsyncSnapshot<_Docs> studentsSnapshot,
    AsyncSnapshot<_Docs> absencesSnapshot,
  ) {
    final error =
        tripsSnapshot.error ?? studentsSnapshot.error ?? absencesSnapshot.error;
    if (error != null) {
      return DriverErrorView(message: DriverSessionService.errorMessage(error));
    }

    final waiting =
        !tripsSnapshot.hasData ||
        !studentsSnapshot.hasData ||
        !absencesSnapshot.hasData;
    if (waiting) {
      return const DriverCard(
        child: DriverLoadingView(message: 'جاري تحميل بيانات الرحلة...'),
      );
    }

    final trips = tripsSnapshot.data!;
    final students = studentsSnapshot.data!;
    final absences = absencesSnapshot.data!;

    final namesById = <String, String>{
      for (final student in students)
        student.id: (student.data()['name'] ?? '').toString().trim(),
    };
    final absentIds = <String>{
      for (final absence in absences)
        (absence.data()['studentId'] ?? '').toString(),
    }..remove('');

    final currentTrip = DriverSessionService.pickCurrentTrip(trips);

    return Column(
      children: [
        if (currentTrip == null)
          const DriverCard(
            child: DriverMessageView(
              icon: Icons.event_busy_outlined,
              message: 'لا توجد رحلة مجدولة لك اليوم.',
            ),
          )
        else
          _CurrentTripCard(
            data: currentTrip.data(),
            studentCount: students.length,
            absentIds: absentIds,
            onOpenTrip: widget.onOpenTrip,
          ),
        const SizedBox(height: 16),
        _AbsencesCard(absentIds: absentIds, namesById: namesById),
      ],
    );
  }
}

class _CurrentTripCard extends StatelessWidget {
  const _CurrentTripCard({
    required this.data,
    required this.studentCount,
    required this.absentIds,
    required this.onOpenTrip,
  });

  final Map<String, dynamic> data;
  final int studentCount;
  final Set<String> absentIds;
  final VoidCallback onOpenTrip;

  @override
  Widget build(BuildContext context) {
    final status = data['status']?.toString();
    final phase = data['phase']?.toString();
    final safetyStatus = data['safetyStatus']?.toString();
    final time = (data['scheduledTime'] ?? '').toString().trim();

    final rawExpected = data['expectedStudentIds'];
    final expectedIds = rawExpected is List
        ? rawExpected.map((id) => id.toString()).toSet()
        : <String>{};
    final expected = expectedIds.isEmpty ? studentCount : expectedIds.length;
    final absent = expectedIds.isEmpty
        ? absentIds.length
        : absentIds.where(expectedIds.contains).length;

    final boarded = DriverSessionService.count(data, 'boardedCount');
    final alighted = DriverSessionService.count(data, 'alightedCount');
    final onboard = DriverSessionService.count(data, 'onboardCount');

    final safety = tripLiveSafetyStyle(
      status: status,
      safetyStatus: safetyStatus,
      boarded: boarded,
      alighted: alighted,
      onboard: onboard,
    );
    final discrepancy = status == 'active' && safetyStatus == 'discrepancy';

    return DriverCard(
      borderColor: discrepancy
          ? AuthColors.error.withValues(alpha: 0.5)
          : AuthColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: _CardTitle('الرحلة الحالية')),
              TripBadge(style: tripStatusStyle(status, phase)),
            ],
          ),
          const SizedBox(height: 8),
          DriverInfoRow(
            icon: Icons.route_outlined,
            label: 'الاتجاه',
            value: tripDirectionLabel(data['direction']?.toString()),
          ),
          if (time.isNotEmpty)
            DriverInfoRow(
              icon: Icons.schedule_outlined,
              label: 'الموعد',
              value: ltr(time),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              _CountTile(label: 'المتوقعون', value: expected),
              const SizedBox(width: 8),
              _CountTile(
                label: 'الغائبون',
                value: absent,
                color: absent > 0 ? TripColors.warning : AuthColors.ink,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _CountTile(label: 'صعد', value: boarded, color: AuthColors.green),
              const SizedBox(width: 8),
              _CountTile(
                label: 'نزل',
                value: alighted,
                color: AuthColors.green,
              ),
              const SizedBox(width: 8),
              _CountTile(
                label: 'داخل الحافلة',
                value: onboard,
                color: AuthColors.blue,
              ),
            ],
          ),
          if (status == 'active' || status == 'completed') ...[
            const SizedBox(height: 12),
            TripBadge(style: safety),
          ],
          if (discrepancy) ...[
            const SizedBox(height: 12),
            const DriverMessageView(
              icon: Icons.warning_amber_rounded,
              color: AuthColors.error,
              message:
                  'تنبيه سلامة: يوجد اختلاف في عدد الطلاب. لا يمكن '
                  'إكمال الرحلة حتى يتم تسجيل نزول جميع الطلاب.',
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: FilledButton.icon(
              onPressed: onOpenTrip,
              icon: const Icon(Icons.directions_bus_outlined),
              label: Text(
                status == 'not_started' ? 'الانتقال لبدء الرحلة' : 'فتح الرحلة',
                style: const TextStyle(fontSize: 16),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AuthColors.blue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AbsencesCard extends StatelessWidget {
  const _AbsencesCard({required this.absentIds, required this.namesById});

  final Set<String> absentIds;
  final Map<String, String> namesById;

  @override
  Widget build(BuildContext context) {
    if (absentIds.isEmpty) {
      return const DriverCard(
        child: DriverMessageView(
          icon: Icons.check_circle_outline,
          color: AuthColors.green,
          message: 'لا يوجد طلاب غائبون اليوم.',
        ),
      );
    }

    final names = absentIds.map((id) {
      final name = namesById[id] ?? '';
      return name.isEmpty ? 'طالب غير معروف' : name;
    }).toList()..sort();

    return DriverCard(
      background: TripColors.warningBackground,
      borderColor: TripColors.warning.withValues(alpha: 0.35),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: TripColors.warning,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'يوجد طلاب غائبون — العدد: ${names.length}',
                  style: const TextStyle(
                    color: TripColors.warning,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final name in names)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                '• $name — غائب اليوم',
                style: const TextStyle(color: AuthColors.ink, fontSize: 15),
              ),
            ),
          const SizedBox(height: 4),
          const Text(
            'لا داعي لانتظار هؤلاء الطلاب في مواقفهم.',
            style: TextStyle(color: AuthColors.secondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AuthColors.navy,
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _CountTile extends StatelessWidget {
  const _CountTile({
    required this.label,
    required this.value,
    this.color = AuthColors.ink,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: AuthColors.page,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                color: color,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AuthColors.secondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}
