import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../trip_management/trip_labels.dart';
import 'download/file_download.dart';
import 'report_csv.dart';

/// Reports (Admin): trips, safety, student transportation, buses/drivers.
///
/// Read-only. All queries use a single-field filter on "day" or
/// "createdAt" (no composite index needed); school/bus filters are applied
/// locally. Each report can be exported as CSV (opens in Excel).
class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

enum _ReportTab { trips, safety, students, buses }

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  final _db = FirebaseFirestore.instance;

  late DateTime _fromDay;
  late DateTime _toDay;
  String _school = 'all';
  String _busId = 'all';
  _ReportTab _tab = _ReportTab.trips;

  late Stream<QuerySnapshot<Map<String, dynamic>>> _tripsStream;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _alertsStream;
  late Stream<QuerySnapshot<Map<String, dynamic>>> _eventsStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _busesStream = _db
      .collection('buses')
      .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _studentsStream = _db
      .collection('students')
      .snapshots();

  @override
  void initState() {
    super.initState();
    final today = _riyadhToday();
    _toDay = today;
    _fromDay = today.subtract(const Duration(days: 6));
    _subscribe();
  }

  static DateTime _riyadhToday() {
    final now = DateTime.now().toUtc().add(const Duration(hours: 3));
    return DateTime(now.year, now.month, now.day);
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  static String _dayString(DateTime day) =>
      '${day.year}-${_two(day.month)}-${_two(day.day)}';

  /// Riyadh midnight of [day] as a UTC instant (Riyadh is UTC+3).
  static Timestamp _riyadhStart(DateTime day) => Timestamp.fromDate(
    DateTime.utc(
      day.year,
      day.month,
      day.day,
    ).subtract(const Duration(hours: 3)),
  );

  void _subscribe() {
    final from = _dayString(_fromDay);
    final to = _dayString(_toDay);

    _tripsStream = _db
        .collection('trips')
        .where('day', isGreaterThanOrEqualTo: from)
        .where('day', isLessThanOrEqualTo: to)
        .snapshots();

    _eventsStream = _db
        .collection('transportEvents')
        .where('day', isGreaterThanOrEqualTo: from)
        .where('day', isLessThanOrEqualTo: to)
        .snapshots();

    _alertsStream = _db
        .collection('alerts')
        .where('createdAt', isGreaterThanOrEqualTo: _riyadhStart(_fromDay))
        .where(
          'createdAt',
          isLessThan: _riyadhStart(_toDay.add(const Duration(days: 1))),
        )
        .snapshots();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: AuthColors.page,
        child: _nested(
          [
            _busesStream,
            _studentsStream,
            _tripsStream,
            _alertsStream,
            _eventsStream,
          ],
          (snapshots) {
            final error = snapshots.any((snap) => snap.hasError);
            if (error) {
              return const Center(
                child: Text(
                  'تعذر تحميل بيانات التقارير',
                  style: TextStyle(color: AuthColors.error),
                ),
              );
            }
            if (snapshots.any((snap) => !snap.hasData)) {
              return const Center(
                child: CircularProgressIndicator(color: AuthColors.blue),
              );
            }
            return _buildPage(
              _ReportData.from(
                buses: snapshots[0].data!.docs,
                students: snapshots[1].data!.docs,
                trips: snapshots[2].data!.docs,
                alerts: snapshots[3].data!.docs,
                events: snapshots[4].data!.docs,
                school: _school,
                busId: _busId,
              ),
            );
          },
        ),
      ),
    );
  }

  /// Nests one StreamBuilder per stream and gives all snapshots to [builder].
  Widget _nested(
    List<Stream<QuerySnapshot<Map<String, dynamic>>>> streams,
    Widget Function(List<AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>>>)
    builder, [
    List<AsyncSnapshot<QuerySnapshot<Map<String, dynamic>>>> collected =
        const [],
  ]) {
    if (collected.length == streams.length) return builder(collected);
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: streams[collected.length],
      builder: (context, snapshot) =>
          _nested(streams, builder, [...collected, snapshot]),
    );
  }

  Widget _buildPage(_ReportData data) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'التقارير',
          style: TextStyle(
            color: AuthColors.ink,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'تقارير الرحلات والسلامة ونقل الطلاب، مع التصدير إلى Excel (CSV)',
          style: TextStyle(color: AuthColors.secondary, fontSize: 14),
        ),
        const SizedBox(height: 20),
        _buildFilters(data),
        const SizedBox(height: 16),
        _buildTabs(),
        const SizedBox(height: 16),
        switch (_tab) {
          _ReportTab.trips => _tripsReport(data),
          _ReportTab.safety => _safetyReport(data),
          _ReportTab.students => _studentsReport(data),
          _ReportTab.buses => _busesReport(data),
        },
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Filters & tabs
  // -------------------------------------------------------------------------

  Widget _buildFilters(_ReportData data) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuthColors.border),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          _dateButton('من', _fromDay, (day) {
            _fromDay = day;
            if (_toDay.isBefore(_fromDay)) _toDay = _fromDay;
          }),
          _dateButton('إلى', _toDay, (day) {
            _toDay = day;
            if (_fromDay.isAfter(_toDay)) _fromDay = _toDay;
          }),
          _dropdown(
            label: 'المدرسة',
            value: _school,
            items: {
              'all': 'كل المدارس',
              for (final school in data.allSchools) school: school,
            },
            onChanged: (value) => setState(() => _school = value),
          ),
          _dropdown(
            label: 'الحافلة',
            value: _busId,
            items: {
              'all': 'كل الحافلات',
              for (final entry in data.busNumbers.entries)
                entry.key: 'الحافلة ${entry.value}',
            },
            onChanged: (value) => setState(() => _busId = value),
          ),
        ],
      ),
    );
  }

  Widget _dateButton(
    String label,
    DateTime value,
    void Function(DateTime) apply,
  ) {
    return OutlinedButton.icon(
      onPressed: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2025),
          lastDate: _riyadhToday(),
          helpText: 'اختر التاريخ',
          cancelText: 'إلغاء',
          confirmText: 'تأكيد',
        );
        if (picked == null || !mounted) return;
        setState(() {
          apply(picked);
          _subscribe();
        });
      },
      icon: const Icon(Icons.calendar_today_outlined, size: 18),
      label: Text('$label: ${ltr(_dayString(value))}'),
      style: OutlinedButton.styleFrom(
        foregroundColor: AuthColors.ink,
        side: const BorderSide(color: AuthColors.border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required Map<String, String> items,
    required ValueChanged<String> onChanged,
  }) {
    final safeValue = items.containsKey(value) ? value : 'all';
    return SizedBox(
      width: 240,
      child: DropdownButtonFormField<String>(
        initialValue: safeValue,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: AuthColors.page,
          isDense: true,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: AuthColors.border),
          ),
        ),
        dropdownColor: Colors.white,
        items: [
          for (final entry in items.entries)
            DropdownMenuItem(
              value: entry.key,
              child: Text(entry.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (selected) {
          if (selected != null) onChanged(selected);
        },
      ),
    );
  }

  Widget _buildTabs() {
    const labels = {
      _ReportTab.trips: 'الرحلات',
      _ReportTab.safety: 'السلامة',
      _ReportTab.students: 'نقل الطلاب',
      _ReportTab.buses: 'الحافلات والسائقون',
    };
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in labels.entries)
          ChoiceChip(
            label: Text(entry.value),
            selected: _tab == entry.key,
            onSelected: (_) => setState(() => _tab = entry.key),
            showCheckmark: false,
            backgroundColor: Colors.white,
            selectedColor: TripColors.blueBackground,
            side: BorderSide(
              color: _tab == entry.key ? AuthColors.blue : AuthColors.border,
            ),
            labelStyle: TextStyle(
              color: _tab == entry.key ? AuthColors.blue : AuthColors.secondary,
              fontWeight: FontWeight.w600,
            ),
          ),
      ],
    );
  }

  // -------------------------------------------------------------------------
  // Reports
  // -------------------------------------------------------------------------

  Widget _tripsReport(_ReportData data) {
    final trips = data.trips;
    int count(String status) =>
        trips.where((trip) => trip['status'] == status).length;
    final withDiscrepancy = trips
        .where((trip) => data.isDiscrepancyTrip(trip))
        .length;

    const headers = [
      'التاريخ',
      'الحافلة',
      'الاتجاه',
      'السائق',
      'المدرسة',
      'الحالة',
      'صعد',
      'نزل',
      'اختلاف في العدد',
    ];
    final rows = [
      for (final trip in trips)
        [
          trip['day'],
          trip['busNumber'],
          tripDirectionLabel(trip['direction']?.toString()),
          trip['driverName'],
          trip['school'],
          tripStatusStyle(
            trip['status']?.toString(),
            trip['phase']?.toString(),
          ).label,
          trip['boardedCount'] ?? 0,
          trip['alightedCount'] ?? 0,
          data.isDiscrepancyTrip(trip) ? 'نعم' : 'لا',
        ],
    ];

    return _ReportSection(
      summary: [
        _Stat('إجمالي الرحلات', trips.length, AuthColors.blue),
        _Stat('مكتملة', count('completed'), AuthColors.green),
        _Stat('نشطة', count('active'), AuthColors.blue),
        _Stat('لم تبدأ', count('not_started'), AuthColors.secondary),
        _Stat('ملغاة', count('cancelled'), AuthColors.secondary),
        _Stat('فيها اختلاف', withDiscrepancy, AuthColors.error),
      ],
      tableTitle: 'جدول الرحلات',
      headers: headers,
      rows: rows,
      onExport: () => _export('trips', headers, rows),
    );
  }

  Widget _safetyReport(_ReportData data) {
    final alerts = data.alerts;
    final tally = alerts.where((a) => a['type'] == 'tally_mismatch').toList();
    int status(List<Map<String, dynamic>> list, String value) =>
        list.where((a) => (a['status'] ?? 'open') == value).length;

    const headers = [
      'الوقت',
      'النوع',
      'الخطورة',
      'الحالة',
      'الحافلة',
      'المدرسة',
      'صعد',
      'نزل',
      'ملاحظة المعالجة',
    ];
    final rows = [
      for (final alert in alerts)
        [
          formatRiyadhTimestamp(alert['createdAt']) ?? '',
          alertTypeLabel(alert['type']?.toString()),
          alertSeverityStyle(alert['severity']?.toString()).label,
          alertStatusStyle(alert['status']?.toString()).label,
          data.busNumbers[alert['busId']] ?? alert['busId'] ?? '',
          alert['school'] ?? '',
          _detail(alert, 'boarded'),
          _detail(alert, 'alighted'),
          alert['resolutionNote'] ?? '',
        ],
    ];

    return _ReportSection(
      summary: [
        _Stat('كل التنبيهات', alerts.length, AuthColors.blue),
        _Stat('اختلاف في العدد', tally.length, AuthColors.error),
        _Stat('اختلافات معالجة', status(tally, 'resolved'), AuthColors.green),
        _Stat('مفتوحة', status(alerts, 'open'), AuthColors.error),
        _Stat('قيد المتابعة', status(alerts, 'acknowledged'), AuthColors.blue),
        _Stat('تمت المعالجة', status(alerts, 'resolved'), AuthColors.green),
      ],
      tableTitle: 'سجل التنبيهات',
      headers: headers,
      rows: rows,
      onExport: () => _export('safety', headers, rows),
    );
  }

  Widget _studentsReport(_ReportData data) {
    const headers = ['الطالب', 'المدرسة', 'الصعود', 'النزول', 'الغياب'];
    final rows = [
      for (final row in data.studentRows)
        [row.name, row.school, row.boardings, row.alightings, row.absences],
    ];
    final totalBoardings = data.studentRows.fold<int>(
      0,
      (total, row) => total + row.boardings,
    );
    final totalAlightings = data.studentRows.fold<int>(
      0,
      (total, row) => total + row.alightings,
    );
    final totalAbsences = data.studentRows.fold<int>(
      0,
      (total, row) => total + row.absences,
    );

    return _ReportSection(
      summary: [
        _Stat('طلاب لهم حركة', data.studentRows.length, AuthColors.blue),
        _Stat('مرات الصعود', totalBoardings, AuthColors.green),
        _Stat('مرات النزول', totalAlightings, AuthColors.green),
        _Stat('أيام الغياب', totalAbsences, TripColors.warning),
      ],
      tableTitle: 'حركة الطلاب',
      headers: headers,
      rows: rows,
      onExport: () => _export('students', headers, rows),
    );
  }

  Widget _busesReport(_ReportData data) {
    const busHeaders = [
      'الحافلة',
      'الرحلات',
      'مكتملة',
      'ملغاة',
      'فيها اختلاف',
      'إجمالي الصعود',
    ];
    final busRows = [
      for (final row in data.groupTrips((trip) => trip['busId']))
        [
          data.busNumbers[row.key] ?? row.key,
          row.total,
          row.completed,
          row.cancelled,
          row.discrepancies,
          row.boarded,
        ],
    ];

    const driverHeaders = [
      'السائق',
      'الرحلات',
      'مكتملة',
      'ملغاة',
      'فيها اختلاف',
      'إجمالي الصعود',
    ];
    final driverRows = [
      for (final row in data.groupTrips((trip) => trip['driverName']))
        [
          row.key.isEmpty ? 'غير محدد' : row.key,
          row.total,
          row.completed,
          row.cancelled,
          row.discrepancies,
          row.boarded,
        ],
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ReportSection(
          summary: const [],
          tableTitle: 'تقرير الحافلات',
          headers: busHeaders,
          rows: busRows,
          onExport: () => _export('buses', busHeaders, busRows),
        ),
        const SizedBox(height: 16),
        _ReportSection(
          summary: const [],
          tableTitle: 'تقرير السائقين',
          headers: driverHeaders,
          rows: driverRows,
          onExport: () => _export('drivers', driverHeaders, driverRows),
        ),
      ],
    );
  }

  static Object _detail(Map<String, dynamic> alert, String key) {
    final details = alert['details'];
    if (alert['type'] != 'tally_mismatch' || details is! Map) return '';
    return details[key] ?? '';
  }

  Future<void> _export(
    String name,
    List<String> headers,
    List<List<Object?>> rows,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final fileName =
          'seer_${name}_${_dayString(_fromDay)}_${_dayString(_toDay)}.csv';
      await downloadTextFile(
        fileName: fileName,
        content: buildCsv(headers, rows),
      );
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: AuthColors.green,
          content: Text(
            'تم تصدير الملف $fileName',
            style: const TextStyle(color: Colors.white),
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(
          backgroundColor: AuthColors.error,
          content: Text(
            'تعذر تصدير الملف',
            style: TextStyle(color: Colors.white),
          ),
        ),
      );
    }
  }
}

