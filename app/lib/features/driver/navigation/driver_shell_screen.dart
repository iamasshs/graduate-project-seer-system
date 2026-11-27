import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../account/driver_account_tab.dart';
import '../home/driver_home_tab.dart';
import '../seer_ai/driver_seer_ai_tab.dart';
import '../students/driver_students_tab.dart';
import '../trip/driver_trip_tab.dart';

/// Root of the driver app after a successful driver login.
///
/// Five permanent bottom-navigation sections:
/// الرئيسية · الطلاب · الرحلة · SEER AI · حسابي
class DriverShellScreen extends StatefulWidget {
  const DriverShellScreen({super.key});

  @override
  State<DriverShellScreen> createState() => _DriverShellScreenState();
}

class _DriverShellScreenState extends State<DriverShellScreen> {
  int _selectedIndex = 0;

  void _selectTab(int index) {
    setState(() => _selectedIndex = index);
  }

  List<Widget> _buildTabs() {
    return [
      DriverHomeTab(onOpenTrip: () => _selectTab(2)),
      const DriverStudentsTab(),
      const DriverTripTab(),
      const DriverSeerAiTab(),
      const DriverAccountTab(),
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
            'سير — السائق',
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
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.home_outlined),
                selectedIcon: Icon(Icons.home),
                label: 'الرئيسية',
              ),
              NavigationDestination(
                icon: Icon(Icons.groups_outlined),
                selectedIcon: Icon(Icons.groups),
                label: 'الطلاب',
              ),
              NavigationDestination(
                icon: Icon(Icons.directions_bus_outlined),
                selectedIcon: Icon(Icons.directions_bus),
                label: 'الرحلة',
              ),
              NavigationDestination(
                icon: Icon(Icons.auto_awesome_outlined),
                selectedIcon: Icon(Icons.auto_awesome),
                label: 'SEER AI',
              ),
              NavigationDestination(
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
