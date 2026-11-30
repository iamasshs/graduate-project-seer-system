import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import 'trip_labels.dart';
import 'widgets/create_trip_dialog.dart';
import 'widgets/trip_details_dialog.dart';

/// Admin trips list.
///
/// Reads `trips` directly from Firestore. Existing security rules already
/// allow ADMIN to read all trips. All writes (including creating a trip)
/// go through Cloud Functions.
class AdminTripsScreen extends StatefulWidget {
  const AdminTripsScreen({super.key});

  @override
  State<AdminTripsScreen> createState() => _AdminTripsScreenState();
}

class _AdminTripsScreenState extends State<AdminTripsScreen> {
  static const int _maxTrips = 200;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  String _searchQuery = '';
  String _statusFilter = 'all';

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _tripsStream =
      FirebaseFirestore.instance
          .collection('trips')
          .orderBy('day', descending: true)
          .limit(_maxTrips)
          .snapshots();

  static const _statusFilters = <String, String>{
    'all': 'الكل',
    'not_started': 'لم تبدأ',
    'active': 'نشطة',
    'completed': 'مكتملة',
    'cancelled': 'ملغاة',
  };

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
          stream: _tripsStream,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                child: Text(
                  'تعذر تحميل بيانات الرحلات',
                  style: TextStyle(color: AuthColors.error),
                ),
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(
                child: CircularProgressIndicator(color: AuthColors.blue),
              );
            }

            final trips = [...?snapshot.data?.docs];
            trips.sort(_compareTrips);

            final activeCount = trips
                .where((trip) => trip.data()['status'] == 'active')
                .length;
            final discrepancyCount = trips
                .where((trip) => trip.data()['safetyStatus'] == 'discrepancy')
                .length;

            final filteredTrips = trips.where(_matchesFilters).toList();

            return ListView(
              padding: const EdgeInsets.all(24),
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'إدارة الرحلات',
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
                          builder: (_) => const CreateTripDialog(),
                        );
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('إنشاء رحلة'),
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
                  'متابعة رحلات الحافلات وحالتها وأعداد الطلاب',
                  style: TextStyle(color: AuthColors.secondary, fontSize: 14),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _summaryCard(
                      icon: Icons.route_outlined,
                      label: 'إجمالي الرحلات',
                      value: trips.length,
                      color: AuthColors.blue,
                    ),
                    _summaryCard(
                      icon: Icons.play_circle_outline,
                      label: 'الرحلات النشطة',
                      value: activeCount,
                      color: AuthColors.green,
                    ),
                    _summaryCard(
                      icon: Icons.report_outlined,
                      label: 'اختلاف في الأعداد',
                      value: discrepancyCount,
                      color: discrepancyCount > 0
                          ? AuthColors.error
                          : AuthColors.secondary,
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                _buildSearchField(),
                const SizedBox(height: 12),
                _buildStatusFilters(),
                const SizedBox(height: 20),
                if (trips.isEmpty)
                  _emptyState('لا توجد رحلات مسجلة حتى الآن.')
                else if (filteredTrips.isEmpty)
                  _emptyState('لا توجد رحلات تطابق البحث أو التصفية.')
                else
                  for (final trip in filteredTrips) _buildTripCard(trip),
                if (trips.length >= _maxTrips)
                  const Padding(
                    padding: EdgeInsets.only(top: 8),
                    child: Text(
                      'يتم عرض أحدث 200 رحلة فقط.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: AuthColors.secondary,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// Newest day first; within the same day, earliest scheduled time first.
  int _compareTrips(
    QueryDocumentSnapshot<Map<String, dynamic>> a,
    QueryDocumentSnapshot<Map<String, dynamic>> b,
  ) {
    final dayA = a.data()['day']?.toString() ?? '';
    final dayB = b.data()['day']?.toString() ?? '';
    final byDay = dayB.compareTo(dayA);
    if (byDay != 0) return byDay;

    final timeA = a.data()['scheduledTime']?.toString() ?? '99:99';
    final timeB = b.data()['scheduledTime']?.toString() ?? '99:99';
    return timeA.compareTo(timeB);
  }

  bool _matchesFilters(QueryDocumentSnapshot<Map<String, dynamic>> trip) {
    final data = trip.data();

    if (_statusFilter != 'all' && data['status'] != _statusFilter) {
      return false;
    }

    final query = _searchQuery.trim().toLowerCase();
    if (query.isEmpty) return true;

    final searchableValues = [
      data['busNumber'],
      data['school'],
      data['driverName'],
      data['day'],
      data['busId'],
      trip.id,
    ];
    return searchableValues.any(
      (value) =>
          value != null && value.toString().toLowerCase().contains(query),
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
        focusNode: _searchFocusNode,
        keyboardType: TextInputType.text,
        textDirection: TextDirection.rtl,
        style: const TextStyle(color: AuthColors.ink, fontSize: 16),
        cursorColor: AuthColors.blue,
        onChanged: (value) {
          setState(() => _searchQuery = value);
        },
        decoration: const InputDecoration(
          hintText: 'ابحث برقم الحافلة أو المدرسة أو السائق أو التاريخ...',
          hintStyle: TextStyle(color: AuthColors.secondary),
          prefixIcon: Icon(Icons.search, color: AuthColors.secondary),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
        ),
      ),
    );
  }

  Widget _buildStatusFilters() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in _statusFilters.entries)
          ChoiceChip(
            label: Text(entry.value),
            selected: _statusFilter == entry.key,
            onSelected: (_) {
              setState(() => _statusFilter = entry.key);
            },
            showCheckmark: false,
            backgroundColor: Colors.white,
            selectedColor: TripColors.blueBackground,
            side: BorderSide(
              color: _statusFilter == entry.key
                  ? AuthColors.blue
                  : AuthColors.border,
            ),
            labelStyle: TextStyle(
              color: _statusFilter == entry.key
                  ? AuthColors.blue
                  : AuthColors.secondary,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
      ],
    );
  }

  Widget _emptyState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          style: const TextStyle(color: AuthColors.secondary),
        ),
      ),
    );
  }

  Widget _buildTripCard(QueryDocumentSnapshot<Map<String, dynamic>> trip) {
    final data = trip.data();

    String displayValue(String field) {
      final value = data[field]?.toString().trim();
      return value == null || value.isEmpty ? 'غير متوفر' : value;
    }

    int intValue(String field) {
      final value = data[field];
      return value is num ? value.toInt() : 0;
    }

    final status = data['status']?.toString();
    final phase = data['phase']?.toString();
    final boarded = intValue('boardedCount');
    final alighted = intValue('alightedCount');
    final onboard = intValue('onboardCount');
    final expectedIds = data['expectedStudentIds'];
    final expectedCount = expectedIds is List ? expectedIds.length : 0;
    final showSafety = status == 'active' || status == 'completed';
    final hasOpenDiscrepancy =
        status == 'active' &&
        data['safetyStatus'] == 'discrepancy' &&
        !(boarded == alighted && onboard == 0);

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: hasOpenDiscrepancy ? AuthColors.error : AuthColors.border,
        ),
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
                  Icons.route_outlined,
                  size: 32,
                  color: AuthColors.blue,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الحافلة ${displayValue('busNumber')}',
                        style: const TextStyle(
                          color: AuthColors.ink,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tripDirectionLabel(data['direction']?.toString()),
                        style: const TextStyle(
                          color: AuthColors.secondary,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                TripBadge(style: tripStatusStyle(status, phase)),
                IconButton(
                  tooltip: 'عرض التفاصيل',
                  onPressed: () {
                    showTripDetailsDialog(context: context, tripId: trip.id);
                  },
                  icon: const Icon(
                    Icons.chevron_left,
                    color: AuthColors.secondary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _detailRow('التاريخ', ltr(displayValue('day'))),
            _detailRow('الوقت المجدول', ltr(displayValue('scheduledTime'))),
            _detailRow('السائق', displayValue('driverName')),
            _detailRow('المدرسة', displayValue('school')),
            _detailRow('الطلاب المسندون', '$expectedCount'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                _countChip('صعد', boarded),
                _countChip('نزل', alighted),
                _countChip('داخل الحافلة', onboard),
              ],
            ),
            if (showSafety) ...[
              const SizedBox(height: 12),
              TripBadge(
                style: tripLiveSafetyStyle(
                  status: status,
                  safetyStatus: data['safetyStatus']?.toString(),
                  boarded: boarded,
                  alighted: alighted,
                  onboard: onboard,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _countChip(String label, int value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AuthColors.page,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AuthColors.border),
      ),
      child: Text(
        '$label: $value',
        style: const TextStyle(
          color: AuthColors.ink,
          fontWeight: FontWeight.w600,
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
