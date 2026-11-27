import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

/// Trip actions for the driver. Every action is a trusted Cloud Function
/// (startTrip, updateTripPhase, completeTrip); the app never writes trips,
/// counts or events itself.
class DriverTripService {
  DriverTripService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Phase changes the backend allows for a driver (mirror of
  /// DRIVER_PHASE_TRANSITIONS in functions/index.js; the backend is the
  /// authority and rejects anything else).
  static const Map<String, List<String>> driverPhaseTransitions = {
    'boarding': ['on_route', 'delayed'],
    'on_route': ['delayed', 'arrived'],
    'delayed': ['on_route', 'arrived'],
    'arrived': [],
  };

  /// Events of one trip (rules allow busId == the driver's own bus).
  /// Sorted on the device to avoid needing a composite index.
  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  tripEventsStream({required String busId, required String tripId}) {
    return _db
        .collection('transportEvents')
        .where('busId', isEqualTo: busId)
        .where('tripId', isEqualTo: tripId)
        .snapshots()
        .map((snapshot) {
          final events = snapshot.docs.toList();
          events.sort(
            (a, b) => _eventMillis(a.data()).compareTo(_eventMillis(b.data())),
          );
          return events;
        });
  }

  static int _eventMillis(Map<String, dynamic> data) {
    final value = data['occurredAt'];
    if (value is Timestamp) return value.millisecondsSinceEpoch;
    // A pending server timestamp belongs at the end of the list.
    return DateTime.now().millisecondsSinceEpoch;
  }

  /// Students currently on the bus according to the trip's RFID events
  /// (display only; completeTrip performs the real check on the server).
  static Set<String> studentsOnBus(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> events,
  ) {
    final onBus = <String>{};
    for (final event in events) {
      final data = event.data();
      final studentId = (data['studentId'] ?? '').toString();
      if (studentId.isEmpty) continue;
      switch (data['type']) {
        case 'boarding':
          onBus.add(studentId);
        case 'alighting':
        case 'arrival':
          onBus.remove(studentId);
      }
    }
    return onBus;
  }

  /// Last known ride state per student in this trip, from its RFID events:
  /// "on_bus" after boarding, "off_bus" after alighting/arrival.
  /// Display only; the backend remains the authority.
  static Map<String, String> rideStates(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> events,
  ) {
    final states = <String, String>{};
    for (final event in events) {
      final data = event.data();
      final studentId = (data['studentId'] ?? '').toString();
      if (studentId.isEmpty) continue;
      switch (data['type']) {
        case 'boarding':
          states[studentId] = 'on_bus';
        case 'alighting':
        case 'arrival':
          states[studentId] = 'off_bus';
      }
    }
    return states;
  }

  /// First-time students (guests) of one trip. Rules allow the driver of
  /// the bus to read them; only the backend can write them.
  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  tripGuestsStream({required String busId, required String tripId}) {
    return _db
        .collection('tripGuests')
        .where('busId', isEqualTo: busId)
        .where('tripId', isEqualTo: tripId)
        .snapshots()
        .map((snapshot) {
          final guests = snapshot.docs.toList();
          guests.sort(
            (a, b) => _millis(
              a.data()['boardedAt'],
            ).compareTo(_millis(b.data()['boardedAt'])),
          );
          return guests;
        });
  }

  static int _millis(Object? value) {
    if (value is Timestamp) return value.millisecondsSinceEpoch;
    return DateTime.now().millisecondsSinceEpoch;
  }

  /// Records the boarding of a first-time student (no wristband).
  static Future<void> recordGuestBoarding({
    required String tripId,
    required String name,
    String? school,
    String? grade,
    String? stop,
  }) async {
    final result = await _functions
        .httpsCallable('recordGuestBoarding')
        .call<Map<String, dynamic>>({
          'tripId': tripId,
          'name': name,
          'school': school,
          'grade': grade,
          'stop': stop,
        });

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد تسجيل صعود الطالب.');
    }
  }

