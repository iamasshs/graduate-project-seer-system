import 'package:cloud_functions/cloud_functions.dart';

/// One chat turn sent back to the backend as short context.
class ParentAiTurn {
  const ParentAiTurn({required this.fromUser, required this.text});

  final bool fromUser;

  /// Text as sent/received (with "الطالب N" labels, never real names).
  final String text;

  Map<String, String> toJson() => {
    'role': fromUser ? 'user' : 'assistant',
    'text': text,
  };
}

/// Calls seerParentAi. The backend sends only a pseudonymised summary of
/// the parent's own children to the AI ("الطالب 1", "الطالب 2"); this
/// service returns the answer plus the label -> studentId map so the app
/// can show real names on the device only.
class ParentAiService {
  ParentAiService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static const int maxMessageLength = 500;

  static Future<({String answer, Map<String, String> labels})> ask({
    required String message,
    required List<ParentAiTurn> history,
  }) async {
    final callable = _functions.httpsCallable(
      'seerParentAi',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 70)),
    );

    final recent = history.length > 6
        ? history.sublist(history.length - 6)
        : history;

    final result = await callable.call<Map<String, dynamic>>({
      'message': message,
      'history': [for (final turn in recent) turn.toJson()],
    });

    final data = result.data;
    final answer = data['answer'];
    if (data['success'] != true || answer is! String) {
      throw Exception('تعذر الحصول على رد من SEER AI.');
    }

    final labels = <String, String>{};
    final rawLabels = data['labels'];
    if (rawLabels is List) {
      for (final item in rawLabels) {
        if (item is Map && item['label'] is String) {
          labels[item['label'] as String] = (item['studentId'] ?? '')
              .toString();
        }
      }
    }
    return (answer: answer, labels: labels);
  }

  /// Replaces "الطالب N" labels with the children's names (device only).
  static String withNames(
    String text,
    Map<String, String> labels,
    Map<String, String> namesById,
  ) {
    var result = text;
    final ordered = labels.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    for (final label in ordered) {
      final name = namesById[labels[label]];
      if (name != null && name.isNotEmpty) {
        result = result.replaceAll(label, name);
      }
    }
    return result;
  }

  /// Arabic message for a failed request. Raw errors are never shown.
  static String errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      switch (error.code) {
        case 'permission-denied':
          return 'هذا المساعد متاح لحسابات أولياء الأمور فقط.';
        case 'unauthenticated':
          return 'انتهت الجلسة. سجّل الدخول مجدداً.';
        case 'invalid-argument':
          return 'اكتب سؤالاً قصيراً (حتى $maxMessageLength حرف).';
        case 'deadline-exceeded':
          return 'استغرق الرد وقتاً طويلاً. حاول مجدداً.';
      }
    }
    return 'SEER AI غير متاح حالياً. حاول لاحقاً.';
  }
}
