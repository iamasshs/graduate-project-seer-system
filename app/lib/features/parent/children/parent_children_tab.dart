import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../driver/widgets/driver_ui.dart';
import '../services/parent_notifications_service.dart';
import '../services/parent_overview_service.dart';
import '../widgets/parent_ui.dart';
import 'parent_student_details_screen.dart';

/// My Children: all children linked to the account. Tapping a child opens
/// the Student Details screen.
class ParentChildrenTab extends StatelessWidget {
  const ParentChildrenTab({
    super.key,
    required this.controller,
    required this.feed,
  });

  final ParentOverviewController controller;
  final ParentNotificationsFeed feed;

  void _openDetails(BuildContext context, String studentId) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ParentStudentDetailsScreen(
          controller: controller,
          feed: feed,
          studentId: studentId,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ParentOverviewState>(
      valueListenable: controller.state,
      builder: (context, state, _) {
        final data = state.data;
        return RefreshIndicator(
          color: AuthColors.blue,
          onRefresh: controller.refresh,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              const DriverSectionTitle(
                title: 'أبنائي',
                subtitle: 'اضغط على الطالب لعرض التفاصيل',
              ),
              const SizedBox(height: 16),
              if (data == null && state.error != null)
                DriverErrorView(message: state.error!)
              else if (data == null)
                const DriverCard(
                  child: DriverLoadingView(message: 'جاري تحميل البيانات...'),
                )
              else if (data.children.isEmpty)
                const DriverCard(
                  child: DriverMessageView(
                    icon: Icons.family_restroom_outlined,
                    message: 'لا يوجد أبناء مرتبطون بهذا الحساب.',
                  ),
                )
              else
                for (final child in data.children) ...[
                  ParentStudentCard(
                    child: child,
                    onTap: () => _openDetails(context, child.studentId),
                  ),
                  const SizedBox(height: 10),
                ],
            ],
          ),
        );
      },
    );
  }
}