// ---------------------------------------------------------------------------
// Data preparation (pure, no UI)
// ---------------------------------------------------------------------------

class _StudentRow {
  _StudentRow(this.name, this.school);

  final String name;
  final String school;
  int boardings = 0;
  int alightings = 0;
  int absences = 0;
}

class _TripGroup {
  _TripGroup(this.key);

  final String key;
  int total = 0;
  int completed = 0;
  int cancelled = 0;
  int discrepancies = 0;
  int boarded = 0;
}

class _ReportData {
  _ReportData({
    required this.trips,
    required this.alerts,
    required this.studentRows,
    required this.busNumbers,
    required this.allSchools,
    required this.discrepancyTripIds,
  });

  final List<Map<String, dynamic>> trips;
  final List<Map<String, dynamic>> alerts;
  final List<_StudentRow> studentRows;
  final Map<String, String> busNumbers;
  final List<String> allSchools;
  final Set<String> discrepancyTripIds;

  bool isDiscrepancyTrip(Map<String, dynamic> trip) =>
      discrepancyTripIds.contains(trip['_id']) ||
      trip['safetyStatus'] == 'discrepancy';

  List<_TripGroup> groupTrips(Object? Function(Map<String, dynamic>) keyOf) {
    final groups = <String, _TripGroup>{};
    for (final trip in trips) {
      final key = keyOf(trip)?.toString() ?? '';
      final group = groups.putIfAbsent(key, () => _TripGroup(key));
      group.total++;
      if (trip['status'] == 'completed') group.completed++;
      if (trip['status'] == 'cancelled') group.cancelled++;
      if (isDiscrepancyTrip(trip)) group.discrepancies++;
      final boarded = trip['boardedCount'];
      if (boarded is num) group.boarded += boarded.toInt();
    }
    return groups.values.toList()..sort((a, b) => a.key.compareTo(b.key));
  }

