import 'package:cloud_functions/cloud_functions.dart';

/// Admin calls for parent accounts. All writes go through Cloud Functions.
class ParentAdminService {
  ParentAdminService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  /// Saudi mobile validation (same rule as the backend):
  /// 05XXXXXXXX, 5XXXXXXXX, 9665XXXXXXXX or +9665XXXXXXXX.
  static final RegExp saudiPhone = RegExp(r'^(?:\+?966|0)?5\d{8}$');

  static bool isValidPhone(String value) {
    return saudiPhone.hasMatch(value.replaceAll(RegExp(r'[\s-]'), ''));
  }

  static Future<void> createParent({
    required String name,
    required String email,
    required String phone,
    required List<String> studentIds,
  }) async {
    final result = await _functions
        .httpsCallable('createParent')
        .call<Map<String, dynamic>>({
          'name': name,
          'email': email,
          'phone': phone,
          'studentIds': studentIds,
        });
    if (result.data['success'] != true) {
      throw Exception('تعذر إنشاء الحساب.');
    }
  }

  static Future<void> updateParent({
    required String parentId,
    required String name,
    required String phone,
    required String email,
    required List<String> studentIds,
  }) async {
    final result = await _functions
        .httpsCallable('updateParent')
        .call<Map<String, dynamic>>({
          'parentId': parentId,
          'name': name,
          'phone': phone,
          'email': email,
          'studentIds': studentIds,
        });
    if (result.data['success'] != true) {
      throw Exception('تعذر حفظ التعديلات.');
    }
  }

  /// Deletes the parent and the children linked only to this parent.
  /// Returns ({deleted, kept}) student counts.
  static Future<({int deleted, int kept})> deleteParent(String parentId) async {
    final result = await _functions
        .httpsCallable('deleteParent')
        .call<Map<String, dynamic>>({'parentId': parentId});
    final data = result.data;
    if (data['success'] != true) {
      throw Exception('تعذر حذف الحساب.');
    }
    int read(String key) {
      final value = data[key];
      return value is num ? value.toInt() : 0;
    }

    return (deleted: read('deletedStudents'), kept: read('keptStudents'));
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
              'سعودي صحيح، وطالب واحد على الأقل.';
        case 'not-found':
          return 'لم يتم العثور على الحساب أو أحد الطلاب المختارين.';
        case 'permission-denied':
          return 'ليس لديك صلاحية لتنفيذ هذا الإجراء.';
        case 'failed-precondition':
          return 'لا يمكن الحذف الآن: أحد الأبناء داخل حافلة في رحلة '
              'نشطة. حاول بعد اكتمال الرحلة.';
      }
    }
    return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
  }
}
