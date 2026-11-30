import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../parent_management/parent_info.dart';
import '../trip_management/trip_labels.dart';
import 'widgets/create_driver_dialog.dart';
import 'widgets/driver_details_dialog.dart';

/// Drivers management: summary, smart search and driver cards showing
/// contact details and the assigned bus. Tap a card for details/actions.
class AdminDriversScreen extends StatefulWidget {
  const AdminDriversScreen({super.key});

  @override
  State<AdminDriversScreen> createState() => _AdminDriversScreenState();
}

class _AdminDriversScreenState extends State<AdminDriversScreen> {
  final _searchController = TextEditingController();
  String _query = '';

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _driversStream =
      FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: 'driver')
          .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _busesStream =
      FirebaseFirestore.instance.collection('buses').snapshots();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openCreateDialog() async {
    final result = await showDialog<String>(
      context: context,
      builder: (_) => const CreateDriverDialog(),
    );
    if (!mounted || result == null) return;

    final message = result == 'created'
        ? 'تم إنشاء حساب السائق وإرسال رسالة تعيين كلمة المرور.'
        : 'تم إنشاء الحساب، لكن تعذر إرسال رسالة تعيين كلمة المرور.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message, textDirection: TextDirection.rtl)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: AuthColors.page,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _driversStream,
          builder: (context, driverSnapshot) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _busesStream,
              builder: (context, busSnapshot) {
                if (driverSnapshot.hasError || busSnapshot.hasError) {
                  return const Center(
                    child: Text(
                      'تعذر تحميل بيانات السائقين',
                      style: TextStyle(color: AuthColors.error),
                    ),
                  );
                }
                if (!driverSnapshot.hasData || !busSnapshot.hasData) {
                  return const Center(
                    child: CircularProgressIndicator(color: AuthColors.blue),
                  );
                }
                return _buildContent(
                  driverSnapshot.data!.docs,
                  busSnapshot.data!.docs,
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildContent(List<FirestoreDoc> drivers, List<FirestoreDoc> buses) {
    // driverId -> bus data (first bus found for that driver).
    final busByDriver = <String, Map<String, dynamic>>{};
    for (final bus in buses) {
      final driverId = textField(bus.data(), 'driverId');
      if (driverId.isNotEmpty) busByDriver.putIfAbsent(driverId, bus.data);
    }

    final assigned = drivers.where((d) => busByDriver.containsKey(d.id)).length;

    final query = _query.trim().toLowerCase();
    final filtered =
        drivers.where((driver) {
          if (query.isEmpty) return true;
          final data = driver.data();
          final bus = busByDriver[driver.id];
          final values = [
            textField(data, 'name'),
            textField(data, 'email'),
            textField(data, 'phone'),
            displayPhone(textField(data, 'phone')),
            if (bus != null) textField(bus, 'busNumber'),
          ];
          return values.any((value) => value.toLowerCase().contains(query));
        }).toList()..sort(
          (a, b) => textField(
            a.data(),
            'name',
          ).compareTo(textField(b.data(), 'name')),
        );

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'السائقون',
                style: TextStyle(
                  color: AuthColors.ink,
                  fontSize: 26,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            FilledButton.icon(
              onPressed: _openCreateDialog,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('إضافة سائق'),
              style: FilledButton.styleFrom(
                backgroundColor: AuthColors.blue,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'حسابات السائقين وبيانات التواصل والحافلات المسندة إليهم',
          style: TextStyle(color: AuthColors.secondary, fontSize: 14),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _summaryCard(
              icon: Icons.badge_outlined,
              label: 'إجمالي السائقين',
              value: drivers.length,
              color: AuthColors.blue,
            ),
            _summaryCard(
              icon: Icons.directions_bus_outlined,
              label: 'مسندون إلى حافلات',
              value: assigned,
              color: AuthColors.green,
            ),
            _summaryCard(
              icon: Icons.no_transfer_outlined,
              label: 'بلا حافلة',
              value: drivers.length - assigned,
              color: drivers.length - assigned > 0
                  ? TripColors.warning
                  : AuthColors.secondary,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _buildSearchField(),
        const SizedBox(height: 20),
        if (drivers.isEmpty)
          _emptyState('لا يوجد سائقون مسجلون حتى الآن.')
        else if (filtered.isEmpty)
          _emptyState('لا توجد نتائج مطابقة للبحث.')
        else
          for (final driver in filtered)
            _DriverCard(
              driver: driver,
              bus: busByDriver[driver.id],
              onTap: () => showDialog<void>(
                context: context,
                builder: (_) => DriverDetailsDialog(driverId: driver.id),
              ),
            ),
      ],
    );
  }

  Widget _summaryCard({
    required IconData icon,
    required String label,
    required int value,
    required Color color,
  }) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AuthColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchField() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: TextField(
        controller: _searchController,
        textDirection: TextDirection.rtl,
        style: const TextStyle(color: AuthColors.ink, fontSize: 16),
        cursorColor: AuthColors.blue,
        onChanged: (value) => setState(() => _query = value),
        decoration: const InputDecoration(
          hintText: 'ابحث بالاسم أو الجوال أو البريد أو رقم الحافلة...',
          hintStyle: TextStyle(color: AuthColors.secondary),
          prefixIcon: Icon(Icons.search, color: AuthColors.secondary),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }

  Widget _emptyState(String message) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: Text(
        message,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AuthColors.secondary),
      ),
    );
  }
}

class _DriverCard extends StatelessWidget {
  const _DriverCard({
    required this.driver,
    required this.bus,
    required this.onTap,
  });

  final FirestoreDoc driver;
  final Map<String, dynamic>? bus;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final data = driver.data();
    final name = textField(data, 'name');
    final email = textField(data, 'email');
    final phone = textField(data, 'phone');
    final assignedBus = bus;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AuthColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: TripColors.blueBackground,
                  child: Text(
                    nameInitials(name),
                    style: const TextStyle(
                      color: AuthColors.blue,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name.isEmpty ? 'بدون اسم' : name,
                        style: const TextStyle(
                          color: AuthColors.ink,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 18,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (phone.isEmpty)
                            const TripBadge(
                              style: TripBadgeStyle(
                                label: 'لا يوجد رقم جوال',
                                foreground: TripColors.warning,
                                background: TripColors.warningBackground,
                                icon: Icons.phone_disabled_outlined,
                              ),
                            )
                          else
                            _contact(
                              Icons.phone_outlined,
                              ltr(displayPhone(phone)),
                            ),
                          _contact(
                            Icons.email_outlined,
                            email.isEmpty ? 'لا يوجد بريد' : ltr(email),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (assignedBus == null)
                            const TripBadge(
                              style: TripBadgeStyle(
                                label: 'غير مسند لحافلة',
                                foreground: TripColors.warning,
                                background: TripColors.warningBackground,
                                icon: Icons.no_transfer_outlined,
                              ),
                            )
                          else
                            TripBadge(
                              style: TripBadgeStyle(
                                label:
                                    'الحافلة '
                                    '${ltr(textField(assignedBus, 'busNumber'))}',
                                foreground: AuthColors.green,
                                background: TripColors.greenBackground,
                                icon: Icons.directions_bus_outlined,
                              ),
                            ),
                          if (data['isDemo'] == true)
                            const TripBadge(
                              style: TripBadgeStyle(
                                label: 'حساب تجريبي',
                                foreground: AuthColors.blue,
                                background: TripColors.blueBackground,
                                icon: Icons.science_outlined,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left, color: AuthColors.secondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _contact(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AuthColors.secondary),
        const SizedBox(width: 6),
        Text(
          text,
          style: const TextStyle(color: AuthColors.secondary, fontSize: 14),
        ),
      ],
    );
  }
}
