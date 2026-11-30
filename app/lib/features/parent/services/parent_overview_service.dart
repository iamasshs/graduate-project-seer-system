import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

/// Today's trip of a child's bus (from getParentOverview).
class ParentTrip {
  const ParentTrip({
    required this.tripId,
    this.status,
    this.phase,
    this.direction,
    this.scheduledTime,
    this.startedAt,
    this.completedAt,
  });

  final String tripId;
  final String? status;
  final String? phase;
  final String? direction;
  final String? scheduledTime;
  final DateTime? startedAt;
  final DateTime? completedAt;

  bool get isActive => status == 'active';

  factory ParentTrip.fromMap(Map<String, dynamic> map) {
    return ParentTrip(
      tripId: (map['tripId'] ?? '').toString(),
      status: map['status']?.toString(),
      phase: map['phase']?.toString(),
      direction: map['direction']?.toString(),
      scheduledTime: map['scheduledTime']?.toString(),
      startedAt: _date(map['startedAt']),
      completedAt: _date(map['completedAt']),
    );
  }
}

/// Live bus location (only sent while the trip is active).
class ParentBusLocation {
  const ParentBusLocation({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.updatedAt,
  });

  final double latitude;
  final double longitude;
  final double? accuracy;
  final DateTime? updatedAt;

  static ParentBusLocation? fromMap(Object? value) {
    if (value is! Map) return null;
    final lat = value['latitude'];
    final lng = value['longitude'];
    if (lat is! num || lng is! num) return null;
    final accuracy = value['accuracy'];
    return ParentBusLocation(
      latitude: lat.toDouble(),
      longitude: lng.toDouble(),
      accuracy: accuracy is num ? accuracy.toDouble() : null,
      updatedAt: _date(value['updatedAt']),
    );
  }
}

/// The child's bus with its driver contact and today's trip.
class ParentBus {
  const ParentBus({
    required this.busId,
    this.busNumber,
    this.route,
    this.school,
    this.driverName,
    this.driverPhone,
    this.trip,
    this.location,
  });

  final String busId;
  final String? busNumber;
  final String? route;
  final String? school;
  final String? driverName;
  final String? driverPhone;
  final ParentTrip? trip;
  final ParentBusLocation? location;

  static ParentBus? fromMap(Object? value) {
    if (value is! Map) return null;
    final map = Map<String, dynamic>.from(value);
    final trip = map['trip'];
    return ParentBus(
      busId: (map['busId'] ?? '').toString(),
      busNumber: map['busNumber']?.toString(),
      route: map['route']?.toString(),
      school: map['school']?.toString(),
      driverName: map['driverName']?.toString(),
      driverPhone: map['driverPhone']?.toString(),
      trip: trip is Map
          ? ParentTrip.fromMap(Map<String, dynamic>.from(trip))
          : null,
      location: ParentBusLocation.fromMap(map['location']),
    );
  }
}

/// One linked child with today's transport information.
class ParentChild {
  const ParentChild({
    required this.studentId,
    this.name,
    this.school,
    this.grade,
    this.gender,
    required this.absentToday,
    this.status,
    this.boardedAt,
    this.alightedAt,
    this.lastUpdateAt,
    this.bus,
  });

  final String studentId;
  final String? name;
  final String? school;
  final String? grade;

  /// male | female (for correct Arabic wording).
  final String? gender;
  final bool absentToday;

  bool get isFemale => gender == 'female';

  /// on_bus / off_bus / arrived / absent / null (no movement today).
  final String? status;
  final DateTime? boardedAt;
  final DateTime? alightedAt;
  final DateTime? lastUpdateAt;
  final ParentBus? bus;

  String get displayName => (name ?? '').trim().isEmpty ? 'طالب' : name!.trim();

  factory ParentChild.fromMap(Map<String, dynamic> map) {
    return ParentChild(
      studentId: (map['studentId'] ?? '').toString(),
      name: map['name']?.toString(),
      school: map['school']?.toString(),
      grade: map['grade']?.toString(),
      gender: map['gender']?.toString(),
      absentToday: map['absentToday'] == true,
      status: map['status']?.toString(),
      boardedAt: _date(map['boardedAt']),
      alightedAt: _date(map['alightedAt']),
      lastUpdateAt: _date(map['lastUpdateAt']),
      bus: ParentBus.fromMap(map['bus']),
    );
  }
}

