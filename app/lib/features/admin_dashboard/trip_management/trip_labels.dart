import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';

/// Arabic display labels and colors for trip data stored in Firestore.
///
/// Stored values (English codes) are never changed here; this file only
/// translates them for display.
///   status: not_started | active | completed | cancelled
///   phase (only when active): boarding | on_route | delayed | arrived
///   direction: to_school | to_home
///   safetyStatus: counts_match | discrepancy
abstract final class TripColors {
  static const blueBackground = Color(0xFFEAF1F7);
  static const greenBackground = Color(0xFFE8F4EE);
  static const warning = Color(0xFFB7791F);
  static const warningBackground = Color(0xFFFFF6E5);
  static const neutral = Color(0xFF64768A);
  static const neutralBackground = Color(0xFFF0F3F6);
}

class TripBadgeStyle {
  const TripBadgeStyle({
    required this.label,
    required this.foreground,
    required this.background,
    required this.icon,
  });

  final String label;
  final Color foreground;
  final Color background;
  final IconData icon;
}

/// Combined status + phase label, e.g. "في الطريق".
TripBadgeStyle tripStatusStyle(String? status, String? phase) {
  switch (status) {
    case 'not_started':
      return const TripBadgeStyle(
        label: 'لم تبدأ',
        foreground: TripColors.neutral,
        background: TripColors.neutralBackground,
        icon: Icons.schedule_outlined,
      );
    case 'active':
      switch (phase) {
        case 'boarding':
          return const TripBadgeStyle(
            label: 'صعود الطلاب',
            foreground: AuthColors.blue,
            background: TripColors.blueBackground,
            icon: Icons.login_outlined,
          );
        case 'on_route':
          return const TripBadgeStyle(
            label: 'في الطريق',
            foreground: AuthColors.blue,
            background: TripColors.blueBackground,
            icon: Icons.directions_bus_outlined,
          );
        case 'delayed':
          return const TripBadgeStyle(
            label: 'متأخرة',
            foreground: TripColors.warning,
            background: TripColors.warningBackground,
            icon: Icons.warning_amber_outlined,
          );
        case 'arrived':
          return const TripBadgeStyle(
            label: 'وصلت',
            foreground: AuthColors.green,
            background: TripColors.greenBackground,
            icon: Icons.flag_outlined,
          );
        default:
          return const TripBadgeStyle(
            label: 'نشطة',
            foreground: AuthColors.blue,
            background: TripColors.blueBackground,
            icon: Icons.play_circle_outline,
          );
      }
    case 'completed':
      return const TripBadgeStyle(
        label: 'مكتملة',
        foreground: AuthColors.green,
        background: TripColors.greenBackground,
        icon: Icons.check_circle_outline,
      );
    case 'cancelled':
      return const TripBadgeStyle(
        label: 'ملغاة',
        foreground: TripColors.neutral,
        background: TripColors.neutralBackground,
        icon: Icons.cancel_outlined,
      );
    default:
      return const TripBadgeStyle(
        label: 'غير معروفة',
        foreground: TripColors.neutral,
        background: TripColors.neutralBackground,
        icon: Icons.help_outline,
      );
  }
}

TripBadgeStyle tripSafetyStyle(String? safetyStatus) {
  if (safetyStatus == 'discrepancy') {
    return const TripBadgeStyle(
      label: 'يوجد اختلاف في عدد الطلاب',
      foreground: AuthColors.error,
      background: AuthColors.errorBackground,
      icon: Icons.report_outlined,
    );
  }
  return const TripBadgeStyle(
    label: 'الأعداد متطابقة',
    foreground: AuthColors.green,
    background: TripColors.greenBackground,
    icon: Icons.verified_outlined,
  );
}

/// Live safety badge computed from the trip counts (display only; the real
/// check is always done by the completeTrip Cloud Function).
///   - balanced (boarded == alighted, nobody on board) -> green
///   - completion was refused and counts still differ    -> red
///   - students on board during an active trip (normal)  -> blue
TripBadgeStyle tripLiveSafetyStyle({
  required String? status,
  required String? safetyStatus,
  required int boarded,
  required int alighted,
  required int onboard,
}) {
  final balanced = boarded == alighted && onboard == 0;

  if (status == 'completed' || balanced) {
    return tripSafetyStyle('counts_match');
  }

  if (safetyStatus == 'discrepancy') {
    return tripSafetyStyle('discrepancy');
  }

  return TripBadgeStyle(
    label: 'داخل الحافلة: $onboard طالب',
    foreground: AuthColors.blue,
    background: TripColors.blueBackground,
    icon: Icons.directions_bus_outlined,
  );
}

