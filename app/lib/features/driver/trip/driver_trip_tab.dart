import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../services/driver_session_service.dart';
import '../services/driver_trip_service.dart';
import '../widgets/driver_ui.dart';
import 'widgets/trip_actions_panel.dart';
import 'widgets/trip_events_card.dart';
import 'widgets/trip_guests_card.dart';

typedef _Docs = List<QueryDocumentSnapshot<Map<String, dynamic>>>;

/// Trip tab: summary, start, phase changes, live tally, students on the
/// bus, events and "confirm bus empty". All values come from Firestore;
/// all actions go through Cloud Functions.
class DriverTripTab extends StatefulWidget {
  const DriverTripTab({super.key});

  @override
  State<DriverTripTab> createState() => _DriverTripTabState();
}

class _DriverTripTabState extends State<DriverTripTab> {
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
            child: DriverLoadingView(message: 'جاري تحميل بيانات الرحلة...'),
          );
        } else if (snapshot.data == null) {
          body = const DriverCard(
            child: DriverMessageView(
              icon: Icons.directions_bus_outlined,
              message: 'لا توجد حافلة مرتبطة بحسابك. تواصل مع إدارة المدرسة.',
            ),
          );
        } else {
          final bus = snapshot.data!;
          return _TripView(
            uid: uid,
            busId: bus.id,
            busNumber: (bus.data()['busNumber'] ?? '').toString().trim(),
          );
        }

        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const DriverSectionTitle(title: 'الرحلة'),
            const SizedBox(height: 16),
            body,
          ],
        );
      },
    );
  }
}

class _TripView extends StatefulWidget {
  const _TripView({
    required this.uid,
    required this.busId,
    required this.busNumber,
  });

  final String uid;
  final String busId;
  final String busNumber;

  @override
  State<_TripView> createState() => _TripViewState();
}

class _TripViewState extends State<_TripView> {
  late Stream<_Docs> _tripsStream;
  late Stream<_Docs> _studentsStream;
  late Stream<_Docs> _absencesStream;
  Stream<_Docs>? _eventsStream;
  Stream<_Docs>? _guestsStream;
  String? _eventsTripId;

  @override
  void initState() {
    super.initState();
    _createStreams();
  }

  @override
  void didUpdateWidget(covariant _TripView oldWidget) {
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
    _guestsStream = null;
    _eventsTripId = null;
  }

  /// Events stream for [tripId], created once per trip.
  Stream<_Docs> _eventsFor(String tripId) {
    _ensureTripStreams(tripId);
    return _eventsStream!;
  }

  /// First-time students of [tripId], created once per trip.
  Stream<_Docs> _guestsFor(String tripId) {
    _ensureTripStreams(tripId);
    return _guestsStream!;
  }

  void _ensureTripStreams(String tripId) {
    if (_eventsStream == null || _eventsTripId != tripId) {
      _eventsTripId = tripId;
      _eventsStream = DriverTripService.tripEventsStream(
        busId: widget.busId,
        tripId: tripId,
      );
      _guestsStream = DriverTripService.tripGuestsStream(
        busId: widget.busId,
        tripId: tripId,
      );
    }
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
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    const DriverSectionTitle(title: 'الرحلة'),
                    const SizedBox(height: 16),
                    _buildBody(
                      tripsSnapshot,
                      studentsSnapshot,
                      absencesSnapshot,
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildBody(
    AsyncSnapshot<_Docs> tripsSnapshot,
    AsyncSnapshot<_Docs> studentsSnapshot,
    AsyncSnapshot<_Docs> absencesSnapshot,
  ) {
    final error =
        tripsSnapshot.error ?? studentsSnapshot.error ?? absencesSnapshot.error;
    if (error != null) {
      return DriverErrorView(message: DriverSessionService.errorMessage(error));
    }
    if (!tripsSnapshot.hasData ||
        !studentsSnapshot.hasData ||
        !absencesSnapshot.hasData) {
      return const DriverCard(
        child: DriverLoadingView(message: 'جاري تحميل بيانات الرحلة...'),
      );
    }

    final trip = DriverSessionService.pickCurrentTrip(tripsSnapshot.data!);
    if (trip == null) {
      return const DriverCard(
        child: DriverMessageView(
          icon: Icons.event_busy_outlined,
          message: 'لا توجد رحلة مجدولة لك اليوم.',
        ),
      );
    }

    final students = studentsSnapshot.data!;
    final studentNames = <String, String>{
      for (final student in students)
        student.id: (student.data()['name'] ?? '').toString().trim(),
    };
    final absentIds = <String>{
      for (final absence in absencesSnapshot.data!)
        (absence.data()['studentId'] ?? '').toString(),
    }..remove('');

    final data = trip.data();
    final rawExpected = data['expectedStudentIds'];
    final expectedIds = rawExpected is List
        ? rawExpected.map((id) => id.toString()).toSet()
        : <String>{};
    final expected = expectedIds.isEmpty ? students.length : expectedIds.length;
    final absent = expectedIds.isEmpty
        ? absentIds.length
        : absentIds.where(expectedIds.contains).length;

    final status = data['status']?.toString();
    final started = status == 'active' || status == 'completed';

    final summary = _SummaryCard(
      data: data,
      busNumber: widget.busNumber,
      expected: expected,
      absent: absent,
    );

    if (!started) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          summary,
          const SizedBox(height: 16),
          TripActionsPanel(
            tripId: trip.id,
            trip: data,
            busNumber: widget.busNumber,
            expected: expected,
            absent: absent,
            studentNames: studentNames,
          ),
        ],
      );
    }

