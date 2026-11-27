import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../services/driver_session_service.dart';
import '../services/driver_trip_service.dart';
import '../widgets/driver_ui.dart';

typedef _Docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>;

/// Students tab: the students assigned to the driver's bus, grouped by
/// school, with today's transport status (absent / on the bus / got off /
/// not boarded yet). Read-only; parent contact details are not shown.
class DriverStudentsTab extends StatefulWidget {
  const DriverStudentsTab({super.key});

  @override
  State<DriverStudentsTab> createState() => _DriverStudentsTabState();
}

class _DriverStudentsTabState extends State<DriverStudentsTab> {
  final String? _uid = DriverSessionService.currentUid;
  Stream<QueryDocumentSnapshot<Map<String, dynamic>>?>? _busStream;

  @override
  void initState() {
    super.initState();
    final uid = _uid;
    if (uid != null) {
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
      builder: (context, snapshot) {
        final Widget body;
        if (snapshot.hasError) {
          body = DriverErrorView(
            message: DriverSessionService.errorMessage(snapshot.error),
          );
        } else if (snapshot.connectionState == ConnectionState.waiting) {
          body = const DriverCard(
            child: DriverLoadingView(message: 'جاري تحميل الطلاب...'),
          );
        } else if (snapshot.data == null) {
          body = const DriverCard(
            child: DriverMessageView(
              icon: Icons.directions_bus_outlined,
              message: 'لا توجد حافلة مرتبطة بحسابك. تواصل مع إدارة المدرسة.',
            ),
          );
        } else {
          return _StudentsView(uid: uid, busId: snapshot.data!.id);
        }

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const DriverSectionTitle(title: 'الطلاب'),
            const SizedBox(height: 16),
            body,
          ],
        );
      },
    );
  }
}

class _StudentsView extends StatefulWidget {
  const _StudentsView({required this.uid, required this.busId});

  final String uid;
  final String busId;

  @override
  State<_StudentsView> createState() => _StudentsViewState();
}

class _StudentsViewState extends State<_StudentsView> {
  late Stream<_Docs> _tripsStream;
  late Stream<_Docs> _studentsStream;
  late Stream<_Docs> _absencesStream;
  Stream<_Docs>? _eventsStream;
  String? _eventsTripId;

  @override
  void initState() {
    super.initState();
    _createStreams();
  }

  @override
  void didUpdateWidget(covariant _StudentsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.busId != widget.busId || oldWidget.uid != widget.uid) {
      _createStreams();
    }
  }

  void _createStreams() {
    _tripsStream = DriverSessionService.todayTripsStream(widget.uid);
    _studentsStream = DriverSessionService.busStudentsStream(widget.busId);
    _absencesStream = DriverSessionService.todayAbsencesStream(widget.busId);
    _eventsStream = null;
    _eventsTripId = null;
  }

  Stream<_Docs> _eventsFor(String tripId) {
    if (_eventsStream == null || _eventsTripId != tripId) {
      _eventsTripId = tripId;
      _eventsStream = DriverTripService.tripEventsStream(
        busId: widget.busId,
        tripId: tripId,
      );
    }
    return _eventsStream!;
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
                final error =
                    tripsSnapshot.error ??
                    studentsSnapshot.error ??
                    absencesSnapshot.error;
                if (error != null) {
                  return _page(
                    DriverErrorView(
                      message: DriverSessionService.errorMessage(error),
                    ),
                  );
                }
                if (!tripsSnapshot.hasData ||
                    !studentsSnapshot.hasData ||
                    !absencesSnapshot.hasData) {
                  return _page(
                    const DriverCard(
                      child: DriverLoadingView(message: 'جاري تحميل الطلاب...'),
                    ),
                  );
                }

                final students = studentsSnapshot.data!;
                final absentIds = <String>{
                  for (final absence in absencesSnapshot.data!)
                    (absence.data()['studentId'] ?? '').toString(),
                }..remove('');
                final trip = DriverSessionService.pickCurrentTrip(
                  tripsSnapshot.data!,
                );
                final tripStatus = trip?.data()['status']?.toString();
                final started =
                    tripStatus == 'active' || tripStatus == 'completed';

                if (trip == null || !started) {
                  return _page(
                    _StudentsList(
                      students: students,
                      absentIds: absentIds,
                      rideStates: const {},
                      tripStatus: tripStatus,
                    ),
                  );
                }

                return StreamBuilder<_Docs>(
                  stream: _eventsFor(trip.id),
                  builder: (context, eventsSnapshot) {
                    if (eventsSnapshot.hasError) {
                      return _page(
                        DriverErrorView(
                          message: DriverSessionService.errorMessage(
                            eventsSnapshot.error,
                          ),
                        ),
                      );
                    }
                    return _page(
                      _StudentsList(
                        students: students,
                        absentIds: absentIds,
                        rideStates: DriverTripService.rideStates(
                          eventsSnapshot.data ?? const [],
                        ),
                        tripStatus: tripStatus,
                      ),
                    );
                  },
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _page(Widget body) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const DriverSectionTitle(
          title: 'الطلاب',
          subtitle: 'طلاب حافلتك وحالتهم اليوم',
        ),
        const SizedBox(height: 16),
        body,
      ],
    );
  }
}