/// Arabic label for an alert type created by the backend.
String alertTypeLabel(String? type) {
  switch (type) {
    case 'tally_mismatch':
      return 'اختلاف في عدد الطلاب';
    case 'unknown_card':
      return 'سوار غير مسجّل';
    case 'scan_without_active_trip':
      return 'مسح سوار دون رحلة نشطة';
    case 'student_not_assigned_to_bus':
      return 'طالب غير مسند لهذه الحافلة';
    case 'absent_student_boarded':
      return 'صعود طالب مسجّل غائب';
    case 'rfid_reader_disconnected':
      return 'قارئ RFID لا يستجيب';
    case 'gps_signal_lost':
      return 'فُقدت إشارة GPS';
    case 'device_offline':
      return 'انقطع اتصال جهاز الحافلة';
    default:
      return 'تنبيه غير معروف';
  }
}

/// Badge for alert severity: critical / high / medium.
TripBadgeStyle alertSeverityStyle(String? severity) {
  switch (severity) {
    case 'critical':
      return const TripBadgeStyle(
        label: 'حرج',
        foreground: AuthColors.error,
        background: AuthColors.errorBackground,
        icon: Icons.report_rounded,
      );
    case 'high':
      return const TripBadgeStyle(
        label: 'مرتفع',
        foreground: AuthColors.error,
        background: AuthColors.errorBackground,
        icon: Icons.warning_amber_rounded,
      );
    default:
      return const TripBadgeStyle(
        label: 'متوسط',
        foreground: TripColors.warning,
        background: TripColors.warningBackground,
        icon: Icons.info_outline,
      );
  }
}

/// Badge for alert handling status: open / acknowledged / resolved.
TripBadgeStyle alertStatusStyle(String? status) {
  switch (status) {
    case 'resolved':
      return const TripBadgeStyle(
        label: 'تمت المعالجة',
        foreground: AuthColors.green,
        background: TripColors.greenBackground,
        icon: Icons.check_circle_outline,
      );
    case 'acknowledged':
      return const TripBadgeStyle(
        label: 'قيد المتابعة',
        foreground: AuthColors.blue,
        background: TripColors.blueBackground,
        icon: Icons.visibility_outlined,
      );
    default:
      return const TripBadgeStyle(
        label: 'مفتوح',
        foreground: AuthColors.error,
        background: AuthColors.errorBackground,
        icon: Icons.notifications_active_outlined,
      );
  }
}

/// Keeps left-to-right values (dates, times, IDs) in their natural order
/// inside Arabic right-to-left text, e.g. "2026-11-09" not "09-11-2026".
String ltr(String value) => '\u2066$value\u2069';

/// Formats a Firestore Timestamp in Riyadh time (UTC+3) as
/// "YYYY-MM-DD HH:mm". Returns null when the value is not a Timestamp.
String? formatRiyadhTimestamp(Object? value, {bool timeOnly = false}) {
  if (value is! Timestamp) return null;
  final riyadh = value.toDate().toUtc().add(const Duration(hours: 3));
  String two(int number) => number.toString().padLeft(2, '0');
  final time = '${two(riyadh.hour)}:${two(riyadh.minute)}';
  if (timeOnly) return time;
  return '${riyadh.year}-${two(riyadh.month)}-${two(riyadh.day)} $time';
}

String transportEventLabel(String? type) {
  switch (type) {
    case 'boarding':
      return 'صعود';
    case 'alighting':
      return 'نزول';
    case 'arrival':
      return 'وصول ونزول';
    case 'trip_started':
      return 'بدء الرحلة';
    case 'trip_completed':
      return 'اكتمال الرحلة';
    case 'absence':
      return 'تسجيل غياب';
    default:
      return 'حدث غير معروف';
  }
}

String transportSourceLabel(String? source) {
  switch (source) {
    case 'rfid':
      return 'جهاز RFID';
    case 'driver_app':
      return 'تطبيق السائق';
    case 'parent_app':
      return 'تطبيق ولي الأمر';
    case 'admin':
      return 'الإدارة';
    case 'device':
      return 'جهاز الحافلة';
    case 'simulator':
      return 'محاكي الجهاز';
    default:
      return 'مصدر غير محدد';
  }
}

String tripDirectionLabel(String? direction) {
  switch (direction) {
    case 'to_school':
      return 'ذهاب إلى المدرسة';
    case 'to_home':
      return 'عودة إلى المنازل';
    default:
      return 'اتجاه غير محدد';
  }
}

class TripBadge extends StatelessWidget {
  const TripBadge({super.key, required this.style});

  final TripBadgeStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(style.icon, size: 16, color: style.foreground),
          const SizedBox(width: 6),
          Text(
            style.label,
            style: TextStyle(
              color: style.foreground,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
