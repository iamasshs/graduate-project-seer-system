import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../trip_management/trip_labels.dart';
import 'device_simulator_service.dart';

/// Bus device simulator: replaces the ESP32 hardware for tests and demos.
/// Tapping a student's button simulates a bracelet tap; the route player
/// sends GPS positions every 10 seconds. Everything goes through the same
/// backend logic as the real device.
class AdminDeviceSimulatorScreen extends StatefulWidget {
  const AdminDeviceSimulatorScreen({super.key});

  @override
  State<AdminDeviceSimulatorScreen> createState() =>
      _AdminDeviceSimulatorScreenState();
}

class _LogEntry {
  const _LogEntry(this.time, this.text, {this.error = false});

  final DateTime time;
  final String text;
  final bool error;
}

class _AdminDeviceSimulatorScreenState
    extends State<AdminDeviceSimulatorScreen> {
  final _db = FirebaseFirestore.instance;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _devicesStream = _db
      .collection('devices')
      .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _busesStream = _db
      .collection('buses')
      .snapshots();

  String? _busId;
  Stream<QuerySnapshot<Map<String, dynamic>>>? _studentsStream;
  Stream<DocumentSnapshot<Map<String, dynamic>>>? _busStream;

  final List<_LogEntry> _log = [];
  String? _busyKey;
  Timer? _routeTimer;
  int _routeIndex = 0;

  @override
  void dispose() {
    _routeTimer?.cancel();
    super.dispose();
  }

  void _selectBus(String? busId) {
    _stopRoute();
    setState(() {
      _busId = busId;
      _routeIndex = 0;
      _studentsStream = busId == null
          ? null
          : _db
                .collection('students')
                .where('busId', isEqualTo: busId)
                .snapshots();
      _busStream = busId == null
          ? null
          : _db.collection('buses').doc(busId).snapshots();
    });
  }

  void _addLog(String text, {bool error = false}) {
    if (!mounted) return;
    setState(() {
      _log.insert(0, _LogEntry(DateTime.now(), text, error: error));
      if (_log.length > 30) _log.removeLast();
    });
  }

  Future<void> _run(String key, Future<void> Function() action) async {
    if (_busyKey != null) return;
    setState(() => _busyKey = key);
    try {
      await action();
    } catch (error) {
      _addLog(DeviceSimulatorService.errorMessage(error), error: true);
    } finally {
      if (mounted) setState(() => _busyKey = null);
    }
  }

  Future<void> _scanStudent(String studentId, String name) {
    return _run('scan_$studentId', () async {
      final code = await DeviceSimulatorService.scanStudent(
        busId: _busId!,
        studentId: studentId,
      );
      _addLog(
        '$name: ${DeviceSimulatorService.scanResultLabel(code)}',
        error: code == 'NO_ACTIVE_TRIP',
      );
    });
  }

  Future<void> _scanUnknown() {
    return _run('unknown', () async {
      final code = await DeviceSimulatorService.scanUnknownCard(_busId!);
      _addLog('سوار مجهول: ${DeviceSimulatorService.scanResultLabel(code)}');
    });
  }

  Future<void> _sendPoint() async {
    final busId = _busId;
    if (busId == null) return;
    final point = DeviceSimulatorService
        .demoRoute[_routeIndex % DeviceSimulatorService.demoRoute.length];
    try {
      final active = await DeviceSimulatorService.sendTelemetry(
        busId: busId,
        lat: point.$1,
        lng: point.$2,
      );
      _routeIndex += 1;
      _addLog(
        'موقع ${_routeIndex.toString()} أُرسل'
        '${active ? '' : ' (لا توجد رحلة نشطة؛ لن يظهر لولي الأمر)'}',
      );
    } catch (error) {
      _addLog(DeviceSimulatorService.errorMessage(error), error: true);
      _stopRoute();
    }
  }

  void _startRoute() {
    if (_routeTimer != null || _busId == null) return;
    _sendPoint();
    setState(() {
      _routeTimer = Timer.periodic(
        const Duration(seconds: 10),
        (_) => _sendPoint(),
      );
    });
    _addLog('بدأ تشغيل المسار (موقع كل 10 ثوانٍ)');
  }

  void _stopRoute() {
    if (_routeTimer == null) return;
    _routeTimer?.cancel();
    _routeTimer = null;
    if (mounted) setState(() {});
    _addLog('تم إيقاف المسار');
  }

  Future<void> _loseGps() {
    _stopRoute();
    return _run('gps_lost', () async {
      await DeviceSimulatorService.sendTelemetry(busId: _busId!, gpsFix: false);
      _addLog('تم إرسال «فقد إشارة GPS» — يُنشأ تنبيه إذا كانت الرحلة نشطة');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: AuthColors.page,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _devicesStream,
          builder: (context, devicesSnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _busesStream,
              builder: (context, busesSnapshot) {
                if (devicesSnapshot.hasError || busesSnapshot.hasError) {
                  return const Center(
                    child: Text(
                      'تعذر تحميل الأجهزة والحافلات',
                      style: TextStyle(color: AuthColors.error),
                    ),
                  );
                }
                if (!devicesSnapshot.hasData || !busesSnapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: AuthColors.blue),
                  );
                }
                return _buildContent(
                  devicesSnapshot.data!.docs,
                  busesSnapshot.data!.docs,
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> devices,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> buses,
  ) {
    final busNumbers = {
      for (final bus in buses)
        bus.id: (bus.data()['busNumber'] ?? bus.id).toString(),
    };
    final simulatedBuses = <String, String>{
      for (final device in devices)
        if (device.data()['status'] == 'active' &&
            (device.data()['busId'] ?? '').toString().isNotEmpty)
          device.data()['busId'].toString(): device.id,
    };

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'محاكي جهاز الحافلة',
          style: TextStyle(
            color: AuthColors.ink,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'تشغيل النظام كاملاً بدون عتاد: مسح الأساور وإرسال موقع الحافلة '
          'يمرّان بنفس منطق الجهاز الحقيقي، وتُعلَّم أحداثه بالمصدر «محاكي».',
          style: TextStyle(color: AuthColors.secondary, fontSize: 14),
        ),
        const SizedBox(height: 20),
        _card(
          title: 'الحافلة',
          icon: Icons.directions_bus_outlined,
          child: simulatedBuses.isEmpty
              ? const Text(
                  'لا توجد حافلة مربوطة بجهاز نشط.',
                  style: TextStyle(color: AuthColors.secondary),
                )
              : DropdownButtonFormField<String>(
                  initialValue: _busId,
                  style: const TextStyle(color: AuthColors.ink, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'اختر الحافلة',
                    filled: true,
                    fillColor: AuthColors.page,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AuthColors.border),
                    ),
                  ),
                  items: [
                    for (final entry in simulatedBuses.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(
                          'الحافلة ${ltr(busNumbers[entry.key] ?? entry.key)}'
                          ' · ${ltr(entry.value)}',
                        ),
                      ),
                  ],
                  onChanged: _selectBus,
                ),
        ),
        if (_busId != null) ...[
          const SizedBox(height: 16),
          _buildTripStatus(),
          const SizedBox(height: 16),
          _buildScanCard(),
          const SizedBox(height: 16),
          _buildGpsCard(),
        ],
        const SizedBox(height: 16),
        _buildLog(),
      ],
    );
  }

  Widget _buildTripStatus() {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _busStream,
      builder: (context, busSnapshot) {
        final tripId = (busSnapshot.data?.data()?['activeTripId'] ?? '')
            .toString();
        if (tripId.isEmpty) {
          return _notice(
            'لا توجد رحلة نشطة لهذه الحافلة. ابدأ رحلة من تطبيق السائق أولاً؛ '
            'المسح بدون رحلة يُحفظ ويُرسل تنبيهاً فقط.',
            warning: true,
          );
        }
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _db.collection('trips').doc(tripId).snapshots(),
          builder: (context, tripSnapshot) {
            final trip = tripSnapshot.data?.data();
            if (trip == null || trip['status'] != 'active') {
              return _notice('لا توجد رحلة نشطة لهذه الحافلة.', warning: true);
            }
            int count(String key) => trip[key] is int ? trip[key] as int : 0;
            return _card(
              title: 'الرحلة النشطة',
              icon: Icons.route_outlined,
              child: Wrap(
                spacing: 12,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TripBadge(
                    style: tripStatusStyle(
                      trip['status']?.toString(),
                      trip['phase']?.toString(),
                    ),
                  ),
                  Text(
                    tripDirectionLabel(trip['direction']?.toString()),
                    style: const TextStyle(color: AuthColors.ink),
                  ),
                  Text(
                    'صعد ${count('boardedCount')} · نزل ${count('alightedCount')}'
                    ' · داخل الحافلة ${count('onboardCount')}',
                    style: const TextStyle(
                      color: AuthColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildScanCard() {
    return _card(
      title: 'تمرير السوار',
      icon: Icons.nfc_outlined,
      child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: _studentsStream,
        builder: (context, snapshot) {
          final students = snapshot.data?.docs ?? const [];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'اضغط على الطالب لتمرير سواره: المرة الأولى صعود، والتالية '
                'نزول (بعد دقيقتين على الأقل).',
                style: TextStyle(color: AuthColors.secondary, fontSize: 13),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final student in students)
                    _actionButton(
                      key: 'scan_${student.id}',
                      icon: Icons.contactless_outlined,
                      label: (student.data()['name'] ?? 'طالب').toString(),
                      onPressed: () => _scanStudent(
                        student.id,
                        (student.data()['name'] ?? 'طالب').toString(),
                      ),
                    ),
                  _actionButton(
                    key: 'unknown',
                    icon: Icons.help_outline,
                    label: 'سوار مجهول',
                    color: TripColors.warning,
                    onPressed: _scanUnknown,
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildGpsCard() {
    final playing = _routeTimer != null;
    return _card(
      title: 'موقع الحافلة (GPS)',
      icon: Icons.satellite_alt_outlined,
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          FilledButton.icon(
            onPressed: playing ? _stopRoute : _startRoute,
            icon: Icon(playing ? Icons.pause : Icons.play_arrow),
            label: Text(playing ? 'إيقاف المسار' : 'تشغيل المسار'),
            style: FilledButton.styleFrom(
              backgroundColor: playing ? TripColors.warning : AuthColors.blue,
              foregroundColor: Colors.white,
            ),
          ),
          OutlinedButton.icon(
            onPressed: playing || _busyKey != null ? null : _sendPoint,
            icon: const Icon(Icons.my_location),
            label: const Text('إرسال موقع واحد'),
          ),
          OutlinedButton.icon(
            onPressed: _busyKey != null ? null : _loseGps,
            icon: const Icon(Icons.gps_off, color: AuthColors.error),
            label: const Text(
              'قطع إشارة GPS',
              style: TextStyle(color: AuthColors.error),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLog() {
    return _card(
      title: 'سجل المحاكي',
      icon: Icons.receipt_long_outlined,
      child: _log.isEmpty
          ? const Text(
              'لا توجد عمليات بعد.',
              style: TextStyle(color: AuthColors.secondary),
            )
          : Column(
              children: [
                for (final entry in _log)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          entry.error
                              ? Icons.error_outline
                              : Icons.check_circle_outline,
                          size: 18,
                          color: entry.error
                              ? AuthColors.error
                              : AuthColors.green,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entry.text,
                            style: const TextStyle(color: AuthColors.ink),
                          ),
                        ),
                        Text(
                          ltr(
                            '${entry.time.hour.toString().padLeft(2, '0')}:'
                            '${entry.time.minute.toString().padLeft(2, '0')}:'
                            '${entry.time.second.toString().padLeft(2, '0')}',
                          ),
                          style: const TextStyle(
                            color: AuthColors.secondary,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _actionButton({
    required String key,
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    Color color = AuthColors.blue,
  }) {
    final busy = _busyKey == key;
    return OutlinedButton.icon(
      onPressed: _busyKey != null ? null : onPressed,
      icon: busy
          ? SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(strokeWidth: 2, color: color),
            )
          : Icon(icon, color: color),
      label: Text(label, style: TextStyle(color: color)),
      style: OutlinedButton.styleFrom(
        side: BorderSide(color: color.withValues(alpha: 0.5)),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      ),
    );
  }

  Widget _notice(String text, {bool warning = false}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: warning ? TripColors.warningBackground : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: warning ? TripColors.warning : AuthColors.ink,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _card({
    required String title,
    required IconData icon,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AuthColors.blue),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  color: AuthColors.ink,
                  fontSize: 17,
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
