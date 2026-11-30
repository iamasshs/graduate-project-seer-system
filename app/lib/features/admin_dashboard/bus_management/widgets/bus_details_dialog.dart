import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import 'add_bus_dialog.dart';

Future<void> showBusDetailsDialog({
  required BuildContext context,
  required QueryDocumentSnapshot<Map<String, dynamic>> bus,
  String? driverName,
  String driverPhone = '',
  int studentCount = 0,
  String? deviceId,
}) async {
  final data = bus.data();

  String displayValue(String field) {
    final value = data[field]?.toString().trim();
    return value == null || value.isEmpty ? 'غير متوفر' : value;
  }

  await showDialog<void>(
    context: context,
    builder: (dialogContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AuthColors.border),
        ),
        title: const Row(
          children: [
            Icon(
              Icons.directions_bus_outlined,
              color: AuthColors.blue,
              size: 24,
            ),
            SizedBox(width: 10),
            Text(
              'تفاصيل الحافلة',
              style: TextStyle(
                color: AuthColors.ink,
                fontSize: 21,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AuthColors.page,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AuthColors.border),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _detailRow('رقم الحافلة', displayValue('busNumber')),
                _detailRow('المدرسة', displayValue('school')),
                _detailRow('المسار', displayValue('route')),
                _detailRow(
                  'الفئة',
                  data['gender'] == 'female'
                      ? 'بنات'
                      : data['gender'] == 'male'
                      ? 'بنين'
                      : 'غير محددة',
                ),
                _detailRow('السائق', driverName ?? 'بدون سائق'),
                if (driverName != null && driverPhone.isNotEmpty)
                  _detailRow('جوال السائق', driverPhone),
                _detailRow('الطلاب المسندون', '$studentCount'),
                _detailRow('جهاز الحافلة', deviceId ?? 'لا يوجد جهاز'),
              ],
            ),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
        actions: [
          TextButton.icon(
            onPressed: () async {
              Navigator.pop(dialogContext);

              if (!context.mounted) return;

              await showDialog<bool>(
                context: context,
                builder: (_) => AddBusDialog(bus: bus),
              );
            },
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('تعديل'),
            style: TextButton.styleFrom(foregroundColor: AuthColors.blue),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            style: TextButton.styleFrom(foregroundColor: AuthColors.secondary),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    ),
  );
}

Widget _detailRow(String label, String value) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: RichText(
      text: TextSpan(
        style: const TextStyle(
          color: AuthColors.secondary,
          fontSize: 14,
          height: 1.6,
        ),
        children: [
          TextSpan(
            text: '$label: ',
            style: const TextStyle(
              color: AuthColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          TextSpan(text: value),
        ],
      ),
    ),
  );
}
