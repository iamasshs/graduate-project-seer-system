import 'package:cloud_functions/cloud_functions.dart';

/// Admin calls for driver accounts. All writes go through Cloud Functions.
class AdminDriverService {
  AdminDriverService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  /// Saudi mobile validation (same rule as the backend):
  /// 05XXXXXXXX, 5XXXXXXXX, 9665XXXXXXXX or +9665XXXXXXXX.
  static final RegExp saudiPhone = RegExp(r'^(?:\+?966|0)?5\d{8}$');

  static bool isValidPhone(String value) {
    return saudiPhone.hasMatch(value.replaceAll(RegExp(r'[\s-]'), ''));
  }

  static Future<void> createDriver({
    required String name,
    required String email,
    required String phone,
  }) async {
    final result = await _functions
        .httpsCallable('createDriver')
        .call<Map<String, dynamic>>({
          'name': name.trim(),
          'email': email.trim().toLowerCase(),
          'phone': phone.trim(),
        });
    if (result.data['success'] != true) {
      throw Exception('تعذر إنشاء حساب السائق.');
    }
  }

  /// [email] is optional: omitted or unchanged keeps the current email.
  static Future<void> updateDriver({
    required String driverId,
    required String name,
    required String phone,
    String? email,
  }) async {
    final result = await _functions
        .httpsCallable('updateDriver')
        .call<Map<String, dynamic>>({
          'driverId': driverId,
          'name': name.trim(),
          'phone': phone.trim(),
          if (email != null && email.trim().isNotEmpty)
            'email': email.trim().toLowerCase(),
        });

    if (result.data['success'] != true || result.data['driverId'] != driverId) {
      throw Exception('تعذر تأكيد تحديث بيانات السائق.');
    }
  }

  static Future<void> deleteDriver(String driverId) async {
    final result = await _functions
        .httpsCallable('deleteDriver')
        .call<Map<String, dynamic>>({'driverId': driverId});
    if (result.data['success'] != true) {
      throw Exception('تعذر حذف حساب السائق.');
    }
  }

  /// Arabic message for a failed call. Raw errors are never shown.
  static String errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      final message = error.message ?? '';
      switch (error.code) {
        case 'already-exists':
          return message.contains('mobile')
              ? 'رقم الجوال مستخدم في حساب آخر.'
              : 'يوجد حساب مسجل بهذا البريد الإلكتروني.';
        case 'invalid-argument':
          return 'تحقق من البيانات: الاسم، والبريد الإلكتروني، ورقم جوال '
              'سعودي صحيح.';
        case 'not-found':
          return 'لم يتم العثور على حساب السائق.';
        case 'permission-denied':
          return 'ليس لديك صلاحية لتنفيذ هذا الإجراء.';
        case 'unauthenticated':
          return 'يرجى تسجيل الدخول مرة أخرى.';
        case 'failed-precondition':
          return 'لا يمكن حذف السائق وهو مسند إلى حافلة. أسند الحافلة '
              'لسائق آخر أولاً من قسم «الحافلات».';
      }
    }
    return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
  }
}