/// Everything the parent home needs, from one backend call.
class ParentOverview {
  const ParentOverview({
    required this.day,
    this.parentName,
    this.parentPhone,
    this.parentEmail,
    required this.children,
  });

  final String day;
  final String? parentName;
  final String? parentPhone;
  final String? parentEmail;
  final List<ParentChild> children;

  int get activeTrips {
    final ids = <String>{
      for (final child in children)
        if (child.bus?.trip?.isActive == true) child.bus!.trip!.tripId,
    };
    return ids.length;
  }

  factory ParentOverview.fromMap(Map<String, dynamic> map) {
    final raw = map['children'];
    return ParentOverview(
      day: (map['day'] ?? '').toString(),
      parentName: map['parentName']?.toString(),
      parentPhone: map['parentPhone']?.toString(),
      parentEmail: map['parentEmail']?.toString(),
      children: raw is List
          ? [
              for (final item in raw)
                if (item is Map)
                  ParentChild.fromMap(Map<String, dynamic>.from(item)),
            ]
          : const [],
    );
  }
}

DateTime? _date(Object? value) {
  if (value is num) {
    return DateTime.fromMillisecondsSinceEpoch(value.toInt());
  }
  return null;
}

/// Calls getParentOverview. The backend returns only the signed-in
/// parent's own children; the app never writes transport data.
class ParentOverviewService {
  ParentOverviewService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  /// How often the overview refreshes while the screen is open.
  static const Duration refreshInterval = Duration(seconds: 20);

  static Future<ParentOverview> fetch() async {
    final result = await _functions
        .httpsCallable('getParentOverview')
        .call<Map<String, dynamic>>();
    if (result.data['success'] != true) {
      throw Exception('تعذر تحميل البيانات.');
    }
    return ParentOverview.fromMap(result.data);
  }

  /// Arabic message for a failed call. Raw errors are never shown.
  static String errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      switch (error.code) {
        case 'permission-denied':
          return 'هذا الحساب ليس حساب ولي أمر.';
        case 'unauthenticated':
          return 'انتهت الجلسة. سجّل الدخول مجدداً.';
        case 'unavailable':
        case 'deadline-exceeded':
          return 'تعذر الاتصال بالخادم. تحقق من الإنترنت.';
      }
    }
    return 'حدث خطأ أثناء تحميل البيانات.';
  }
}

/// Holds the latest overview and refreshes it periodically while the parent
/// app is open. Shared by all parent tabs so data is loaded once.
class ParentOverviewController {
  ParentOverviewController() {
    refresh();
    _timer = Timer.periodic(ParentOverviewService.refreshInterval, (_) {
      refresh(silent: true);
    });
  }

  Timer? _timer;
  bool _disposed = false;

  final ValueNotifier<ParentOverviewState> state = ValueNotifier(
    const ParentOverviewState.loading(),
  );

  Future<void> refresh({bool silent = false}) async {
    if (!silent && state.value.data == null) {
      state.value = const ParentOverviewState.loading();
    }
    try {
      final data = await ParentOverviewService.fetch();
      if (!_disposed) state.value = ParentOverviewState.ready(data);
    } catch (error) {
      if (_disposed) return;
      // Keep showing the last good data on a failed background refresh.
      if (silent && state.value.data != null) return;
      state.value = ParentOverviewState.failed(
        ParentOverviewService.errorMessage(error),
      );
    }
  }

  void dispose() {
    _disposed = true;
    _timer?.cancel();
    state.dispose();
  }
}

/// Loading / ready / failed state of the overview.
class ParentOverviewState {
  const ParentOverviewState._({this.data, this.error, this.loading = false});

  const ParentOverviewState.loading() : this._(loading: true);
  const ParentOverviewState.ready(ParentOverview data) : this._(data: data);
  const ParentOverviewState.failed(String error) : this._(error: error);

  final ParentOverview? data;
  final String? error;
  final bool loading;
}
