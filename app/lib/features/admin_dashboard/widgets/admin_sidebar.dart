import 'package:flutter/material.dart';

import 'admin_navigation_items.dart';

class AdminSidebar extends StatelessWidget {
  const AdminSidebar({
    super.key,
    required this.selectedIndex,
    required this.onItemSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onItemSelected;

  static const Color navy = Color(0xFF122033);
  static const Color muted = Color(0xFFB7C5D5);
  static const Color selected = Color(0xFF294966);

  @override
  Widget build(BuildContext context) {
    // Material (not a coloured Container) so the ListTiles can paint their
    // selected colour and ink splashes on it.
    return Material(
      color: navy,
      child: SizedBox(
        width: 260,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(24),
              child: Image.asset(
                'assets/branding/seer_logo_inverse.png',
                height: 42,
                fit: BoxFit.contain,
              ),
            ),
            const Divider(color: Color(0xFF344456)),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                itemCount: adminNavigationItems.length,
                itemBuilder: (context, index) {
                  final item = adminNavigationItems[index];
                  final active = selectedIndex == index;

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: ListTile(
                      selected: active,
                      selectedTileColor: selected,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      leading: Icon(
                        item.icon,
                        color: active ? Colors.white : muted,
                      ),
                      title: Text(
                        item.title,
                        style: TextStyle(
                          color: active ? Colors.white : muted,
                          fontSize: 13,
                          fontWeight: active
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                      onTap: () => onItemSelected(index),
                    ),
                  );
                },
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'SEER Smart School Bus System',
                textAlign: TextAlign.center,
                style: TextStyle(color: muted, fontSize: 11),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
