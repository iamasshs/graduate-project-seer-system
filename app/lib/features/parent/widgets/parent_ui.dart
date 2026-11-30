import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../services/parent_overview_service.dart';

/// Parent-specific building blocks. Generic cards, titles and states are
/// shared with the driver app (driver_ui.dart) so both apps look the same.

/// Time in Riyadh as "07:02 ص".
String formatParentTime(DateTime? time) {
  if (time == null) return '—';
  final riyadh = time.toUtc().add(const Duration(hours: 3));
  final hour24 = riyadh.hour;
  final hour12 = hour24 % 12 == 0 ? 12 : hour24 % 12;
  final minute = riyadh.minute.toString().padLeft(2, '0');
  final period = hour24 < 12 ? 'ص' : 'م';
  return '${ltr('${hour12.toString().padLeft(2, '0')}:$minute')} $period';
}

TripBadgeStyle _style(String label, Color fg, Color bg, IconData icon) {
  return TripBadgeStyle(
    label: label,
    foreground: fg,
    background: bg,
    icon: icon,
  );
}

/// The child's transport status for today, as the parent should read it.
/// Derived only from backend data (absence, ride state, trip state).
TripBadgeStyle childStatusStyle(ParentChild child) {
  final trip = child.bus?.trip;
  final toHome = trip?.direction == 'to_home';
  final f = child.isFemale;

  if (child.absentToday || child.status == 'absent') {
    return _style(
      f ? 'غائبة عن النقل' : 'غائب عن النقل',
      TripColors.warning,
      TripColors.warningBackground,
      Icons.event_busy_outlined,
    );
  }

  switch (child.status) {
    case 'on_bus':
      final moving =
          trip?.isActive == true &&
          (trip?.phase == 'on_route' || trip?.phase == 'delayed');
      return _style(
        moving
            ? (toHome ? 'في الطريق إلى المنزل' : 'في الطريق إلى المدرسة')
            : 'في الحافلة',
        AuthColors.blue,
        TripColors.blueBackground,
        Icons.directions_bus_outlined,
      );
    case 'arrived':
      return _style(
        f ? 'وصلت إلى المدرسة' : 'وصل إلى المدرسة',
        AuthColors.green,
        TripColors.greenBackground,
        Icons.school_outlined,
      );
    case 'off_bus':
      return _style(
        toHome
            ? (f ? 'وصلت إلى المنزل' : 'وصل إلى المنزل')
            : (f ? 'نزلت من الحافلة' : 'نزل من الحافلة'),
        AuthColors.green,
        TripColors.greenBackground,
        Icons.home_outlined,
      );
  }

  if (trip == null) {
    return _style(
      'لا توجد رحلة اليوم',
      AuthColors.secondary,
      AuthColors.page,
      Icons.event_available_outlined,
    );
  }
  if (trip.status == 'completed') {
    return _style(
      f ? 'لم تستخدم النقل اليوم' : 'لم يستخدم النقل اليوم',
      AuthColors.secondary,
      AuthColors.page,
      Icons.remove_circle_outline,
    );
  }
  return _style(
    'في انتظار الحافلة',
    AuthColors.secondary,
    AuthColors.page,
    Icons.schedule_outlined,
  );
}

/// Reusable student card (Home and My Children).
class ParentStudentCard extends StatelessWidget {
  const ParentStudentCard({super.key, required this.child, this.onTap});

  final ParentChild child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final busNumber = (child.bus?.busNumber ?? '').trim();
    final details = [
      (child.school ?? '').trim(),
      (child.grade ?? '').trim(),
    ].where((value) => value.isNotEmpty).join(' · ');

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AuthColors.border),
          ),
          child: Row(
            children: [
              const CircleAvatar(
                radius: 24,
                backgroundColor: TripColors.blueBackground,
                child: Icon(Icons.child_care, color: AuthColors.blue),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      child.displayName,
                      style: const TextStyle(
                        color: AuthColors.ink,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        style: const TextStyle(
                          color: AuthColors.secondary,
                          fontSize: 13,
                        ),
                      ),
                    const SizedBox(height: 4),
                    Text(
                      busNumber.isEmpty
                          ? 'لا توجد حافلة مسندة'
                          : 'الحافلة ${ltr(busNumber)}',
                      style: const TextStyle(
                        color: AuthColors.secondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TripBadge(style: childStatusStyle(child)),
                  ],
                ),
              ),
              if (onTap != null)
                const Icon(Icons.chevron_left, color: AuthColors.secondary),
            ],
          ),
        ),
      ),
    );
  }
}
