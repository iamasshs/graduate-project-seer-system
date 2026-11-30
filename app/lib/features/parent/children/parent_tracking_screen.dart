import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../../driver/widgets/driver_ui.dart';
import '../services/parent_overview_service.dart';
import '../widgets/parent_ui.dart';

/// Live bus tracking for one child: map with the bus position (only while
/// the trip is active), bus information card and trip progress.
/// Refreshes every 10 seconds while open.
class ParentTrackingScreen extends StatefulWidget {
  const ParentTrackingScreen({
    super.key,
    required this.controller,
    required this.studentId,
  });

  final ParentOverviewController controller;
  final String studentId;

  @override
  State<ParentTrackingScreen> createState() => _ParentTrackingScreenState();
}

class _ParentTrackingScreenState extends State<ParentTrackingScreen> {
  // Riyadh, used only until the first bus position arrives.
  static const LatLng _defaultCenter = LatLng(24.7136, 46.6753);

  final MapController _mapController = MapController();
  Timer? _timer;
  bool _followBus = true;

  @override
  void initState() {
    super.initState();
    widget.controller.refresh(silent: true);
    _timer = Timer.periodic(const Duration(seconds: 10), (_) {
      widget.controller.refresh(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  ParentChild? _findChild(ParentOverviewState state) {
    for (final child in state.data?.children ?? const <ParentChild>[]) {
      if (child.studentId == widget.studentId) return child;
    }
    return null;
  }

  void _recenter(LatLng? position) {
    if (position == null) return;
    setState(() => _followBus = true);
    _mapController.move(position, 15);
  }

  Future<void> _callDriver(String phone) async {
    final opened = await launchUrl(Uri(scheme: 'tel', path: phone));
    if (!opened && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'تعذر فتح تطبيق الاتصال.',
            textDirection: TextDirection.rtl,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AuthColors.page,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          foregroundColor: AuthColors.navy,
          elevation: 0,
          title: const Text(
            'تتبع الحافلة',
            style: TextStyle(
              color: AuthColors.navy,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          bottom: const PreferredSize(
            preferredSize: Size.fromHeight(1),
            child: Divider(height: 1, color: AuthColors.border),
          ),
        ),
        body: DefaultTextStyle.merge(
          style: const TextStyle(color: AuthColors.ink),
          child: ValueListenableBuilder<ParentOverviewState>(
            valueListenable: widget.controller.state,
            builder: (context, state, _) {
              final child = _findChild(state);
              if (child == null) {
                return Padding(
                  padding: const EdgeInsets.all(20),
                  child: state.loading
                      ? const DriverCard(
                          child: DriverLoadingView(
                            message: 'جاري تحميل بيانات الحافلة...',
                          ),
                        )
                      : DriverErrorView(
                          message: state.error ?? 'لم يتم العثور على الطالب.',
                        ),
                );
              }
              return _buildContent(child);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildContent(ParentChild child) {
    final bus = child.bus;
    final location = bus?.location;
    final position = location == null
        ? null
        : LatLng(location.latitude, location.longitude);

    if (position != null && _followBus) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _mapController.move(position, _mapController.camera.zoom);
      });
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _buildMap(position, location),
        const SizedBox(height: 16),
        _BusInfoCard(child: child, onCall: _callDriver),
        const SizedBox(height: 16),
        _TripProgressCard(child: child),
      ],
    );
  }

  Widget _buildMap(LatLng? position, ParentBusLocation? location) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Container(
        height: 340,
        decoration: BoxDecoration(
          border: Border.all(color: AuthColors.border),
          borderRadius: BorderRadius.circular(18),
        ),
        child: Stack(
          children: [
            // The map itself is laid out left-to-right.
            Directionality(
              textDirection: TextDirection.ltr,
              child: FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: position ?? _defaultCenter,
                  initialZoom: position == null ? 11 : 15,
                  onPositionChanged: (_, hasGesture) {
                    if (hasGesture && _followBus) {
                      setState(() => _followBus = false);
                    }
                  },
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.seer.parent',
                  ),
                  if (position != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: position,
                          width: 46,
                          height: 46,
                          child: const _BusMarker(),
                        ),
                      ],
                    ),
                  const RichAttributionWidget(
                    attributions: [
                      TextSourceAttribution('OpenStreetMap contributors'),
                    ],
                  ),
                ],
              ),
            ),
            // Zoom and re-center controls.
            PositionedDirectional(
              top: 10,
              start: 10,
              child: Column(
                children: [
                  _MapButton(
                    icon: Icons.add,
                    tooltip: 'تكبير',
                    onTap: () => _mapController.move(
                      _mapController.camera.center,
                      _mapController.camera.zoom + 1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _MapButton(
                    icon: Icons.remove,
                    tooltip: 'تصغير',
                    onTap: () => _mapController.move(
                      _mapController.camera.center,
                      _mapController.camera.zoom - 1,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _MapButton(
                    icon: Icons.my_location,
                    tooltip: 'توسيط الحافلة',
                    onTap: position == null ? null : () => _recenter(position),
                  ),
                ],
              ),
            ),
            if (position == null)
              Positioned(
                left: 12,
                right: 12,
                bottom: 30,
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AuthColors.border),
                  ),
                  child: const Text(
                    'يظهر موقع الحافلة أثناء الرحلة فقط.',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(color: AuthColors.secondary),
                  ),
                ),
              )
            else
              Positioned(
                left: 12,
                bottom: 30,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.95),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    'آخر تحديث: ${formatParentTime(location?.updatedAt)}',
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(
                      color: AuthColors.secondary,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _BusMarker extends StatelessWidget {
  const _BusMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AuthColors.blue,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6)],
      ),
      child: const Icon(Icons.directions_bus, color: Colors.white, size: 24),
    );
  }
}

class _MapButton extends StatelessWidget {
  const _MapButton({required this.icon, required this.tooltip, this.onTap});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(10),
      elevation: 2,
      child: IconButton(
        onPressed: onTap,
        tooltip: tooltip,
        icon: Icon(icon, color: AuthColors.navy),
      ),
    );
  }
}