  /// Records that a first-time student got off the bus.
  static Future<void> recordGuestAlighting({
    required String tripId,
    required String guestId,
  }) async {
    final result = await _functions
        .httpsCallable('recordGuestAlighting')
        .call<Map<String, dynamic>>({'tripId': tripId, 'guestId': guestId});

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد تسجيل نزول الطالب.');
    }
  }

  static Future<void> startTrip(String tripId) async {
    final result = await _functions
        .httpsCallable('startTrip')
        .call<Map<String, dynamic>>({'tripId': tripId});

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد بدء الرحلة.');
    }
  }

  static Future<void> updatePhase({
    required String tripId,
    required String phase,
  }) async {
    final result = await _functions
        .httpsCallable('updateTripPhase')
        .call<Map<String, dynamic>>({'tripId': tripId, 'phase': phase});

    if (result.data['success'] != true) {
      throw Exception('تعذر تأكيد تغيير حالة الرحلة.');
    }
  }

  /// Asks the backend to confirm the bus is empty and complete the trip.
  /// When the counts do not match the backend refuses, marks the trip as
  /// "discrepancy" and alerts the administration. There is no override.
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
    int readInt(String key) {
      final value = data[key];
      return value is num ? value.toInt() : 0;
    }

    final rawIds = data['studentIds'];
    return (
      completed: data['completed'] == true,
      boarded: readInt('boarded'),
      alighted: readInt('alighted'),
      onboard: readInt('onboard'),
      studentIds: rawIds is List
          ? rawIds.map((id) => id.toString()).toList()
          : const <String>[],
    );
  }

  /// Arabic message for a failed action. Raw errors are never shown.
  static String errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      final message = error.message ?? '';
      switch (error.code) {
        case 'permission-denied':
          return 'لا تملك صلاحية إدارة هذه الرحلة.';
        case 'not-found':
          return 'لم يتم العثور على الرحلة.';
        case 'unauthenticated':
          return 'انتهت الجلسة. سجّل الدخول مجدداً.';
        case 'resource-exhausted':
          return 'تم الوصول للحد الأقصى لطلاب أول مرة في هذه الرحلة (10).';
        case 'invalid-argument':
          return 'تحقق من البيانات المدخلة (الاسم من 2 إلى 60 حرفاً).';
        case 'unavailable':
        case 'deadline-exceeded':
          return 'تعذر الاتصال بالخادم. تحقق من الإنترنت وحاول مجدداً.';
        case 'failed-precondition':
          if (message.contains('scheduled day')) {
            return 'لا يمكن بدء الرحلة إلا في يومها المجدول.';
          }
          if (message.contains('already has an active trip')) {
            return 'توجد رحلة نشطة أخرى لهذه الحافلة. أكملها أولاً.';
          }
          if (message.contains('driver changed')) {
            return 'تغيّر سائق الحافلة بعد إنشاء الرحلة. تواصل مع الإدارة.';
          }
          if (message.contains('after the trip has arrived')) {
            return 'لا يمكن تسجيل صعود طالب بعد الوصول.';
          }
          if (message.contains('already got off')) {
            return 'تم تسجيل نزول هذا الطالب مسبقاً.';
          }
          if (message.contains('record first-time students')) {
            return 'يمكن تسجيل طلاب أول مرة أثناء رحلة نشطة فقط.';
          }
          if (message.contains('has not started')) {
            return 'هذه الرحلة بدأت أو انتهت بالفعل.';
          }
          if (message.contains('phase change is not allowed')) {
            return 'لا يمكن الانتقال إلى هذه الحالة من الحالة الحالية.';
          }
          if (message.contains('active trip')) {
            return 'الرحلة ليست نشطة حالياً.';
          }
          return 'لا يمكن تنفيذ هذا الإجراء في حالة الرحلة الحالية.';
      }
    }
    return 'حدث خطأ غير متوقع. حاول مجدداً.';
  }
}
