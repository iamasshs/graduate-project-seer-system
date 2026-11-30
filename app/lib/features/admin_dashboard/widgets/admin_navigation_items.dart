import 'package:flutter/material.dart';

class AdminNavigationItem {
  const AdminNavigationItem({required this.title, required this.icon});

  final String title;
  final IconData icon;
}

const adminNavigationItems = <AdminNavigationItem>[
  AdminNavigationItem(title: 'لوحة المعلومات', icon: Icons.dashboard_outlined),
  AdminNavigationItem(title: 'المدارس', icon: Icons.school_outlined),
  AdminNavigationItem(
    title: 'أولياء الأمور',
    icon: Icons.family_restroom_outlined,
  ),
  AdminNavigationItem(title: 'السائقون', icon: Icons.badge_outlined),
  AdminNavigationItem(title: 'الحافلات', icon: Icons.directions_bus_outlined),
  AdminNavigationItem(title: 'الرحلات', icon: Icons.route_outlined),
  AdminNavigationItem(
    title: 'التتبع المباشر',
    icon: Icons.location_on_outlined,
  ),
  AdminNavigationItem(title: 'محاكي الجهاز', icon: Icons.memory_outlined),
  AdminNavigationItem(
    title: 'السلامة والتنبيهات',
    icon: Icons.health_and_safety_outlined,
  ),
  AdminNavigationItem(title: 'التقارير', icon: Icons.bar_chart_outlined),
  AdminNavigationItem(title: 'SEER AI', icon: Icons.auto_awesome_outlined),
  AdminNavigationItem(title: 'الإعدادات', icon: Icons.settings_outlined),
];
