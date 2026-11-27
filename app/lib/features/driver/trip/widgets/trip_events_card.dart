import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../../../admin_dashboard/trip_management/trip_labels.dart';
import '../../widgets/driver_ui.dart';

/// Live list of the trip's events (RFID boarding/alighting and trip
/// start/finish), newest first.
class TripEventsCard extends StatelessWidget {
  const TripEventsCard({
    super.key,
    required this.events,
    required this.studentNames,
  });

  final List<QueryDocumentSnapshot<Map<String, dynamic>>> events;
  final Map<String, String> studentNames;

  @override
  Widget build(BuildContext context) {
    final newestFirst = events.reversed.toList();

    return DriverCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DriverCardTitle('أحداث الرحلة'),
          const SizedBox(height: 6),
          if (newestFirst.isEmpty)
            const DriverMessageView(
              icon: Icons.nfc_outlined,
              message:
                  'لا توجد أحداث بعد. ستظهر هنا عمليات مسح السوار '
                  'تلقائياً.',
            )
          else
            for (final event in newestFirst)
              _EventRow(data: event.data(), studentNames: studentNames),
        ],
      ),
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.data, required this.studentNames});

  final Map<String, dynamic> data;
  final Map<String, String> studentNames;

  @override
  Widget build(BuildContext context) {
    final type = data['type']?.toString();
    final studentId = (data['studentId'] ?? '').toString();
    final guestName = (data['guestName'] ?? '').toString().trim();
    final time = formatRiyadhTimestamp(data['occurredAt'], timeOnly: true);

    final isBoarding = type == 'boarding';
    final isAlighting = type == 'alighting' || type == 'arrival';
    final color = isBoarding || isAlighting
        ? AuthColors.green
        : AuthColors.blue;
    final icon = isBoarding
        ? Icons.login_rounded
        : isAlighting
        ? Icons.logout_rounded
        : Icons.flag_outlined;

    final String title;
    if (studentId.isNotEmpty) {
      final name = studentNames[studentId] ?? '';
      title =
          '${name.isEmpty ? 'طالب غير معروف' : name} — '
          '${transportEventLabel(type)}';
    } else if (data['guestId'] != null) {
      title =
          '${guestName.isEmpty ? 'طالب' : guestName} (لأول مرة) — '
          '${transportEventLabel(type)}';
    } else {
      title = transportEventLabel(type);
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(color: AuthColors.ink, fontSize: 15),
            ),
          ),
          Text(
            time == null ? '...' : ltr(time),
            style: const TextStyle(color: AuthColors.secondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
