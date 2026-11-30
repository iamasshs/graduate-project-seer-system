import 'package:cloud_functions/cloud_functions.dart';

/// Marks a child absent from school transport for TODAY through the
/// markParentAbsence Cloud Function (no date or reason, per the draft).
class ParentAbsenceService {
  ParentAbsenceService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  /// Returns true when the absence was already recorded today.
  static Future<bool> markAbsentToday(String studentId) async {
    final result = await _functions
        .httpsCallable('markParentAbsence')
        .call<Map<String, dynamic>>({'studentId': studentId});
    if (result.data['success'] != true) {
      throw Exception('تعذر تسجيل الغياب.');
    }
    return result.data['alreadyMarked'] == true;
  }

  /// Arabic message for a failed call. Raw errors are never shown.
  static String errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      final message = error.message ?? '';
      switch (error.code) {
        case 'permission-denied':
          return 'هذا الطالب غير مرتبط بحسابك.';
        case 'failed-precondition':
          if (message.contains('not assigned to a bus')) {
            return 'الطالب غير مسند إلى حافلة.';
          }
          return 'لا يمكن تسجيل الغياب بعد بدء الرحلة أو صعود الطالب.';
        case 'unavailable':
        case 'deadline-exceeded':
          return 'تعذر الاتصال بالخادم. تحقق من الإنترنت.';
      }
    }
    return 'حدث خطأ أثناء تسجيل الغياب. حاول مجدداً.';
  }
}