  factory _ReportData.from({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> buses,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> students,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> trips,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> alerts,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> events,
    required String school,
    required String busId,
  }) {
    final busNumbers = {
      for (final bus in buses)
        bus.id: bus.data()['busNumber']?.toString() ?? bus.id,
    };
    final studentInfo = {
      for (final student in students) student.id: student.data(),
    };

    bool busMatches(Object? value) => busId == 'all' || value == busId;
    bool schoolMatches(Object? value) => school == 'all' || value == school;

    final allTrips = [
      for (final trip in trips) {...trip.data(), '_id': trip.id},
    ];
    final schools = <String>{
      for (final trip in allTrips)
        if ((trip['school']?.toString() ?? '').isNotEmpty)
          trip['school'].toString(),
      for (final student in studentInfo.values)
        if ((student['school']?.toString() ?? '').isNotEmpty)
          student['school'].toString(),
    }.toList()..sort();

    final filteredTrips =
        allTrips
            .where((t) => busMatches(t['busId']) && schoolMatches(t['school']))
            .toList()
          ..sort((a, b) {
            final byDay = (b['day']?.toString() ?? '').compareTo(
              a['day']?.toString() ?? '',
            );
            if (byDay != 0) return byDay;
            return (a['scheduledTime']?.toString() ?? '').compareTo(
              b['scheduledTime']?.toString() ?? '',
            );
          });

    final allAlerts = [for (final alert in alerts) alert.data()];
    final filteredAlerts =
        allAlerts
            .where((a) => busMatches(a['busId']) && schoolMatches(a['school']))
            .toList()
          ..sort((a, b) {
            final aTime = a['createdAt'];
            final bTime = b['createdAt'];
            if (aTime is Timestamp && bTime is Timestamp) {
              return bTime.compareTo(aTime);
            }
            return 0;
          });

    final discrepancyTripIds = {
      for (final alert in allAlerts)
        if (alert['type'] == 'tally_mismatch' && alert['tripId'] != null)
          alert['tripId'].toString(),
    };

    final rowsByStudent = <String, _StudentRow>{};
    for (final event in events) {
      final data = event.data();
      final studentId = data['studentId']?.toString() ?? '';
      if (studentId.isEmpty || !busMatches(data['busId'])) continue;
      final info = studentInfo[studentId];
      final studentSchool = info?['school']?.toString() ?? '';
      if (!schoolMatches(studentSchool)) continue;

      final row = rowsByStudent.putIfAbsent(
        studentId,
        () =>
            _StudentRow(info?['name']?.toString() ?? studentId, studentSchool),
      );
      switch (data['type']) {
        case 'boarding':
          row.boardings++;
        case 'alighting':
        case 'arrival':
          row.alightings++;
        case 'absence':
          row.absences++;
      }
    }
    final studentRows = rowsByStudent.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));

    return _ReportData(
      trips: filteredTrips,
      alerts: filteredAlerts,
      studentRows: studentRows,
      busNumbers: busNumbers,
      allSchools: schools,
      discrepancyTripIds: discrepancyTripIds,
    );
  }
}

