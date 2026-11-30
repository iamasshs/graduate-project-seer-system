import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'parent_overview_service.dart';

/// One in-app notification written by the backend.
class ParentNotification {
  const ParentNotification({
    required this.id,
    required this.studentId,
    required this.title,
    required this.body,
    required this.type,
    required this.category,
    required this.read,
    this.occurredAt,
  });

  final String id;
  final String studentId;
  final String title;
  final String body;
  final String type;

  /// boarding | alighting | tripUpdates
  final String category;
  final bool read;
  final DateTime? occurredAt;

  factory ParentNotification.fromDoc(
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final data = doc.data();
    final occurred = data['occurredAt'] ?? data['createdAt'];
    return ParentNotification(
      id: doc.id,
      studentId: (data['studentId'] ?? '').toString(),
      title: (data['title'] ?? '').toString(),
      body: (data['body'] ?? '').toString(),
      type: (data['type'] ?? '').toString(),
      category: (data['category'] ?? '').toString(),
      read: data['read'] == true,
      occurredAt: occurred is Timestamp ? occurred.toDate() : null,
    );
  }
}

/// Live notifications of the signed-in parent, merged across children.
///
/// Rules allow a parent to read only items about their own children, so
/// the feed runs one equality query per child (studentId == child) and
/// merges them. Sorted newest first on the device (no composite index).
class ParentNotificationsFeed {
  ParentNotificationsFeed(this._overview) {
    _overview.state.addListener(_onOverview);
    _onOverview();
  }

  final ParentOverviewController _overview;
  final Map<String, StreamSubscription> _subscriptions = {};
  final Map<String, List<ParentNotification>> _byChild = {};
  bool _disposed = false;

  final ValueNotifier<List<ParentNotification>> items = ValueNotifier(const []);
  final ValueNotifier<String?> error = ValueNotifier(null);

  int get unreadCount => items.value.where((item) => !item.read).length;

  void _onOverview() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    final data = _overview.state.value.data;
    if (uid == null || data == null || _disposed) return;

    final childIds = {for (final child in data.children) child.studentId};

    // Stop listening to children no longer linked.
    for (final id in _subscriptions.keys.toList()) {
      if (!childIds.contains(id)) {
        _subscriptions.remove(id)?.cancel();
        _byChild.remove(id);
      }
    }

    // Start listening to new children.
    for (final id in childIds) {
      if (_subscriptions.containsKey(id)) continue;
      _subscriptions[id] = FirebaseFirestore.instance
          .collection('parentNotifications')
          .doc(uid)
          .collection('items')
          .where('studentId', isEqualTo: id)
          .snapshots()
          .listen(
            (snapshot) {
              _byChild[id] = snapshot.docs
                  .map(ParentNotification.fromDoc)
                  .toList();
              error.value = null;
              _publish();
            },
            onError: (Object _) {
              error.value = 'تعذر تحميل الإشعارات.';
            },
          );
    }
    _publish();
  }

  void _publish() {
    if (_disposed) return;
    final all = [for (final list in _byChild.values) ...list];
    all.sort((a, b) {
      final first = a.occurredAt?.millisecondsSinceEpoch ?? 0;
      final second = b.occurredAt?.millisecondsSinceEpoch ?? 0;
      return second.compareTo(first);
    });
    items.value = all;
  }

  void dispose() {
    _disposed = true;
    _overview.state.removeListener(_onOverview);
    for (final subscription in _subscriptions.values) {
      subscription.cancel();
    }
    items.dispose();
    error.dispose();
  }
}

/// Marks notifications as read through the backend (the app never writes
/// notification documents itself).
class ParentNotificationsService {
  ParentNotificationsService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static Future<void> markRead(List<String> ids) async {
    if (ids.isEmpty) return;
    await _functions
        .httpsCallable('markParentNotificationsRead')
        .call<Map<String, dynamic>>({'ids': ids});
  }

  static Future<void> markAllRead() async {
    await _functions
        .httpsCallable('markParentNotificationsRead')
        .call<Map<String, dynamic>>({'all': true});
  }
}
