import 'package:flutter/material.dart';

import 'widgets/admin_sidebar.dart';
import 'widgets/admin_dashboard_content.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  int selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;

              return Row(
                children: [
                  if (wide)
                    AdminSidebar(
                      selectedIndex: selectedIndex,
                      onItemSelected: selectSection,
                    ),
                  Expanded(
                    child: Column(
                      children: [
                        _buildTopBar(wide),
                        Expanded(
                          child: AdminDashboardContent(
                            selectedIndex: selectedIndex,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        drawer: null,
      ),
    );
  }

  void selectSection(int index) {
    setState(() => selectedIndex = index);
  }

  Widget _buildTopBar(bool wide) {
    return Container(
      height: 76,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Color(0xFFE1E8EF))),
      ),
      child: Row(
        children: [
          if (!wide)
            const Icon(
              Icons.admin_panel_settings_outlined,
              color: Color(0xFF376F9D),
            ),
          const Spacer(),
          const Text(
            'لوحة تحكم سير',
            style: TextStyle(
              color: Color(0xFF17283B),
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: 16),
          const CircleAvatar(
            backgroundColor: Color(0xFFEAF1F7),
            child: Icon(Icons.person_outline, color: Color(0xFF376F9D)),
          ),
        ],
      ),
    );
  }
}
