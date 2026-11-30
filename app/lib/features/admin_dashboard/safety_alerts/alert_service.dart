import 'package:cloud_functions/cloud_functions.dart';

/// Alert handling goes through the handleAlert Cloud Function. The app never
/// writes alerts directly, and the alert evidence is never changed.
class AlertService {
  AlertService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  /// [action] is "acknowledge" (open -> acknowledged) or "resolve"
  /// (open/acknowledged -> resolved, [note] required).
  static Future<void> handleAlert({
    required String alertId,
    required String action,
    String? note,
  }) async {
    final result = await _functions
        .httpsCallable('handleAlert')
        .call<Map<String, dynamic>>({
          'alertId': alertId,
          'action': action,
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        });

    if (result.data['success'] != true) {
      throw Exception('تعذر تحديث التنبيه.');
    }
  }
}
