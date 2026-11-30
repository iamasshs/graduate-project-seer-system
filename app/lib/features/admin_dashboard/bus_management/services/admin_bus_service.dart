import 'package:cloud_functions/cloud_functions.dart';

class AdminBusService {
  AdminBusService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static Future<void> deleteBus({required String busId}) async {
    final callable = _functions.httpsCallable('deleteBus');

    final result = await callable.call<Map<String, dynamic>>({'busId': busId});

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد حذف الحافلة.');
    }
  }

  static Future<String> createBus({
    required String busNumber,
    required String school,
    required String route,
    required String gender,
    String? driverId,
  }) async {
    final callable = _functions.httpsCallable('createBus');

    final result = await callable.call<Map<String, dynamic>>({
      'busNumber': busNumber.trim(),
      'school': school.trim(),
      'route': route.trim(),
      'gender': gender,
      'driverId': driverId?.trim() ?? '',
    });

    final data = result.data;
    final busId = data['busId'];

    if (data['success'] != true || busId is! String || busId.isEmpty) {
      throw Exception('تعذر تأكيد إنشاء الحافلة.');
    }

    return busId;
  }

  static Future<void> updateBus({
    required String busId,
    required String busNumber,
    required String school,
    required String route,
    required String gender,
    String? driverId,
  }) async {
    final callable = _functions.httpsCallable('updateBus');

    final result = await callable.call<Map<String, dynamic>>({
      'busId': busId,
      'busNumber': busNumber.trim(),
      'school': school.trim(),
      'route': route.trim(),
      'gender': gender,
      'driverId': driverId?.trim() ?? '',
    });

    if (result.data['success'] != true || result.data['busId'] != busId) {
      throw Exception('تعذر تأكيد تحديث الحافلة.');
    }
  }

  static Future<void> assignStudentsToBus({
    required String busId,
    required List<String> studentIds,
  }) async {
    final callable = _functions.httpsCallable('assignStudentsToBus');

    final result = await callable.call<Map<String, dynamic>>({
      'busId': busId,
      'studentIds': studentIds,
    });

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد إسناد الطلاب إلى الحافلة.');
    }
  }

  static Future<void> unassignStudentFromBus({
    required String busId,
    required String studentId,
  }) async {
    final callable = _functions.httpsCallable('unassignStudentFromBus');

    final result = await callable.call<Map<String, dynamic>>({
      'busId': busId,
      'studentId': studentId,
    });

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد إلغاء إسناد الطالب.');
    }
  }
}
