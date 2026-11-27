import 'package:cloud_functions/cloud_functions.dart';

/// One chat turn sent back to the backend as short context.
class DriverAiTurn {
  const DriverAiTurn({required this.fromUser, required this.text});

  final bool fromUser;
  final String text;

  Map<String, String> toJson() => {
    'role': fromUser ? 'user' : 'assistant',
    'text': text,
  };
}

/// Calls the seerDriverAi Cloud Function. The OpenAI key never reaches the
/// app, and the backend sends no student, trip or location data to the AI.
class DriverAiService {
  DriverAiService._();

  static final FirebaseFunctions _functions = FirebaseFunctions.instanceFor(
    region: 'us-central1',
  );

  static const int maxMessageLength = 500;

  static Future<String> ask({
    required String message,
    required List<DriverAiTurn> history,
  }) async {
    final callable = _functions.httpsCallable(
      'seerDriverAi',
      options: HttpsCallableOptions(timeout: const Duration(seconds: 70)),
    );

    final recent = history.length > 6
        ? history.sublist(history.length - 6)
        : history;

    final result = await callable.call<Map<String, dynamic>>({
      'message': message,
      'history': [for (final turn in recent) turn.toJson()],
    });

    final answer = result.data['answer'];
    if (result.data['success'] != true || answer is! String) {
      throw Exception('تعذر الحصول على رد من SEER AI.');
    }
    return answer;
  }

  /// Arabic message for a failed request. Raw errors are never shown.
  static String errorMessage(Object error) {
    if (error is FirebaseFunctionsException) {
      switch (error.code) {
        case 'permission-denied':
          return 'هذا المساعد متاح لحسابات السائقين فقط.';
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
