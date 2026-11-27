import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../services/driver_ai_service.dart';
import '../widgets/driver_ui.dart';

/// SEER AI for drivers: answers questions about using the SEER app only.
/// It has no access to live trip or student data and cannot take actions.
class DriverSeerAiTab extends StatefulWidget {
  const DriverSeerAiTab({super.key});

  @override
  State<DriverSeerAiTab> createState() => _DriverSeerAiTabState();
}

class _DriverSeerAiTabState extends State<DriverSeerAiTab> {
  static const List<String> _suggestions = [
    'كيف أبدأ الرحلة؟',
    'ماذا يعني أن عدد الصعود لا يساوي عدد النزول؟',
    'ماذا أفعل إذا ظهر تنبيه سلامة؟',
    'كيف أعرف الطلاب الغائبين؟',
    'كيف يعمل سوار RFID؟',
  ];

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<DriverAiTurn> _turns = [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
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

  Future<void> _send([String? preset]) async {
    final message = (preset ?? _controller.text).trim();
    if (message.isEmpty || _loading) return;

    final history = List<DriverAiTurn>.of(_turns);
    setState(() {
      _turns.add(DriverAiTurn(fromUser: true, text: message));
      _loading = true;
      _error = null;
      _controller.clear();
    });
    _scrollToEnd();

    try {
      final answer = await DriverAiService.ask(
        message: message,
        history: history,
      );
      if (!mounted) return;
      setState(() => _turns.add(DriverAiTurn(fromUser: false, text: answer)));
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = DriverAiService.errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
      _scrollToEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            controller: _scrollController,
            padding: const EdgeInsets.all(20),
            children: [
              const DriverSectionTitle(
                title: 'SEER AI',
                subtitle: 'مساعد لشرح استخدام تطبيق سير',
              ),
              const SizedBox(height: 14),
              const DriverCard(
                background: TripColors.blueBackground,
                padding: EdgeInsets.all(14),
                child: DriverMessageView(
                  icon: Icons.info_outline,
                  color: AuthColors.blue,
                  message:
                      'SEER AI يشرح طريقة استخدام النظام فقط. لا يرى '
                      'بيانات الطلاب أو الرحلة، ولا ينفّذ أي إجراء، ولا يقرر '
                      'السلامة. لا تستخدمه أثناء القيادة.',
                ),
              ),
              const SizedBox(height: 16),
              if (_turns.isEmpty) ...[
                const Text(
                  'أسئلة شائعة:',
                  style: TextStyle(
                    color: AuthColors.secondary,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final suggestion in _suggestions)
                      ActionChip(
                        label: Text(
                          suggestion,
                          style: const TextStyle(
                            color: AuthColors.blue,
                            fontSize: 13,
                          ),
                        ),
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AuthColors.border),
                        onPressed: _loading ? null : () => _send(suggestion),
                      ),
                  ],
                ),
              ],
              for (final turn in _turns) _Bubble(turn: turn),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: AuthColors.blue,
                        ),
                      ),
                      SizedBox(width: 10),
                      Text(
                        'SEER AI يكتب الرد...',
                        style: TextStyle(
                          color: AuthColors.secondary,
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                DriverErrorView(message: _error!),
              ],
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: AuthColors.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  enabled: !_loading,
                  maxLength: DriverAiService.maxMessageLength,
                  minLines: 1,
                  maxLines: 3,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  style: const TextStyle(color: AuthColors.ink, fontSize: 15),
                  decoration: InputDecoration(
                    hintText: 'اكتب سؤالك عن تطبيق سير...',
                    hintStyle: const TextStyle(color: AuthColors.secondary),
                    counterText: '',
                    filled: true,
                    fillColor: AuthColors.page,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AuthColors.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AuthColors.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _loading ? null : () => _send(),
                style: IconButton.styleFrom(
                  backgroundColor: AuthColors.blue,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.send_rounded),
                tooltip: 'إرسال',
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.turn});

  final DriverAiTurn turn;

  @override
  Widget build(BuildContext context) {
    final fromUser = turn.fromUser;
    return Align(
      // In RTL, start = right (driver), end = left (SEER AI).
      alignment: fromUser
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 320),
        decoration: BoxDecoration(
          color: fromUser ? AuthColors.blue : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: fromUser ? null : Border.all(color: AuthColors.border),
        ),
        child: SelectableText(
          turn.text,
          style: TextStyle(
            color: fromUser ? Colors.white : AuthColors.ink,
            fontSize: 15,
            height: 1.6,
          ),
        ),
      ),
    );
  }
}
