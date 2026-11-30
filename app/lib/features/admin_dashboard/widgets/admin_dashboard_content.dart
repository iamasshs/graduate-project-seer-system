import 'package:flutter/material.dart';

import 'admin_navigation_items.dart';
import 'admin_schools_screen.dart';
import '../parent_management/admin_parents_screen.dart';
import '../driver_management/admin_drivers_screen.dart';
import '../bus_management/admin_buses_screen.dart';
import '../device_simulator/admin_device_simulator_screen.dart';
import '../home/admin_home_screen.dart';
import '../live_tracking/admin_live_tracking_screen.dart';
import '../reports/admin_reports_screen.dart';
import '../safety_alerts/admin_alerts_screen.dart';
import '../seer_ai/admin_seer_ai_screen.dart';
import '../settings/admin_settings_screen.dart';
import '../trip_management/admin_trips_screen.dart';

class AdminDashboardContent extends StatelessWidget {
  const AdminDashboardContent({super.key, required this.selectedIndex});

  final int selectedIndex;

  static const Color ink = Color(0xFF17283B);
  static const Color secondary = Color(0xFF64768A);
  static const Color border = Color(0xFFE1E8EF);

  @override
  Widget build(BuildContext context) {
    if (selectedIndex == 0) {
      return const AdminHomeScreen();
    }
    if (selectedIndex == 1) {
      return const AdminSchoolsScreen();
    }
    if (selectedIndex == 2) {
      return const AdminParentsScreen();
    }
    if (selectedIndex == 3) {
      return const AdminDriversScreen();
    }
    if (selectedIndex == 4) {
      return const AdminBusesScreen();
    }
    if (selectedIndex == 5) {
      return const AdminTripsScreen();
    }
    if (selectedIndex == 6) {
      return const AdminLiveTrackingScreen();
    }
    if (selectedIndex == 7) {
      return const AdminDeviceSimulatorScreen();
    }
    if (selectedIndex == 8) {
      return const AdminAlertsScreen();
    }
    if (selectedIndex == 9) {
      return const AdminReportsScreen();
    }
    if (selectedIndex == 10) {
      return const AdminSeerAiScreen();
    }
    if (selectedIndex == 11) {
      return const AdminSettingsScreen();
    }
    final item = adminNavigationItems[selectedIndex];

    return Container(
      color: const Color(0xFFF5F8FC),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              item.title,
              style: const TextStyle(
                color: ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'مرحبًا بك في إدارة نظام النقل المدرسي',
              style: TextStyle(color: secondary, fontSize: 14),
            ),
            const SizedBox(height: 28),
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(item.icon, color: const Color(0xFF376F9D), size: 32),
                  const SizedBox(height: 16),
                  Text(
                    item.title,
                    style: const TextStyle(
                      color: ink,
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'تم تجهيز القسم. سنضيف وظائفه وبياناته تدريجيًا.',
                    style: TextStyle(
                      color: secondary,
                      fontSize: 14,
                      height: 1.7,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
