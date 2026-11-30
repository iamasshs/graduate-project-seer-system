import 'package:cloud_functions/cloud_functions.dart';

/// Admin-only calls to the bus device simulator. The backend runs exactly
/// the same logic as the real ESP32 endpoints; events are marked with the
/// source "simulator".
class DeviceSimulatorService {
  DeviceSimulatorService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  /// A short route in Riyadh used for the "play route" demo.
  static const List<(double, double)> demoRoute = [
    (24.7136, 46.6753),
    (24.7158, 46.6781),
    (24.7181, 46.6810),
    (24.7204, 46.6838),
    (24.7228, 46.6866),
    (24.7251, 46.6894),
    (24.7275, 46.6921),
    (24.7298, 46.6949),
    (24.7321, 46.6977),
    (24.7344, 46.7005),
    (24.7367, 46.7032),
    (24.7390, 46.7060),
  ];

  static Future<String> scanStudent({
    required String busId,
    required String studentId,
  }) async {
    final result = await _functions
        .httpsCallable('simulateScan')
        .call<Map<String, dynamic>>({'busId': busId, 'studentId': studentId});
    return (result.data['result'] ?? '').toString();
  }

  static Future<String> scanUnknownCard(String busId) async {
    final result = await _functions
        .httpsCallable('simulateScan')
        .call<Map<String, dynamic>>({'busId': busId, 'unknown': true});
    return (result.data['result'] ?? '').toString();
  }

  /// Returns whether the bus has an active trip.
  static Future<bool> sendTelemetry({
    required String busId,
    double? lat,
    double? lng,
    bool gpsFix = true,
  }) async {
    final result = await _functions
        .httpsCallable('simulateTelemetry')
        .call<Map<String, dynamic>>({
          'busId': busId,
          'lat': lat,
          'lng': lng,
          'gpsFix': gpsFix,
        });
    return result.data['tripActive'] == true;
  }

  /// Arabic label for a scan result code.
  static String scanResultLabel(String code) {
    switch (code) {
      case 'BOARDED':
        return 'تم تسجيل الصعود';
      case 'ALIGHTED':
        return 'تم تسجيل النزول';
      case 'DUPLICATE':
        return 'مسح مكرر خلال دقيقتين — تم تجاهله';
      case 'UNKNOWN_CARD':
        return 'سوار غير مسجّل — أُرسل تنبيه للإدارة';
      case 'NO_ACTIVE_TRIP':
        return 'لا توجد رحلة نشطة — حُفظ المسح وأُرسل تنبيه';
      case 'DEVICE_NOT_ASSIGNED':
        return 'الجهاز غير مربوط بحافلة';
    }
    return code.isEmpty ? 'نتيجة غير معروفة' : code;
  }

  /// Arabic message for a failed call. Raw errors are never shown.
  static String errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      switch (error.code) {
        case 'failed-precondition':
          return 'لا يوجد جهاز نشط مربوط بهذه الحافلة.';
        case 'permission-denied':
          return 'المحاكي متاح للإدارة فقط.';
        case 'not-found':
          return 'لم يتم العثور على الطالب.';
      }
    }
    return 'تعذر تنفيذ العملية. حاول مجدداً.';
  }
}
