import 'package:cloud_functions/cloud_functions.dart';

/// Calls the trip Cloud Functions. The app never writes trips directly.
class AdminTripService {
  AdminTripService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  /// Creates a scheduled trip (status "not_started").
  ///
  /// [day] is YYYY-MM-DD, [direction] is "to_school" or "to_home",
  /// [scheduledTime] is HH:mm (24-hour).
  static Future<({String tripId, int expectedStudentCount})> createTrip({
    required String busId,
    required String day,
    required String direction,
    required String scheduledTime,
  }) async {
    final callable = _functions.httpsCallable('createTrip');

    final result = await callable.call<Map<String, dynamic>>({
      'busId': busId,
      'day': day,
      'direction': direction,
      'scheduledTime': scheduledTime,
    });

    final data = result.data;
    final tripId = data['tripId'];
    final count = data['expectedStudentCount'];

    if (data['success'] != true || tripId is! String || tripId.isEmpty) {
      throw Exception('تعذر تأكيد إنشاء الرحلة.');
    }

    return (
      tripId: tripId,
      expectedStudentCount: count is num ? count.toInt() : 0,
    );
  }

  /// Starts a scheduled trip. When called by ADMIN it is recorded in
  /// audit_logs by the backend.
  static Future<void> startTrip(String tripId) async {
    final result = await _functions
        .httpsCallable('startTrip')
        .call<Map<String, dynamic>>({'tripId': tripId});

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد بدء الرحلة.');
    }
  }

  /// Changes the phase of an active trip. ADMIN must provide [reason].
  static Future<void> updateTripPhase({
    required String tripId,
    required String phase,
    required String reason,
  }) async {
    final result = await _functions
        .httpsCallable('updateTripPhase')
        .call<Map<String, dynamic>>({
          'tripId': tripId,
          'phase': phase,
          'reason': reason,
        });

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد تغيير المرحلة.');
    }
  }

  /// Asks the backend to complete the trip. The backend enforces the
  /// Tally-Based Safety Protocol; there is no override option.
  static Future<
    ({
      bool completed,
      int boarded,
      int alighted,
      int onboard,
      List<String> studentIds,
    })
  >
  completeTrip(String tripId) async {
    final result = await _functions
        .httpsCallable('completeTrip')
        .call<Map<String, dynamic>>({'tripId': tripId});

    final data = result.data;
    int count(String key) {
      final value = data[key];
      return value is num ? value.toInt() : 0;
    }

    final ids = data['studentIds'];

    return (
      completed: data['completed'] == true,
      boarded: count('boarded'),
      alighted: count('alighted'),
      onboard: count('onboard'),
      studentIds: ids is List ? ids.whereType<String>().toList() : <String>[],
    );
  }

  /// Cancels a trip that has not started (ADMIN only, reason required).
  static Future<void> cancelTrip({
    required String tripId,
    required String reason,
  }) async {
    final result = await _functions
        .httpsCallable('cancelTrip')
        .call<Map<String, dynamic>>({'tripId': tripId, 'reason': reason});

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد إلغاء الرحلة.');
    }
  }
}
