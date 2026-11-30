import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../account/parent_account_tab.dart';
import '../children/parent_children_tab.dart';
import '../home/parent_home_tab.dart';
import '../notifications/parent_notifications_tab.dart';
import '../seer_ai/parent_seer_ai_tab.dart';
import '../services/parent_notifications_service.dart';
import '../services/parent_overview_service.dart';

/// Root of the parent app after a successful parent login.
///
/// Five permanent bottom-navigation sections:
/// الرئيسية · أبنائي · الإشعارات · SEER AI · حسابي
class ParentShellScreen extends StatefulWidget {
  const ParentShellScreen({super.key});

  @override
  State<ParentShellScreen> createState() => _ParentShellScreenState();
}

class _ParentShellScreenState extends State<ParentShellScreen> {
  final ParentOverviewController _overview = ParentOverviewController();
  late final ParentNotificationsFeed _feed = ParentNotificationsFeed(_overview);
  int _selectedIndex = 0;

  @override
  void dispose() {
    _feed.dispose();
    _overview.dispose();
    super.dispose();
  }

  void _selectTab(int index) => setState(() => _selectedIndex = index);

  List<Widget> _buildTabs() {
    return [
      ParentHomeTab(controller: _overview, onOpenTab: _selectTab),
      ParentChildrenTab(controller: _overview, feed: _feed),
      ParentNotificationsTab(feed: _feed, overview: _overview),
      ParentSeerAiTab(controller: _overview),
      ParentAccountTab(controller: _overview),
    ];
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
          elevation: 0,
          centerTitle: false,
          title: const Text(
            'سير — ولي الأمر',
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
        body: SafeArea(
          child: DefaultTextStyle.merge(
            style: const TextStyle(color: AuthColors.ink),
            child: IndexedStack(index: _selectedIndex, children: _buildTabs()),
          ),
        ),
        bottomNavigationBar: NavigationBarTheme(
          data: NavigationBarThemeData(
            backgroundColor: Colors.white,
            indicatorColor: TripColors.blueBackground,
            labelTextStyle: WidgetStateProperty.resolveWith((states) {
              final selected = states.contains(WidgetState.selected);
              return TextStyle(
                color: selected ? AuthColors.blue : AuthColors.secondary,
                fontSize: 12,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              );
            }),
            iconTheme: WidgetStateProperty.resolveWith((states) {
              final selected = states.contains(WidgetState.selected);
              return IconThemeData(
                color: selected ? AuthColors.blue : AuthColors.secondary,
              );
            }),
          ),
          child: NavigationBar(
            selectedIndex: _selectedIndex,
            onDestinationSelected: _selectTab,
            destinations: [
              const NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'الرئيسية',
              ),
              const NavigationDestination(
                icon: Icon(Icons.family_restroom_outlined),
                selectedIcon: Icon(Icons.family_restroom),
                label: 'أبنائي',
              ),
              NavigationDestination(
                icon: _NotificationsIcon(
                  feed: _feed,
                  icon: Icons.notifications_none,
                ),
                selectedIcon: _NotificationsIcon(
                  feed: _feed,
                  icon: Icons.notifications,
                ),
                label: 'الإشعارات',
              ),
              const NavigationDestination(
                icon: Icon(Icons.auto_awesome_outlined),
                selectedIcon: Icon(Icons.auto_awesome),
                label: 'SEER AI',
              ),
              const NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'حسابي',
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Notifications icon with the unread count badge.
class _NotificationsIcon extends StatelessWidget {
  const _NotificationsIcon({required this.feed, required this.icon});

  final ParentNotificationsFeed feed;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<ParentNotification>>(
      valueListenable: feed.items,
      builder: (context, items, _) {
        final unread = items.where((item) => !item.read).length;
        return Badge(
          isLabelVisible: unread > 0,
          backgroundColor: AuthColors.error,
          label: Text(unread > 99 ? '99+' : '$unread'),
          child: Icon(icon),
        );
      },
    );
  }
}
