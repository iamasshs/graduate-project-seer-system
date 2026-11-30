import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../../screens/auth/auth_ui.dart';
import '../trip_management/trip_labels.dart';
import '../trip_management/widgets/trip_details_dialog.dart';

/// Live tracking (Admin): bus positions from the SEER devices.
///
/// Positions come from devices/{id}.lastLocation, written only by the
/// deviceTelemetry Cloud Function (ADMIN read rule). Map tiles are from
/// OpenStreetMap (no API key); attribution is shown as required.
class AdminLiveTrackingScreen extends StatefulWidget {
  const AdminLiveTrackingScreen({super.key});

  @override
  State<AdminLiveTrackingScreen> createState() =>
      _AdminLiveTrackingScreenState();
}

/// One bus on the map, joined from devices + buses + active trips.
class _TrackedBus {
  const _TrackedBus({
    required this.deviceId,
    required this.device,
    required this.busId,
    required this.bus,
    required this.trip,
    required this.tripId,
    required this.driverName,
  });

  final String deviceId;
  final Map<String, dynamic> device;
  final String busId;
  final Map<String, dynamic>? bus;
  final Map<String, dynamic>? trip;
  final String? tripId;
  final String driverName;

  bool get online => device['online'] == true;

  String get busNumber {
    final number = bus?['busNumber']?.toString() ?? '';
    return number.isEmpty ? busId : number;
  }

  LatLng? get position {
    final location = device['lastLocation'];
    if (location is! Map) return null;
    final lat = location['latitude'];
    final lng = location['longitude'];
    if (lat is! num || lng is! num) return null;
    return LatLng(lat.toDouble(), lng.toDouble());
  }

  Object? get positionTime {
    final location = device['lastLocation'];
    return location is Map ? location['at'] : null;
  }
}

class _AdminLiveTrackingScreenState extends State<AdminLiveTrackingScreen> {
  static const _riyadh = LatLng(24.7136, 46.6753);

  final MapController _mapController = MapController();
  String? _selectedDeviceId;

