import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../../driver/widgets/driver_ui.dart';
import '../children/parent_tracking_screen.dart';
import '../services/parent_overview_service.dart';
import '../widgets/parent_ui.dart';

/// Parent home: greeting, today's transport summary, an important update,
/// quick actions and the children cards. Read-only.
class ParentHomeTab extends StatelessWidget {
  const ParentHomeTab({
    super.key,
    required this.controller,
    required this.onOpenTab,
  });

  final ParentOverviewController controller;

  /// Switches the bottom navigation (1 = أبنائي, 2 = الإشعارات).
  final ValueChanged<int> onOpenTab;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ParentOverviewState>(
      valueListenable: controller.state,
      builder: (context, state, _) {
        final data = state.data;

        if (data == null) {
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const DriverSectionTitle(title: 'مرحباً'),
              const SizedBox(height: 16),
              if (state.error != null) ...[
                DriverErrorView(message: state.error!),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: controller.refresh,
                  icon: const Icon(Icons.refresh),
                  label: const Text('إعادة المحاولة'),
                ),
              ] else
                const DriverCard(
                  child: DriverLoadingView(message: 'جاري تحميل البيانات...'),
                ),
            ],
          );
        }

        return RefreshIndicator(
          color: AuthColors.blue,
          onRefresh: controller.refresh,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              DriverSectionTitle(
                title: (data.parentName ?? '').trim().isEmpty
                    ? 'مرحباً 👋'
                    : 'مرحباً، ${data.parentName!.trim()} 👋',
                subtitle: 'نتمنى لك يوماً سعيداً',
              ),
              const SizedBox(height: 16),
              _SummaryCard(data: data),
              ..._importantUpdate(data),
              const SizedBox(height: 16),
              _QuickActions(
                onOpenTab: onOpenTab,
                onTrack: data.children.length == 1
                    ? () => Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => ParentTrackingScreen(
                            controller: controller,
                            studentId: data.children.first.studentId,
                          ),
                        ),
                      )
                    : () => onOpenTab(1),
              ),
              const SizedBox(height: 20),
              const Text(
                'أبنائي',
                style: TextStyle(
                  color: AuthColors.navy,
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              if (data.children.isEmpty)
                const DriverCard(
                  child: DriverMessageView(
                    icon: Icons.family_restroom_outlined,
                    message: 'لا يوجد أبناء مرتبطون بهذا الحساب.',
                  ),
                )
              else
                for (final child in data.children) ...[
                  ParentStudentCard(child: child, onTap: () => onOpenTab(1)),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        );
      },
    );
  }

  /// The most relevant transport update of today, if any.
  List<Widget> _importantUpdate(ParentOverview data) {
    String? message;
    for (final child in data.children) {
      final name = child.displayName;
      final trip = child.bus?.trip;
      if (child.status == 'on_bus') {
        message =
            'تم تسجيل صعود $name إلى الحافلة '
            '${formatParentTime(child.boardedAt)}.';
        break;
      }
      if (trip?.isActive == true && !child.absentToday) {
        message = trip?.phase == 'boarding'
            ? 'بدأت حافلة $name رحلتها.'
            : 'الحافلة في الطريق.';
      }
    }
    if (message == null) return const [];

    return [
      const SizedBox(height: 16),
      DriverCard(
        background: TripColors.blueBackground,
        borderColor: AuthColors.blue.withValues(alpha: 0.25),
        child: DriverMessageView(
          icon: Icons.notifications_active_outlined,
          color: AuthColors.blue,
          message: message,
        ),
      ),
    ];
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.data});

  final ParentOverview data;

  @override
  Widget build(BuildContext context) {
    final active = data.activeTrips;
    final String overall;
    if (data.children.isEmpty) {
      overall = '—';
    } else if (active > 0) {
      overall = 'الحافلة في رحلة الآن';
    } else if (data.children.every((c) => c.absentToday)) {
      overall = 'غياب عن النقل اليوم';
    } else {
      overall = 'لا توجد رحلة نشطة';
    }

    return DriverCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DriverCardTitle('ملخص النقل اليوم'),
          const SizedBox(height: 12),
          Row(
            children: [
              DriverCountTile(
                label: 'الأبناء',
                value: data.children.length,
                color: AuthColors.blue,
              ),
              const SizedBox(width: 8),
              DriverCountTile(
                label: 'الرحلات النشطة',
                value: active,
                color: active > 0 ? AuthColors.green : AuthColors.ink,
              ),
            ],
          ),
          const SizedBox(height: 12),
          DriverInfoRow(
            icon: Icons.info_outline,
            label: 'الحالة',
            value: overall,
          ),
        ],
      ),
    );
  }
}

class _QuickActions extends StatelessWidget {
  const _QuickActions({required this.onOpenTab, required this.onTrack});

  final ValueChanged<int> onOpenTab;

  /// Opens tracking directly for a single child, otherwise My Children.
  final VoidCallback onTrack;

  @override
  Widget build(BuildContext context) {
    Widget action(IconData icon, String label, VoidCallback onTap) {
      return Expanded(
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AuthColors.border),
              ),
              child: Column(
                children: [
                  Icon(icon, color: AuthColors.blue),
                  const SizedBox(height: 6),
                  Text(
                    label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AuthColors.ink,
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

    return Row(
      children: [
        action(Icons.map_outlined, 'تتبع الحافلة', onTrack),
        const SizedBox(width: 8),
        action(Icons.badge_outlined, 'تفاصيل الطالب', () => onOpenTab(1)),
        const SizedBox(width: 8),
        action(Icons.notifications_none, 'الإشعارات', () => onOpenTab(2)),
      ],
    );
  }
}
