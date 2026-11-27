import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Read-only access to the signed-in driver's own data.
///
/// The driver app never writes trips, counts or events directly. Every
/// change goes through the trusted Cloud Functions (startTrip,
/// updateTripPhase, completeTrip). Security rules allow a driver to read
/// only the bus where buses.driverId == uid and the trips where
/// trips.driverUid == uid.
class DriverSessionService {
  DriverSessionService._();

  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  static String? get currentUid => FirebaseAuth.instance.currentUser?.uid;

  /// Today's transport day in Riyadh time (UTC+3), formatted YYYY-MM-DD.
  /// Matches the `day` field written by createTrip.
  static String riyadhToday() {
    final riyadh = DateTime.now().toUtc().add(const Duration(hours: 3));
    String two(int value) => value.toString().padLeft(2, '0');
    return '${riyadh.year}-${two(riyadh.month)}-${two(riyadh.day)}';
  }

  /// The driver's own profile document in `users`.
  static Stream<DocumentSnapshot<Map<String, dynamic>>> profileStream(
    String uid,
  ) {
    return _db.collection('users').doc(uid).snapshots();
  }

  /// The bus assigned to this driver, or null when none is assigned.
  static Stream<QueryDocumentSnapshot<Map<String, dynamic>>?> busStream(
    String uid,
  ) {
    return _db
        .collection('buses')
        .where('driverId', isEqualTo: uid)
        .limit(1)
        .snapshots()
        .map((snapshot) => snapshot.docs.isEmpty ? null : snapshot.docs.first);
  }

  /// Today's trips for this driver, sorted by scheduled time.
  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  todayTripsStream(String uid) {
    return _db
        .collection('trips')
        .where('driverUid', isEqualTo: uid)
        .where('day', isEqualTo: riyadhToday())
        .snapshots()
        .map((snapshot) {
          final trips = snapshot.docs.toList();
          trips.sort((a, b) {
            final first = (a.data()['scheduledTime'] ?? '').toString();
            final second = (b.data()['scheduledTime'] ?? '').toString();
            return first.compareTo(second);
          });
          return trips;
        });
  }

  /// Students assigned to the driver's bus (rules allow busId == own bus).
  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  busStudentsStream(String busId) {
    return _db
        .collection('students')
        .where('busId', isEqualTo: busId)
        .snapshots()
        .map((snapshot) => snapshot.docs);
  }

  /// Today's parent absences for the driver's bus. Written only by the
  /// trusted backend when a parent marks a child absent.
  static Stream<List<QueryDocumentSnapshot<Map<String, dynamic>>>>
  todayAbsencesStream(String busId) {
    return _db
        .collection('parentAbsences')
        .where('busId', isEqualTo: busId)
        .where('day', isEqualTo: riyadhToday())
        .snapshots()
        .map((snapshot) => snapshot.docs);
  }

  /// The trip the driver should focus on now: the active trip, otherwise
  /// the next trip that has not started, otherwise the latest finished one.
  static QueryDocumentSnapshot<Map<String, dynamic>>? pickCurrentTrip(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> trips,
  ) {
    for (final trip in trips) {
      if (trip.data()['status'] == 'active') return trip;
    }
    for (final trip in trips) {
      if (trip.data()['status'] == 'not_started') return trip;
    }
    for (final trip in trips.reversed) {
      if (trip.data()['status'] == 'completed') return trip;
    }
    return null;
  }

  /// Reads a non-negative integer count from trip data (0 when missing).
  static int count(Map<String, dynamic> data, String field) {
    final value = data[field];
    return value is int && value >= 0 ? value : 0;
  }

  /// Friendly Arabic message for a stream error. Raw Firebase errors are
  /// never shown to the driver.
  static String errorMessage(Object? error) {
    if (error is FirebaseException && error.code == 'permission-denied') {
      return 'لا توجد صلاحية لقراءة هذه البيانات. تواصل مع إدارة المدرسة.';
    }
    return 'حدث خطأ أثناء تحميل البيانات.';
  }
}
