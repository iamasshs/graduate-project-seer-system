import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../../driver/widgets/driver_ui.dart';
import '../notifications/parent_notifications_tab.dart';
import '../services/parent_absence_service.dart';
import '../services/parent_notifications_service.dart';
import '../services/parent_overview_service.dart';
import '../widgets/parent_ui.dart';
import 'parent_tracking_screen.dart';

/// Student details: information, today's status, quick actions (track bus,
/// mark absent today, notifications), today's summary and the driver's
/// phone with a call button. There is no parent-driver chat.
class ParentStudentDetailsScreen extends StatefulWidget {
  const ParentStudentDetailsScreen({
    super.key,
    required this.controller,
    required this.feed,
    required this.studentId,
  });

  final ParentOverviewController controller;
  final ParentNotificationsFeed feed;
  final String studentId;

  @override
  State<ParentStudentDetailsScreen> createState() =>
      _ParentStudentDetailsScreenState();
}

class _ParentStudentDetailsScreenState
    extends State<ParentStudentDetailsScreen> {
  bool _markingAbsent = false;

  void _snack(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, textDirection: TextDirection.rtl),
        backgroundColor: error ? AuthColors.error : AuthColors.green,
      ),
    );
  }

  Future<void> _markAbsent(ParentChild child) async {
    final confirmed = await showDriverConfirmDialog(
      context,
      title: 'تسجيل غياب',
      confirmLabel: 'تأكيد الغياب',
      confirmColor: TripColors.warning,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('الطالب:'),
          Text(
            child.displayName,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          const Text('هل تريد تسجيل غياب الطالب عن النقل اليوم؟'),
        ],
      ),
    );
    if (!confirmed || !mounted) return;

    setState(() => _markingAbsent = true);
    try {
      final already = await ParentAbsenceService.markAbsentToday(
        child.studentId,
      );
      _snack(
        already
            ? 'الغياب مسجل مسبقاً لهذا اليوم.'
            : 'تم تسجيل غياب الطالب بنجاح.',
      );
      await widget.controller.refresh(silent: true);
    } catch (error) {
      _snack(ParentAbsenceService.errorMessage(error), error: true);
    } finally {
      if (mounted) setState(() => _markingAbsent = false);
    }
  }

  Future<void> _callDriver(String phone) async {
    final uri = Uri(scheme: 'tel', path: phone);
    final opened = await launchUrl(uri);
    if (!opened) _snack('تعذر فتح تطبيق الاتصال.', error: true);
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
            'تفاصيل الطالب',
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
              final children = state.data?.children ?? const <ParentChild>[];
              ParentChild? child;
              for (final item in children) {
                if (item.studentId == widget.studentId) child = item;
              }

              if (child == null) {
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (state.loading)
                      const DriverCard(
                        child: DriverLoadingView(
                          message: 'جاري تحميل البيانات...',
                        ),
                      )
                    else
                      DriverErrorView(
                        message: state.error ?? 'لم يتم العثور على الطالب.',
                      ),
                  ],
                );
              }
              return _buildDetails(child);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDetails(ParentChild child) {
    final bus = child.bus;
    final trip = bus?.trip;
    final busNumber = (bus?.busNumber ?? '').trim();
    final driverName = (bus?.driverName ?? '').trim();
    final driverPhone = (bus?.driverPhone ?? '').trim();

    final rodeToday =
        child.status == 'on_bus' ||
        child.status == 'off_bus' ||
        child.status == 'arrived';
    final canMarkAbsent =
        !child.absentToday &&
        !rodeToday &&
        trip?.isActive != true &&
        bus != null;

    return RefreshIndicator(
      color: AuthColors.blue,
      onRefresh: widget.controller.refresh,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // ---- student information ----
          DriverCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const CircleAvatar(
                      radius: 28,
                      backgroundColor: TripColors.blueBackground,
                      child: Icon(
                        Icons.child_care,
                        color: AuthColors.blue,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            child.displayName,
                            style: const TextStyle(
                              color: AuthColors.navy,
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 6),
                          TripBadge(style: childStatusStyle(child)),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DriverInfoRow(
                  icon: Icons.school_outlined,
                  label: 'المدرسة',
                  value: (child.school ?? '').trim().isEmpty
                      ? 'غير محدد'
                      : child.school!.trim(),
                ),
                DriverInfoRow(
                  icon: Icons.class_outlined,
                  label: 'الصف',
                  value: (child.grade ?? '').trim().isEmpty
                      ? 'غير محدد'
                      : child.grade!.trim(),
                ),
                DriverInfoRow(
                  icon: Icons.directions_bus_outlined,
                  label: 'الحافلة',
                  value: busNumber.isEmpty ? 'غير مسندة' : ltr(busNumber),
                ),
                DriverInfoRow(
                  icon: Icons.update,
                  label: 'آخر تحديث',
                  value: formatParentTime(child.lastUpdateAt),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ---- quick actions ----
          Row(
            children: [
              _ActionButton(
                icon: Icons.map_outlined,
                label: 'تتبع الحافلة',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ParentTrackingScreen(
                      controller: widget.controller,
                      studentId: child.studentId,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _ActionButton(
                icon: Icons.event_busy_outlined,
                label: child.absentToday ? 'غائب اليوم' : 'تسجيل غياب',
                color: TripColors.warning,
                busy: _markingAbsent,
                onTap: canMarkAbsent ? () => _markAbsent(child) : null,
              ),
              const SizedBox(width: 8),
              _ActionButton(
                icon: Icons.notifications_none,
                label: 'سجل الإشعارات',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => ParentChildNotificationsScreen(
                      feed: widget.feed,
                      overview: widget.controller,
                      studentId: child.studentId,
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!canMarkAbsent && !child.absentToday) ...[
            const SizedBox(height: 8),
            const Text(
              'يمكن تسجيل الغياب قبل بدء الرحلة وقبل صعود الطالب فقط.',
              style: TextStyle(color: AuthColors.secondary, fontSize: 12),
            ),
          ],
          const SizedBox(height: 16),

          // ---- today's summary ----
          DriverCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const DriverCardTitle('ملخص النقل اليوم'),
                const SizedBox(height: 8),
                DriverInfoRow(
                  icon: Icons.login_rounded,
                  label: 'وقت الصعود',
                  value: formatParentTime(child.boardedAt),
                ),
                DriverInfoRow(
                  icon: Icons.logout_rounded,
                  label: 'وقت النزول',
                  value: formatParentTime(child.alightedAt),
                ),
                DriverInfoRow(
                  icon: Icons.route_outlined,
                  label: 'حالة الرحلة',
                  value: trip == null
                      ? 'لا توجد رحلة اليوم'
                      : '${tripStatusStyle(trip.status, trip.phase).label}'
                            ' · ${tripDirectionLabel(trip.direction)}',
                ),
                if ((trip?.scheduledTime ?? '').isNotEmpty)
                  DriverInfoRow(
                    icon: Icons.schedule_outlined,
                    label: 'الموعد',
                    value: ltr(trip!.scheduledTime!),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // ---- driver information ----
          DriverCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const DriverCardTitle('معلومات السائق'),
                const SizedBox(height: 8),
                DriverInfoRow(
                  icon: Icons.person_outline,
                  label: 'السائق',
                  value: driverName.isEmpty ? 'غير محدد' : driverName,
                ),
                DriverInfoRow(
                  icon: Icons.phone_outlined,
                  label: 'رقم الجوال',
                  value: driverPhone.isEmpty ? 'غير متوفر' : ltr(driverPhone),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: driverPhone.isEmpty
                        ? null
                        : () => _callDriver(driverPhone),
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
                const SizedBox(height: 6),
                const Text(
                  'الاتصال للحالات الضرورية فقط.',
                  style: TextStyle(color: AuthColors.secondary, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.color = AuthColors.blue,
    this.busy = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null && !busy;
    return Expanded(
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: enabled ? onTap : null,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AuthColors.border),
            ),
            child: Column(
              children: [
                busy
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: color,
                        ),
                      )
                    : Icon(icon, color: enabled ? color : AuthColors.secondary),
                const SizedBox(height: 6),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: enabled ? AuthColors.ink : AuthColors.secondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
