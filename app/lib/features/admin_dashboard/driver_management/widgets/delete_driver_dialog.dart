import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';

Future<bool> showDeleteDriverDialog({
  required BuildContext context,
  required String driverId,
  required String driverName,
  String? busNumber,
}) async {
  final assigned = busNumber != null && busNumber.trim().isNotEmpty;

  final confirmed = await showDialog<bool>(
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
        title: const Text(
          'حذف السائق',
          style: TextStyle(
            color: AuthColors.ink,
            fontSize: 21,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AuthColors.errorBackground,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: AuthColors.error,
                size: 23,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  assigned
                      ? 'السائق "$driverName" مسند حالياً إلى الحافلة '
                            '$busNumber، ولن يقبل النظام حذفه. أسند الحافلة '
                            'لسائق آخر أولاً من قسم «الحافلات»، ثم أعد '
                            'المحاولة.'
                      : 'هل أنت متأكد من حذف حساب السائق '
                            '"$driverName"؟ لا يمكن التراجع عن هذا الإجراء.',
                  style: const TextStyle(
                    color: AuthColors.ink,
                    fontSize: 14,
                    height: 1.6,
                  ),
                ),
              ),
            ],
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(dialogContext, false);
            },
            style: TextButton.styleFrom(foregroundColor: AuthColors.blue),
            child: const Text(
              'إلغاء',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AuthColors.error,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
            onPressed: assigned
                ? null
                : () {
                    Navigator.pop(dialogContext, true);
                  },
            icon: const Icon(Icons.delete_outline, size: 19),
            label: const Text(
              'حذف',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    ),
  );

  if (confirmed != true) return false;
  if (!context.mounted) return false;

  try {
    final callable = FirebaseFunctions.instanceFor(
      region: 'us-central1',
    ).httpsCallable('deleteDriver');

    await callable.call<Map<String, dynamic>>({'driverId': driverId});

    if (!context.mounted) return true;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AuthColors.green,
        content: Text(
          'تم حذف حساب السائق بنجاح.',
          style: TextStyle(color: Colors.white),
        ),
      ),
    );

    return true;
  } on FirebaseFunctionsException catch (error) {
    if (!context.mounted) return false;

    final message = error.code == 'failed-precondition'
        ? 'يجب إعادة تعيين الحافلة المرتبطة بالسائق قبل حذفه.'
        : error.code == 'permission-denied'
        ? 'ليس لديك صلاحية لحذف هذا الحساب.'
        : 'تعذر حذف حساب السائق. حاول مرة أخرى.';

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: AuthColors.error,
        content: Text(message, style: const TextStyle(color: Colors.white)),
      ),
    );

    return false;
  } catch (_) {
    if (!context.mounted) return false;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        backgroundColor: AuthColors.error,
        content: Text(
          'حدث خطأ غير متوقع أثناء حذف السائق.',
          style: TextStyle(color: Colors.white),
        ),
      ),
    );

    return false;
  }
}