/// Bus information card (reused idea from Student Details).
class _BusInfoCard extends StatelessWidget {
  const _BusInfoCard({required this.child, required this.onCall});

  final ParentChild child;
  final ValueChanged<String> onCall;

  @override
  Widget build(BuildContext context) {
    final bus = child.bus;
    final trip = bus?.trip;
    final busNumber = (bus?.busNumber ?? '').trim();
    final driverName = (bus?.driverName ?? '').trim();
    final driverPhone = (bus?.driverPhone ?? '').trim();

    return DriverCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: DriverCardTitle(
                  busNumber.isEmpty ? 'الحافلة' : 'الحافلة ${ltr(busNumber)}',
                ),
              ),
              if (trip != null)
                TripBadge(style: tripStatusStyle(trip.status, trip.phase)),
            ],
          ),
          const SizedBox(height: 8),
          DriverInfoRow(
            icon: Icons.person_outline,
            label: 'السائق',
            value: driverName.isEmpty ? 'غير محدد' : driverName,
          ),
          DriverInfoRow(
            icon: Icons.route_outlined,
            label: 'الرحلة',
            value: trip == null
                ? 'لا توجد رحلة اليوم'
                : tripDirectionLabel(trip.direction),
          ),
          if ((bus?.route ?? '').trim().isNotEmpty)
            DriverInfoRow(
              icon: Icons.alt_route_outlined,
              label: 'المسار',
              value: bus!.route!.trim(),
            ),
          const DriverInfoRow(
            icon: Icons.timer_outlined,
            label: 'الوصول المتوقع',
            value: 'غير متاح حالياً',
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton.icon(
              onPressed: driverPhone.isEmpty ? null : () => onCall(driverPhone),
              icon: const Icon(Icons.call),
              label: const Text('اتصال بالسائق'),
              style: FilledButton.styleFrom(
                backgroundColor: AuthColors.green,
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

/// Trip progress from backend data only:
/// trip started → child boarded → bus on the way → arrived.
class _TripProgressCard extends StatelessWidget {
  const _TripProgressCard({required this.child});

  final ParentChild child;

  @override
  Widget build(BuildContext context) {
    final trip = child.bus?.trip;
    final toHome = trip?.direction == 'to_home';
    final status = trip?.status;
    final phase = trip?.phase;
    final finished = status == 'completed';

    final started = status == 'active' || finished;
    final boarded =
        child.boardedAt != null ||
        child.status == 'on_bus' ||
        child.status == 'off_bus' ||
        child.status == 'arrived';
    final onTheWay =
        finished ||
        phase == 'on_route' ||
        phase == 'delayed' ||
        phase == 'arrived';
    final arrived =
        finished ||
        phase == 'arrived' ||
        child.status == 'arrived' ||
        child.status == 'off_bus';

    final steps = [
      ('بدء الرحلة', started),
      ('صعود الطالب', boarded),
      (phase == 'delayed' ? 'الحافلة متأخرة' : 'الحافلة في الطريق', onTheWay),
      (toHome ? 'الوصول إلى المنزل' : 'الوصول إلى المدرسة', arrived),
    ];

    return DriverCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DriverCardTitle('تقدّم الرحلة'),
          const SizedBox(height: 10),
          if (child.absentToday)
            const DriverMessageView(
              icon: Icons.event_busy_outlined,
              color: TripColors.warning,
              message: 'الطالب مسجل غائباً عن النقل اليوم.',
            )
          else if (trip == null)
            const DriverMessageView(
              icon: Icons.event_available_outlined,
              message: 'لا توجد رحلة اليوم.',
            )
          else
            for (var i = 0; i < steps.length; i++)
              _ProgressStep(
                label: steps[i].$1,
                done: steps[i].$2,
                isLast: i == steps.length - 1,
                warning: steps[i].$1 == 'الحافلة متأخرة',
              ),
        ],
      ),
    );
  }
}

class _ProgressStep extends StatelessWidget {
  const _ProgressStep({
    required this.label,
    required this.done,
    required this.isLast,
    this.warning = false,
  });

  final String label;
  final bool done;
  final bool isLast;
  final bool warning;

  @override
  Widget build(BuildContext context) {
    final color = !done
        ? AuthColors.border
        : warning
        ? TripColors.warning
        : AuthColors.green;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Icon(
              done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: done ? color : AuthColors.secondary,
              size: 22,
            ),
            if (!isLast) Container(width: 2, height: 22, color: color),
          ],
        ),
        const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Text(
            label,
            style: TextStyle(
              color: done ? AuthColors.ink : AuthColors.secondary,
              fontSize: 15,
              fontWeight: done ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ],
    );
  }
}