    return StreamBuilder<_Docs>(
      stream: _eventsFor(trip.id),
      builder: (context, eventsSnapshot) {
        return StreamBuilder<_Docs>(
          stream: _guestsFor(trip.id),
          builder: (context, guestsSnapshot) {
            final streamError = eventsSnapshot.error ?? guestsSnapshot.error;
            final events = eventsSnapshot.data ?? const [];
            final guests = guestsSnapshot.data ?? const [];
            final onBusIds = DriverTripService.studentsOnBus(events);
            final guestNamesOnBus = <String>[
              for (final guest in guests)
                if (guest.data()['status'] == 'on_bus')
                  (guest.data()['name'] ?? '').toString().trim(),
            ];

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                summary,
                const SizedBox(height: 16),
                TripActionsPanel(
                  tripId: trip.id,
                  trip: data,
                  busNumber: widget.busNumber,
                  expected: expected,
                  absent: absent,
                  studentNames: studentNames,
                  guestNamesOnBus: guestNamesOnBus,
                ),
                if (streamError != null) ...[
                  const SizedBox(height: 16),
                  DriverErrorView(
                    message: DriverSessionService.errorMessage(streamError),
                  ),
                ],
                if (status == 'active') ...[
                  const SizedBox(height: 16),
                  TripGuestsCard(
                    tripId: trip.id,
                    phase: data['phase']?.toString(),
                    guests: guests,
                  ),
                ],
                const SizedBox(height: 16),
                _TallyCard(
                  data: data,
                  onBusNames: [
                    for (final id in onBusIds)
                      (studentNames[id] ?? '').isEmpty
                          ? 'طالب غير معروف'
                          : studentNames[id]!,
                    for (final name in guestNamesOnBus)
                      '${name.isEmpty ? 'طالب' : name} (لأول مرة)',
                  ],
                ),
                const SizedBox(height: 16),
                TripEventsCard(events: events, studentNames: studentNames),
              ],
            );
          },
        );
      },
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.data,
    required this.busNumber,
    required this.expected,
    required this.absent,
  });

  final Map<String, dynamic> data;
  final String busNumber;
  final int expected;
  final int absent;

  @override
  Widget build(BuildContext context) {
    final status = data['status']?.toString();
    final phase = data['phase']?.toString();
    final time = (data['scheduledTime'] ?? '').toString().trim();
    final toRide = expected - absent < 0 ? 0 : expected - absent;

    return DriverCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: DriverCardTitle('ملخص الرحلة')),
              TripBadge(style: tripStatusStyle(status, phase)),
            ],
          ),
          const SizedBox(height: 8),
          DriverInfoRow(
            icon: Icons.directions_bus_outlined,
            label: 'الحافلة',
            value: busNumber.isEmpty ? 'غير محدد' : ltr(busNumber),
          ),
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
              DriverCountTile(label: 'المتوقعون', value: expected),
              const SizedBox(width: 8),
              DriverCountTile(
                label: 'الغائبون',
                value: absent,
                color: absent > 0 ? TripColors.warning : AuthColors.ink,
              ),
              const SizedBox(width: 8),
              DriverCountTile(
                label: 'المتوقع ركوبهم',
                value: toRide,
                color: AuthColors.blue,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TallyCard extends StatelessWidget {
  const _TallyCard({required this.data, required this.onBusNames});

  final Map<String, dynamic> data;
  final List<String> onBusNames;

  @override
  Widget build(BuildContext context) {
    final status = data['status']?.toString();
    final safetyStatus = data['safetyStatus']?.toString();
    final boarded = DriverSessionService.count(data, 'boardedCount');
    final alighted = DriverSessionService.count(data, 'alightedCount');
    final onboard = DriverSessionService.count(data, 'onboardCount');
    final discrepancy = status == 'active' && safetyStatus == 'discrepancy';

    return DriverCard(
      borderColor: discrepancy
          ? AuthColors.error.withValues(alpha: 0.5)
          : AuthColors.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DriverCardTitle('حالة الطلاب'),
          const SizedBox(height: 10),
          Row(
            children: [
              DriverCountTile(
                label: 'صعد',
                value: boarded,
                color: AuthColors.green,
              ),
              const SizedBox(width: 8),
              DriverCountTile(
                label: 'نزل',
                value: alighted,
                color: AuthColors.green,
              ),
              const SizedBox(width: 8),
              DriverCountTile(
                label: 'داخل الحافلة',
                value: onboard,
                color: AuthColors.blue,
              ),
            ],
          ),
          const SizedBox(height: 12),
          TripBadge(
            style: tripLiveSafetyStyle(
              status: status,
              safetyStatus: safetyStatus,
              boarded: boarded,
              alighted: alighted,
              onboard: onboard,
            ),
          ),
          if (discrepancy) ...[
            const SizedBox(height: 12),
            DriverMessageView(
              icon: Icons.warning_amber_rounded,
              color: AuthColors.error,
              message:
                  'تنبيه سلامة: يوجد اختلاف في عدد الطلاب '
                  '(الفرق: ${boarded - alighted}). لا يمكن إكمال الرحلة.',
            ),
          ],
          if (status == 'active' && onBusNames.isNotEmpty) ...[
            const SizedBox(height: 10),
            const Text(
              'داخل الحافلة الآن:',
              style: TextStyle(
                color: AuthColors.secondary,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            for (final name in onBusNames)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Text(
                  '• $name',
                  style: const TextStyle(color: AuthColors.ink, fontSize: 15),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
