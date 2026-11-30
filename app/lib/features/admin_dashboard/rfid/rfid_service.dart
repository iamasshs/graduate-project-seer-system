import 'package:cloud_functions/cloud_functions.dart';

/// RFID wristband operations. All writes go through Cloud Functions; the
/// app never writes rfid_assignments or student RFID fields directly.
class RfidService {
  RfidService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  /// Puts [deviceId] in enrollment mode: the next wristband tapped on that
  /// device (within the returned number of seconds) is linked to
  /// [studentId] by the backend.
  static Future<int> startEnrollment({
    required String studentId,
    required String deviceId,
  }) async {
    final result = await _functions
        .httpsCallable('startRfidEnrollment')
        .call<Map<String, dynamic>>({
          'studentId': studentId,
          'deviceId': deviceId,
        });

    final data = result.data;
    final seconds = data['expiresInSec'];

    if (data['success'] != true) {
      throw Exception('تعذر بدء تسجيل السوار.');
    }

    return seconds is num ? seconds.toInt() : 120;
  }
}