class _StudentsList extends StatelessWidget {
  const _StudentsList({
    required this.students,
    required this.absentIds,
    required this.rideStates,
    required this.tripStatus,
  });

  final _Docs students;
  final Set<String> absentIds;
  final Map<String, String> rideStates;
  final String? tripStatus;

  @override
  Widget build(BuildContext context) {
    if (students.isEmpty) {
      return const DriverCard(
        child: DriverMessageView(
          icon: Icons.groups_outlined,
          message: 'لا يوجد طلاب مرتبطون بحافلتك حالياً.',
        ),
      );
    }

    // Group by school, schools and names sorted alphabetically.
    final bySchool = <String, _Docs>{};
    for (final student in students) {
      final school = (student.data()['school'] ?? '').toString().trim();
      bySchool
          .putIfAbsent(school.isEmpty ? 'مدرسة غير محددة' : school, () => [])
          .add(student);
    }
    final schools = bySchool.keys.toList()..sort();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final school in schools) ...[
          _SchoolSection(
            school: school,
            students: bySchool[school]!
              ..sort((a, b) => _name(a).compareTo(_name(b))),
            absentIds: absentIds,
            rideStates: rideStates,
            tripStatus: tripStatus,
          ),
          const SizedBox(height: 16),
        ],
      ],
    );
  }

  static String _name(QueryDocumentSnapshot<Map<String, dynamic>> student) {
    return (student.data()['name'] ?? '').toString().trim();
  }
}

class _SchoolSection extends StatelessWidget {
  const _SchoolSection({
    required this.school,
    required this.students,
    required this.absentIds,
    required this.rideStates,
    required this.tripStatus,
  });

  final String school;
  final _Docs students;
  final Set<String> absentIds;
  final Map<String, String> rideStates;
  final String? tripStatus;

  @override
  Widget build(BuildContext context) {
    return DriverCard(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.school_outlined, color: AuthColors.blue),
              const SizedBox(width: 8),
              Expanded(child: DriverCardTitle(school)),
              Text(
                '${students.length} طالب',
                style: const TextStyle(
                  color: AuthColors.secondary,
                  fontSize: 13,
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: AuthColors.border),
          for (var i = 0; i < students.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AuthColors.border),
            _StudentTile(
              data: students[i].data(),
              status: _statusFor(students[i].id),
            ),
          ],
        ],
      ),
    );
  }

  TripBadgeStyle _statusFor(String studentId) {
    if (absentIds.contains(studentId)) {
      return const TripBadgeStyle(
        label: 'غائب اليوم',
        foreground: TripColors.warning,
        background: TripColors.warningBackground,
        icon: Icons.event_busy_outlined,
      );
    }
    switch (rideStates[studentId]) {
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
    }
    if (tripStatus == 'active') {
      return const TripBadgeStyle(
        label: 'لم يصعد بعد',
        foreground: AuthColors.secondary,
        background: AuthColors.page,
        icon: Icons.schedule_outlined,
      );
    }
    if (tripStatus == 'completed') {
      return const TripBadgeStyle(
        label: 'لم يركب',
        foreground: AuthColors.secondary,
        background: AuthColors.page,
        icon: Icons.remove_circle_outline,
      );
    }
    return const TripBadgeStyle(
      label: 'بانتظار الرحلة',
      foreground: AuthColors.secondary,
      background: AuthColors.page,
      icon: Icons.schedule_outlined,
    );
  }
}

class _StudentTile extends StatelessWidget {
  const _StudentTile({required this.data, required this.status});

  final Map<String, dynamic> data;
  final TripBadgeStyle status;

  @override
  Widget build(BuildContext context) {
    final name = (data['name'] ?? '').toString().trim();
    final grade = (data['grade'] ?? '').toString().trim();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          const CircleAvatar(
            radius: 20,
            backgroundColor: TripColors.blueBackground,
            child: Icon(Icons.person_outline, color: AuthColors.blue),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name.isEmpty ? 'طالب بدون اسم' : name,
                  style: const TextStyle(
                    color: AuthColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (grade.isNotEmpty)
                  Text(
                    'الصف: $grade',
                    style: const TextStyle(
                      color: AuthColors.secondary,
                      fontSize: 13,
                    ),
                  ),
              ],
            ),
          ),
          TripBadge(style: status),
        ],
      ),
    );
  }
}