// ---------------------------------------------------------------------------
// UI building blocks
// ---------------------------------------------------------------------------

class _Stat {
  const _Stat(this.label, this.value, this.color);

  final String label;
  final int value;
  final Color color;
}

class _ReportSection extends StatelessWidget {
  const _ReportSection({
    required this.summary,
    required this.tableTitle,
    required this.headers,
    required this.rows,
    required this.onExport,
  });

  final List<_Stat> summary;
  final String tableTitle;
  final List<String> headers;
  final List<List<Object?>> rows;
  final VoidCallback onExport;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary.isNotEmpty) ...[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final stat in summary)
                Container(
                  width: 190,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AuthColors.border),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          stat.label,
                          style: const TextStyle(
                            color: AuthColors.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      Text(
                        '${stat.value}',
                        style: TextStyle(
                          color: stat.color,
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        Container(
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
                  Expanded(
                    child: Text(
                      '$tableTitle (${rows.length})',
                      style: const TextStyle(
                        color: AuthColors.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: rows.isEmpty ? null : onExport,
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: const Text('تصدير CSV'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AuthColors.blue,
                      foregroundColor: Colors.white,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(12),
                  child: Text(
                    'لا توجد بيانات في الفترة والتصفية المختارة.',
                    style: TextStyle(color: AuthColors.secondary),
                  ),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowColor: WidgetStateProperty.all(AuthColors.page),
                    columns: [
                      for (final header in headers)
                        DataColumn(
                          label: Text(
                            header,
                            style: const TextStyle(
                              color: AuthColors.ink,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                    rows: [
                      for (final row in rows)
                        DataRow(
                          cells: [
                            for (final cell in row)
                              DataCell(
                                Text(
                                  cell?.toString() ?? '',
                                  style: const TextStyle(
                                    color: AuthColors.secondary,
                                  ),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
