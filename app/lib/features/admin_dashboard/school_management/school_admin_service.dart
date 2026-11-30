import 'package:cloud_functions/cloud_functions.dart';

/// Admin calls for the schools registry. All writes go through Cloud
/// Functions; the dashboard only reads.
class SchoolAdminService {
  SchoolAdminService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  /// Stage values stored in Firestore, with their Arabic labels.
  static const Map<String, String> stages = {
    'primary': 'ابتدائية',
    'intermediate': 'متوسطة',
    'secondary': 'ثانوية',
  };

  static String? stageLabel(Object? stage) => stages[stage?.toString()];

  static Future<void> createSchool({
    required String name,
    required String stage,
    String? district,
  }) async {
    final result = await _functions
        .httpsCallable('createSchool')
        .call<Map<String, dynamic>>({
          'name': name,
          'stage': stage,
          if (district != null && district.trim().isNotEmpty)
            'district': district.trim(),
        });
    if (result.data['success'] != true) {
      throw Exception('تعذر إضافة المدرسة.');
    }
  }

  static Future<void> deleteSchool(String schoolId) async {
    final result = await _functions
        .httpsCallable('deleteSchool')
        .call<Map<String, dynamic>>({'schoolId': schoolId});
    if (result.data['success'] != true) {
      throw Exception('تعذر حذف المدرسة.');
    }
  }

  /// Arabic message for a failed call. Raw errors are never shown.
  static String errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      switch (error.code) {
        case 'already-exists':
          return 'هذه المدرسة مسجلة مسبقاً.';
        case 'invalid-argument':
          return 'تحقق من البيانات: اسم المدرسة (3 أحرف على الأقل) '
              'والمرحلة الدراسية.';
        case 'not-found':
          return 'لم يتم العثور على المدرسة.';
        case 'failed-precondition':
          return 'لا يمكن حذف مدرسة مرتبط بها طلاب أو حافلات.';
        case 'permission-denied':
          return 'ليس لديك صلاحية لتنفيذ هذا الإجراء.';
      }
    }
    return 'حدث خطأ غير متوقع. حاول مرة أخرى.';
  }
}
