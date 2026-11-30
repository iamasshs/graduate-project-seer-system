import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../trip_management/trip_labels.dart';
import 'seer_ai_service.dart';

/// SEER AI (Admin): assistive chat over an anonymised summary of the last
/// 7 days. It cannot take actions or change data, and never decides safety.
class AdminSeerAiScreen extends StatefulWidget {
  const AdminSeerAiScreen({super.key});

  @override
  State<AdminSeerAiScreen> createState() => _AdminSeerAiScreenState();
}

class _AdminSeerAiScreenState extends State<AdminSeerAiScreen> {
  static const _suggestions = [
    'لخّص حالة النقل خلال هذا الأسبوع',
    'لخّص تنبيهات السلامة وحالة معالجتها',
    'أي الحافلات فيها مشاكل تحتاج متابعة؟',
    'ما حالة أجهزة الحافلات الآن؟',
    'اكتب مسودة تقرير حادثة لاختلاف عدد الطلاب',
  ];

  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final List<SeerAiTurn> _turns = [];
  bool _isSending = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send([String? preset]) async {
    final message = (preset ?? _controller.text).trim();
    if (message.isEmpty || _isSending) return;

    if (message.length > 1000) {
      setState(() => _error = 'السؤال طويل جدًا (1000 حرف كحد أقصى).');
      return;
    }

    final history = List<SeerAiTurn>.of(_turns);
    setState(() {
      _turns.add(SeerAiTurn(fromUser: true, text: message));
      _controller.clear();
      _isSending = true;
      _error = null;
    });
    _scrollToEnd();

    try {
      final answer = await SeerAiService.ask(
        message: message,
        history: history,
      );
      if (!mounted) return;
      setState(() => _turns.add(SeerAiTurn(fromUser: false, text: answer)));
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = switch (error.code) {
          'permission-denied' => 'ليست لديك صلاحية استخدام SEER AI.',
          'unauthenticated' => 'يرجى تسجيل الدخول مرة أخرى.',
          'invalid-argument' => 'يرجى كتابة سؤال واضح (حتى 1000 حرف).',
          'deadline-exceeded' => 'استغرق الرد وقتًا طويلًا. حاول مرة أخرى.',
          _ => 'SEER AI غير متاح حاليًا. حاول مرة أخرى لاحقًا.',
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'حدث خطأ غير متوقع. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _isSending = false);
      _scrollToEnd();
    }
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: AuthColors.page,
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'SEER AI',
              style: TextStyle(
                color: AuthColors.ink,
                fontSize: 26,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'مساعد ذكي يلخّص بيانات النظام ويجيب عن أسئلتك',
              style: TextStyle(color: AuthColors.secondary, fontSize: 14),
            ),
            const SizedBox(height: 16),
            _buildNotice(),
            const SizedBox(height: 16),
            Expanded(child: _buildChat()),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: AuthColors.error)),
            ],
            const SizedBox(height: 12),
            _buildInput(),
          ],
        ),
      ),
    );
  }

  Widget _buildNotice() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: TripColors.blueBackground,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline, color: AuthColors.blue),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'SEER AI مساعد فقط: يقرأ ملخصًا مجمّعًا لآخر 7 أيام دون أسماء '
              'الطلاب أو أرقام الجوالات أو المواقع أو معرّفات الأساور. '
              'لا يستطيع تنفيذ أي إجراء أو تعديل أي بيانات، ولا يقرر سلامة '
              'الرحلات؛ قاعدة «صعد = نزل» يطبقها النظام دائمًا.',
              style: TextStyle(
                color: AuthColors.ink,
                fontSize: 13,
                height: 1.6,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChat() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AuthColors.border),
      ),
      child: _turns.isEmpty && !_isSending
          ? _buildEmptyChat()
          : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.all(16),
              itemCount: _turns.length + (_isSending ? 1 : 0),
              itemBuilder: (context, index) {
                if (index == _turns.length) return const _TypingBubble();
                return _MessageBubble(turn: _turns[index]);
              },
            ),
    );
  }

  Widget _buildEmptyChat() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.auto_awesome, size: 44, color: AuthColors.blue),
            const SizedBox(height: 12),
            const Text(
              'اسأل SEER AI عن الرحلات والتنبيهات والأجهزة',
              style: TextStyle(
                color: AuthColors.ink,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final suggestion in _suggestions)
                  ActionChip(
                    label: Text(suggestion),
                    onPressed: () => _send(suggestion),
                    backgroundColor: AuthColors.page,
                    side: const BorderSide(color: AuthColors.border),
                    labelStyle: const TextStyle(color: AuthColors.blue),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInput() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _controller,
            enabled: !_isSending,
            minLines: 1,
            maxLines: 4,
            maxLength: 1000,
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _send(),
            decoration: InputDecoration(
              hintText: 'اكتب سؤالك هنا...',
              hintStyle: const TextStyle(color: AuthColors.secondary),
              counterText: '',
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 14,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AuthColors.border),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AuthColors.border),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: AuthColors.blue),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        FilledButton.icon(
          onPressed: _isSending ? null : () => _send(),
          icon: const Icon(Icons.send_rounded, size: 18),
          label: const Text('إرسال'),
          style: FilledButton.styleFrom(
            backgroundColor: AuthColors.blue,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
      ],
    );
  }
}

class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.turn});

  final SeerAiTurn turn;

  @override
  Widget build(BuildContext context) {
    final fromUser = turn.fromUser;

    return Align(
      alignment: fromUser
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: fromUser ? AuthColors.blue : AuthColors.page,
            borderRadius: BorderRadius.circular(14),
            border: fromUser ? null : Border.all(color: AuthColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!fromUser)
                const Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.auto_awesome,
                        size: 16,
                        color: AuthColors.blue,
                      ),
                      SizedBox(width: 6),
                      Text(
                        'SEER AI',
                        style: TextStyle(
                          color: AuthColors.blue,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              SelectableText(
                turn.text,
                style: TextStyle(
                  color: fromUser ? Colors.white : AuthColors.ink,
                  height: 1.7,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: AuthColors.page,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AuthColors.border),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AuthColors.blue,
              ),
            ),
            SizedBox(width: 10),
            Text(
              'SEER AI يحلل البيانات...',
              style: TextStyle(color: AuthColors.secondary),
            ),
          ],
        ),
      ),
    );
  }
}
