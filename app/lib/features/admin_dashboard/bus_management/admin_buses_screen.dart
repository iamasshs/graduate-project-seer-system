import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../parent_management/parent_info.dart';
import '../trip_management/trip_labels.dart';
import 'widgets/add_bus_dialog.dart';
import 'widgets/assign_students_dialog.dart';
import 'widgets/bus_details_dialog.dart';

class AdminBusesScreen extends StatefulWidget {
  const AdminBusesScreen({super.key});

  @override
  State<AdminBusesScreen> createState() => _AdminBusesScreenState();
}

class _AdminBusesScreenState extends State<AdminBusesScreen> {
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  // Supporting data for the bus cards: driver names/phones, how many students
  // each bus carries, and the device installed on it.
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _driversStream =
      FirebaseFirestore.instance
          .collection('users')
          .where('role', isEqualTo: 'driver')
          .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _studentsStream =
      FirebaseFirestore.instance.collection('students').snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _busesStream =
      FirebaseFirestore.instance.collection('buses').snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _devicesStream =
      FirebaseFirestore.instance.collection('devices').snapshots();

  Map<String, Map<String, dynamic>> _drivers = const {};
  Map<String, int> _studentCounts = const {};
  Map<String, String> _devices = const {};

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: AuthColors.page,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _driversStream,
          builder: (context, driverSnapshot) =>
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: _studentsStream,
                builder: (context, studentSnapshot) =>
                    StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: _devicesStream,
                      builder: (context, deviceSnapshot) {
                        // Missing supporting data never blocks the page; cards just
                        // show less detail.
                        _drivers = {
                          for (final doc
                              in driverSnapshot.data?.docs ?? const [])
                            doc.id: doc.data(),
                        };
                        final counts = <String, int>{};
                        for (final doc
                            in studentSnapshot.data?.docs ?? const []) {
                          final busId = textField(doc.data(), 'busId');
                          if (busId.isNotEmpty) {
                            counts[busId] = (counts[busId] ?? 0) + 1;
                          }
                        }
                        _studentCounts = counts;
                        _devices = {
                          for (final doc
                              in deviceSnapshot.data?.docs ?? const [])
                            if (textField(doc.data(), 'status') == 'active' &&
                                textField(doc.data(), 'busId').isNotEmpty)
                              textField(doc.data(), 'busId'): doc.id,
                        };
                        return _buildBuses(context);
                      },
                    ),
              ),
        ),
      ),
    );
  }

  Widget _buildBuses(BuildContext context) {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _busesStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
            child: Text(
              'تعذر تحميل بيانات الحافلات',
              style: TextStyle(color: AuthColors.error),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(
            child: CircularProgressIndicator(color: AuthColors.blue),
          );
        }

        final buses = snapshot.data?.docs ?? [];
        final query = _searchQuery.trim().toLowerCase();
        final filteredBuses = buses.where((bus) {
          final data = bus.data();
          final searchableValues = [
            data['busNumber'],
            data['school'],
            data['route'],
            _drivers[textField(data, 'driverId')]?['name'],
          ];
          return searchableValues.any(
            (value) =>
                value != null && value.toString().toLowerCase().contains(query),
          );
        }).toList();

        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'إدارة الحافلات',
                    style: TextStyle(
                      color: AuthColors.ink,
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                FilledButton.icon(
                  onPressed: () async {
                    await showDialog<bool>(
                      context: context,
                      builder: (_) => const AddBusDialog(),
                    );
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('إضافة حافلة'),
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
              'عرض الحافلات المسجلة في نظام سير',
              style: TextStyle(color: AuthColors.secondary, fontSize: 14),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AuthColors.border),
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                keyboardType: TextInputType.text,
                textDirection: TextDirection.rtl,
                style: const TextStyle(color: AuthColors.ink, fontSize: 16),
                cursorColor: AuthColors.blue,
                onChanged: (value) {
                  setState(() => _searchQuery = value);
                },
                decoration: const InputDecoration(
                  hintText:
                      'ابحث برقم الحافلة أو المدرسة أو المسار أو السائق...',
                  hintStyle: TextStyle(color: AuthColors.secondary),
                  prefixIcon: Icon(Icons.search, color: AuthColors.secondary),
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AuthColors.border),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.directions_bus_outlined,
                    color: AuthColors.blue,
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Text(
                      'إجمالي الحافلات المسجلة',
                      style: TextStyle(
                        color: AuthColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${buses.length}',
                    style: const TextStyle(
                      color: AuthColors.blue,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            if (buses.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'لا توجد حافلات مسجلة حتى الآن.',
                    style: TextStyle(color: AuthColors.secondary),
                  ),
                ),
              )
            else if (filteredBuses.isEmpty)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'لا توجد حافلات تطابق البحث.',
                    style: TextStyle(color: AuthColors.secondary),
                  ),
                ),
              )
            else
              for (final bus in filteredBuses) _buildBusCard(context, bus),
          ],
        );
      },
    );
  }

  Widget _buildBusCard(
    BuildContext context,
    QueryDocumentSnapshot<Map<String, dynamic>> bus,
  ) {
    final data = bus.data();

    String displayValue(String field) {
      final value = data[field]?.toString().trim();
      return value == null || value.isEmpty ? 'غير متوفر' : value;
    }

    final school = data['school']?.toString().trim() ?? '';
    final gender = data['gender']?.toString().trim() ?? '';
    final canAssignStudents =
        school.isNotEmpty && (gender == 'male' || gender == 'female');
    final driver = _drivers[textField(data, 'driverId')];
    final driverName = driver == null || textField(driver, 'name').isEmpty
        ? 'بدون اسم'
        : textField(driver, 'name');
    final driverPhone = driver == null
        ? ''
        : displayPhone(textField(driver, 'phone'));
    final studentCount = _studentCounts[bus.id] ?? 0;
    final deviceId = _devices[bus.id];

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AuthColors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.directions_bus_outlined,
                  size: 32,
                  color: AuthColors.blue,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'الحافلة ${displayValue('busNumber')}',
                    style: const TextStyle(
                      color: AuthColors.ink,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'عرض التفاصيل',
                  onPressed: () {
                    showBusDetailsDialog(
                      context: context,
                      bus: bus,
                      driverName: driver == null ? null : driverName,
                      driverPhone: driverPhone,
                      studentCount: studentCount,
                      deviceId: deviceId,
                    );
                  },
                  icon: const Icon(
                    Icons.chevron_left,
                    color: AuthColors.secondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _detailRow('المدرسة', displayValue('school')),
            _detailRow('المسار', displayValue('route')),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (driver == null)
                  const TripBadge(
                    style: TripBadgeStyle(
                      label: 'بدون سائق',
                      foreground: TripColors.warning,
                      background: TripColors.warningBackground,
                      icon: Icons.person_off_outlined,
                    ),
                  )
                else
                  TripBadge(
                    style: TripBadgeStyle(
                      label: driverPhone.isEmpty
                          ? 'السائق: $driverName'
                          : 'السائق: $driverName · ${ltr(driverPhone)}',
                      foreground: AuthColors.blue,
                      background: TripColors.blueBackground,
                      icon: Icons.badge_outlined,
                    ),
                  ),
                TripBadge(
                  style: TripBadgeStyle(
                    label: '$studentCount طالب',
                    foreground: AuthColors.green,
                    background: TripColors.greenBackground,
                    icon: Icons.groups_outlined,
                  ),
                ),
                if (gender == 'male' || gender == 'female')
                  TripBadge(
                    style: TripBadgeStyle(
                      label: gender == 'male' ? 'بنين' : 'بنات',
                      foreground: AuthColors.secondary,
                      background: AuthColors.page,
                      icon: Icons.wc_outlined,
                    ),
                  ),
                TripBadge(
                  style: deviceId == null
                      ? const TripBadgeStyle(
                          label: 'لا يوجد جهاز',
                          foreground: AuthColors.secondary,
                          background: AuthColors.page,
                          icon: Icons.memory_outlined,
                        )
                      : TripBadgeStyle(
                          label: ltr(deviceId),
                          foreground: AuthColors.blue,
                          background: TripColors.blueBackground,
                          icon: Icons.memory_outlined,
                        ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                OutlinedButton.icon(
                  onPressed: canAssignStudents
                      ? () {
                          showDialog<void>(
                            context: context,
                            builder: (_) => AssignStudentsDialog(
                              busId: bus.id,
                              busNumber: displayValue('busNumber'),
                              school: school,
                              gender: gender,
                            ),
                          );
                        }
                      : null,
                  icon: const Icon(Icons.people_alt_outlined),
                  label: const Text('إسناد الطلاب'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AuthColors.blue,
                    side: const BorderSide(color: AuthColors.border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
              ],
            ),
            if (!canAssignStudents) ...[
              const SizedBox(height: 8),
              const Text(
                'لا يمكن إسناد الطلاب قبل اكتمال بيانات المدرسة والجنس للحافلة.',
                style: TextStyle(color: AuthColors.secondary, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          color: AuthColors.secondary,
          fontSize: 14,
          height: 1.5,
        ),
      ),
    );
  }
}