  final _db = FirebaseFirestore.instance;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _devicesStream = _db
      .collection('devices')
      .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _busesStream = _db
      .collection('buses')
      .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _tripsStream = _db
      .collection('trips')
      .where('status', isEqualTo: 'active')
      .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _driversStream = _db
      .collection('users')
      .where('role', isEqualTo: 'driver')
      .snapshots();

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: AuthColors.page,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _devicesStream,
          builder: (context, devicesSnap) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _busesStream,
              builder: (context, busesSnap) {
                return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: _tripsStream,
                  builder: (context, tripsSnap) {
                    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _driversStream,
                      builder: (context, driversSnap) {
                        if (devicesSnap.hasError || busesSnap.hasError) {
                          return const Center(
                            child: Text(
                              'تعذر تحميل بيانات التتبع',
                              style: TextStyle(color: AuthColors.error),
                            ),
                          );
                        }
                        if (!devicesSnap.hasData || !busesSnap.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(
                              color: AuthColors.blue,
                            ),
                          );
                        }

                        final tracked = _join(
                          devices: devicesSnap.data!.docs,
                          buses: busesSnap.data!.docs,
                          trips: tripsSnap.data?.docs ?? const [],
                          drivers: driversSnap.data?.docs ?? const [],
                        );
                        return _buildPage(tracked);
                      },
                    );
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }

  List<_TrackedBus> _join({
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> devices,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> buses,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> trips,
    required List<QueryDocumentSnapshot<Map<String, dynamic>>> drivers,
  }) {
    final busById = {for (final bus in buses) bus.id: bus.data()};
    final tripByBus = {
      for (final trip in trips) trip.data()['busId']?.toString() ?? '': trip,
    };
    final driverNames = {
      for (final driver in drivers)
        driver.id: driver.data()['name']?.toString() ?? '',
    };

    final result = <_TrackedBus>[];
    for (final device in devices) {
      final data = device.data();
      final busId = data['busId']?.toString() ?? '';
      final bus = busById[busId];
      final tripDoc = tripByBus[busId];
      final driverId = bus?['driverId']?.toString() ?? '';
      final tripDriver = tripDoc?.data()['driverName']?.toString() ?? '';

      result.add(
        _TrackedBus(
          deviceId: device.id,
          device: data,
          busId: busId,
          bus: bus,
          trip: tripDoc?.data(),
          tripId: tripDoc?.id,
          driverName: tripDriver.isNotEmpty
              ? tripDriver
              : (driverNames[driverId] ?? ''),
        ),
      );
    }

    result.sort((a, b) => a.busNumber.compareTo(b.busNumber));
    return result;
  }

  Widget _buildPage(List<_TrackedBus> tracked) {
    _TrackedBus? selected;
    for (final item in tracked) {
      if (item.deviceId == _selectedDeviceId) selected = item;
    }

    final withPosition = tracked.where((item) => item.position != null);
    final initialCenter = withPosition.isEmpty
        ? _riyadh
        : withPosition.first.position!;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'التتبع المباشر',
          style: TextStyle(
            color: AuthColors.ink,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'مواقع الحافلات من أجهزة GPS في الحافلات (آخر موقع مُرسل)',
          style: TextStyle(color: AuthColors.secondary, fontSize: 14),
        ),
        const SizedBox(height: 20),
        _buildMap(tracked, initialCenter),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final list = _buildBusList(tracked);
            final details = _buildSelectedDetails(selected);
            if (constraints.maxWidth < 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [list, const SizedBox(height: 16), details],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: list),
                const SizedBox(width: 16),
                Expanded(child: details),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildMap(List<_TrackedBus> tracked, LatLng initialCenter) {
    final markers = <Marker>[
      for (final item in tracked)
        if (item.position != null)
          Marker(
            point: item.position!,
            width: 120,
            height: 64,
            child: GestureDetector(
              onTap: () => setState(() => _selectedDeviceId = item.deviceId),
              child: _BusMarker(
                label: item.busNumber,
                online: item.online,
                selected: item.deviceId == _selectedDeviceId,
              ),
            ),
          ),
    ];

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: Container(
        height: 460,
        decoration: BoxDecoration(
          border: Border.all(color: AuthColors.border),
          borderRadius: BorderRadius.circular(14),
        ),
        // The map itself is laid out left-to-right.
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: FlutterMap(
            mapController: _mapController,
            options: MapOptions(initialCenter: initialCenter, initialZoom: 12),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.seer.admin',
              ),
              MarkerLayer(markers: markers),
              const RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBusList(List<_TrackedBus> tracked) {
    return _Panel(
      title: 'الحافلات (${tracked.length})',
      icon: Icons.directions_bus_outlined,
      child: tracked.isEmpty
          ? const Text(
              'لا توجد أجهزة SEER مسجلة. سجّل جهازًا واربطه بحافلة.',
              style: TextStyle(color: AuthColors.secondary),
            )
          : Column(
              children: [
                for (final item in tracked)
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      setState(() => _selectedDeviceId = item.deviceId);
                      final position = item.position;
                      if (position != null) {
                        _mapController.move(position, 15);
                      }
                    },
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: item.deviceId == _selectedDeviceId
                            ? TripColors.blueBackground
                            : AuthColors.page,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: item.deviceId == _selectedDeviceId
                              ? AuthColors.blue
                              : AuthColors.border,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.circle,
                            size: 12,
                            color: item.online
                                ? AuthColors.green
                                : AuthColors.error,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'الحافلة ${item.busNumber}',
                                  style: const TextStyle(
                                    color: AuthColors.ink,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  item.position == null
                                      ? 'لا يوجد موقع GPS بعد'
                                      : (item.trip != null
                                            ? 'في رحلة نشطة'
                                            : 'لا توجد رحلة نشطة'),
                                  style: const TextStyle(
                                    color: AuthColors.secondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Text(
                            item.online ? 'متصل' : 'غير متصل',
                            style: TextStyle(
                              color: item.online
                                  ? AuthColors.green
                                  : AuthColors.error,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _buildSelectedDetails(_TrackedBus? item) {
    if (item == null) {
      return const _Panel(
        title: 'الحافلة المختارة',
        icon: Icons.info_outline,
        child: Text(
          'اختر حافلة من القائمة أو من الخريطة لعرض تفاصيلها.',
          style: TextStyle(color: AuthColors.secondary),
        ),
      );
    }

    final trip = item.trip;
    final position = item.position;
    final device = item.device;
    String yesNo(bool ok) => ok ? 'يعمل' : 'لا يعمل';

    final lines = <String>[
      'السائق: ${item.driverName.isEmpty ? 'غير متوفر' : item.driverName}',
      'المدرسة: ${item.bus?['school'] ?? 'غير متوفرة'}',
      'الجهاز: ${ltr(item.deviceId)} · '
          '${item.online ? 'متصل' : 'غير متصل'}',
      'قارئ RFID: ${yesNo(device['rfidOk'] == true)} · '
          'إشارة GPS: ${yesNo(device['gpsFix'] == true)}',
      'آخر اتصال: ${ltr(formatRiyadhTimestamp(device['lastSeenAt']) ?? '—')}',
      if (position != null)
        'الموقع: ${ltr('${position.latitude.toStringAsFixed(5)}, '
        '${position.longitude.toStringAsFixed(5)}')}',
      'آخر تحديث للموقع: '
          '${ltr(formatRiyadhTimestamp(item.positionTime) ?? '—')}',
    ];

    return _Panel(
      title: 'الحافلة ${item.busNumber}',
      icon: Icons.directions_bus_filled_outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                line,
                style: const TextStyle(
                  color: AuthColors.secondary,
                  fontSize: 14,
                  height: 1.5,
                ),
              ),
            ),
          const Divider(height: 20, color: AuthColors.border),
          if (trip == null)
            const Text(
              'لا توجد رحلة نشطة لهذه الحافلة الآن.',
              style: TextStyle(color: AuthColors.secondary),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    tripDirectionLabel(trip['direction']?.toString()),
                    style: const TextStyle(
                      color: AuthColors.ink,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                TripBadge(
                  style: tripStatusStyle(
                    trip['status']?.toString(),
                    trip['phase']?.toString(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'صعد ${trip['boardedCount'] ?? 0} · '
              'نزل ${trip['alightedCount'] ?? 0} · '
              'داخل الحافلة ${trip['onboardCount'] ?? 0}',
              style: const TextStyle(color: AuthColors.secondary),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: item.tripId == null
                  ? null
                  : () => showTripDetailsDialog(
                      context: context,
                      tripId: item.tripId!,
                    ),
              icon: const Icon(Icons.route_outlined, size: 18),
              label: const Text('عرض تفاصيل الرحلة'),
              style: OutlinedButton.styleFrom(
                foregroundColor: AuthColors.blue,
                side: const BorderSide(color: AuthColors.border),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BusMarker extends StatelessWidget {
  const _BusMarker({
    required this.label,
    required this.online,
    required this.selected,
  });

  final String label;
  final bool online;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final color = online ? AuthColors.green : AuthColors.error;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
            color: selected ? AuthColors.navy : Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AuthColors.ink,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 2),
          ),
          child: const Icon(
            Icons.directions_bus,
            color: Colors.white,
            size: 18,
          ),
        ),
      ],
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
