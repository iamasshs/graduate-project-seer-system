import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../../driver/widgets/driver_ui.dart';
import '../services/parent_ai_service.dart';
import '../services/parent_overview_service.dart';

/// SEER AI for parents: answers questions about the parent's own children's
/// transport today and about using the app. Children are pseudonymised for
/// the AI; real names are shown on the device only. No actions, no safety
/// decisions.
class ParentSeerAiTab extends StatefulWidget {
  const ParentSeerAiTab({super.key, required this.controller});

  final ParentOverviewController controller;

  @override
  State<ParentSeerAiTab> createState() => _ParentSeerAiTabState();
}

class _ChatEntry {
  const _ChatEntry({required this.turn, this.labels = const {}});

  final ParentAiTurn turn;
  final Map<String, String> labels;
}

class _ParentSeerAiTabState extends State<ParentSeerAiTab> {
  static const List<String> _suggestions = [
    'هل صعد أبنائي الحافلة اليوم؟',
    'أين وصلت رحلة اليوم؟',
    'كيف أسجّل غياب ابني؟',
    'كيف أتتبع الحافلة على الخريطة؟',
    'كيف أوقف إشعارات معيّنة؟',
  ];

  final TextEditingController _controller = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final List<_ChatEntry> _entries = [];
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

    final history = [for (final entry in _entries) entry.turn];
    setState(() {
      _entries.add(
        _ChatEntry(turn: ParentAiTurn(fromUser: true, text: message)),
      );
      _loading = true;
      _error = null;
      _controller.clear();
    });
    _scrollToEnd();

    try {
      final result = await ParentAiService.ask(
        message: message,
        history: history,
      );
      if (!mounted) return;
      setState(() {
        _entries.add(
          _ChatEntry(
            turn: ParentAiTurn(fromUser: false, text: result.answer),
            labels: result.labels,
          ),
        );
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = ParentAiService.errorMessage(error));
    } finally {
      if (mounted) setState(() => _loading = false);
      _scrollToEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ParentOverviewState>(
      valueListenable: widget.controller.state,
      builder: (context, state, _) {
        final namesById = {
          for (final child in state.data?.children ?? const <ParentChild>[])
            child.studentId: child.displayName,
        };
        return Column(
          children: [
            Expanded(child: _buildChat(namesById)),
            _buildInput(),
          ],
        );
      },
    );
  }

  Widget _buildChat(Map<String, String> namesById) {
    return ListView(
      controller: _scrollController,
      padding: const EdgeInsets.all(20),
      children: [
        const DriverSectionTitle(
          title: 'SEER AI',
          subtitle: 'مساعد يجيب عن نقل أبنائك واستخدام التطبيق',
        ),
        const SizedBox(height: 14),
        const DriverCard(
          background: TripColors.blueBackground,
          padding: EdgeInsets.all(14),
          child: DriverMessageView(
            icon: Icons.privacy_tip_outlined,
            color: AuthColors.blue,
            message:
                'SEER AI لا يستلم أسماء أبنائك ولا أي أرقام أو مواقع؛ '
                'يرى ملخصاً مجهّلاً لحالة النقل اليوم فقط. لا ينفّذ أي إجراء '
                'ولا يقرر السلامة.',
          ),
        ),
        const SizedBox(height: 16),
        if (_entries.isEmpty) ...[
          const Text(
            'أسئلة مقترحة:',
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
        for (final entry in _entries)
          _Bubble(
            fromUser: entry.turn.fromUser,
            text: entry.turn.fromUser
                ? entry.turn.text
                : ParentAiService.withNames(
                    entry.turn.text,
                    entry.labels,
                    namesById,
                  ),
          ),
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
                  style: TextStyle(color: AuthColors.secondary, fontSize: 14),
                ),
              ],
            ),
          ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          DriverErrorView(message: _error!),
        ],
      ],
    );
  }

  Widget _buildInput() {
    return Container(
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
              maxLength: ParentAiService.maxMessageLength,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              style: const TextStyle(color: AuthColors.ink, fontSize: 15),
              decoration: InputDecoration(
                hintText: 'اكتب سؤالك عن نقل أبنائك...',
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
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.fromUser, required this.text});

  final bool fromUser;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Align(
      // In RTL, start = right (parent), end = left (SEER AI).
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
          text,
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
