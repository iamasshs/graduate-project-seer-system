import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../services/admin_trip_service.dart';
import '../trip_labels.dart';

/// Admin actions for one trip. Every action goes through a Cloud Function;
/// the backend decides and records audit logs. There is intentionally no
/// way to force-complete a trip.
class TripAdminActions extends StatefulWidget {
  const TripAdminActions({
    super.key,
    required this.tripId,
    required this.status,
    required this.phase,
  });

  final String tripId;
  final String status;
  final String? phase;

  @override
  State<TripAdminActions> createState() => _TripAdminActionsState();
}

class _TripAdminActionsState extends State<TripAdminActions> {
  static const _phases = ['boarding', 'on_route', 'delayed', 'arrived'];

  bool _isBusy = false;

  @override
  Widget build(BuildContext context) {
    final status = widget.status;

    if (status == 'completed' || status == 'cancelled') {
      return Text(
        status == 'completed'
            ? 'اكتملت الرحلة. لا توجد إجراءات متاحة.'
            : 'أُلغيت الرحلة. لا توجد إجراءات متاحة.',
        style: const TextStyle(color: AuthColors.secondary),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (status == 'not_started') ...[
              _actionButton(
                label: 'بدء الرحلة',
                icon: Icons.play_arrow_rounded,
                color: AuthColors.blue,
                onPressed: _startTrip,
              ),
              _actionButton(
                label: 'إلغاء الرحلة',
                icon: Icons.cancel_outlined,
                color: AuthColors.error,
                outlined: true,
                onPressed: _cancelTrip,
              ),
            ],
            if (status == 'active') ...[
              _actionButton(
                label: 'تأكيد خلو الحافلة وإكمال الرحلة',
                icon: Icons.verified_outlined,
                color: AuthColors.green,
                onPressed: _completeTrip,
              ),
              _actionButton(
                label: 'تغيير مرحلة الرحلة',
                icon: Icons.swap_horiz,
                color: AuthColors.blue,
                outlined: true,
                onPressed: _changePhase,
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),
        const Text(
          'إجراءات الإدارة تُسجَّل في سجل التدقيق. لا يمكن إكمال الرحلة '
          'إلا إذا تساوى عدد الصاعدين والنازلين.',
          style: TextStyle(
            color: AuthColors.secondary,
            fontSize: 12,
            height: 1.6,
          ),
        ),
      ],
    );
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required Color color,
    required Future<void> Function() onPressed,
    bool outlined = false,
  }) {
    final child = _isBusy
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: outlined ? color : Colors.white,
            ),
          )
        : Icon(icon, size: 20);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );
    const padding = EdgeInsets.symmetric(horizontal: 16, vertical: 12);

    if (outlined) {
      return OutlinedButton.icon(
        onPressed: _isBusy ? null : onPressed,
        icon: child,
        label: Text(label),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color),
          padding: padding,
          shape: shape,
        ),
      );
    }

    return FilledButton.icon(
      onPressed: _isBusy ? null : onPressed,
      icon: child,
      label: Text(label),
      style: FilledButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: padding,
        shape: shape,
      ),
    );
  }

  // -------------------------------------------------------------------------
  // Actions
  // -------------------------------------------------------------------------

  Future<void> _startTrip() async {
    final confirmed = await _confirm(
      title: 'بدء الرحلة',
      message:
          'هل تريد بدء هذه الرحلة من لوحة الإدارة؟ '
          'في التشغيل الطبيعي يبدأ السائق الرحلة من تطبيقه، '
          'وسيُسجَّل هذا الإجراء في سجل التدقيق.',
      confirmLabel: 'بدء الرحلة',
    );
    if (!confirmed) return;

    await _run(
      () => AdminTripService.startTrip(widget.tripId),
      successMessage: 'تم بدء الرحلة بنجاح',
    );
  }

  Future<void> _cancelTrip() async {
    final reason = await _askReason(
      title: 'إلغاء الرحلة',
      hint: 'سبب الإلغاء (مثال: تعطل الحافلة)',
      confirmLabel: 'إلغاء الرحلة',
      confirmColor: AuthColors.error,
    );
    if (reason == null) return;

    await _run(
      () => AdminTripService.cancelTrip(tripId: widget.tripId, reason: reason),
      successMessage: 'تم إلغاء الرحلة',
    );
  }

  Future<void> _changePhase() async {
    final result = await showDialog<({String phase, String reason})>(
      context: context,
      builder: (_) => _PhaseDialog(currentPhase: widget.phase, phases: _phases),
    );
    if (result == null) return;

    await _run(
      () => AdminTripService.updateTripPhase(
        tripId: widget.tripId,
        phase: result.phase,
        reason: result.reason,
      ),
      successMessage: 'تم تغيير مرحلة الرحلة',
    );
  }

  Future<void> _completeTrip() async {
    final confirmed = await _confirm(
      title: 'تأكيد خلو الحافلة',
      message:
          'هل تؤكد أن الحافلة أصبحت خالية؟ سيتحقق النظام من تساوي '
          'عدد الصاعدين والنازلين قبل إكمال الرحلة.',
      confirmLabel: 'تأكيد',
    );
    if (!confirmed || !mounted) return;

    setState(() => _isBusy = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      final result = await AdminTripService.completeTrip(widget.tripId);
      if (!mounted) return;

      if (result.completed) {
        _showSnack(messenger, 'تم إكمال الرحلة بنجاح', AuthColors.green);
      } else {
        await showDialog<void>(
          context: context,
          builder: (_) => _SafetyBlockedDialog(
            boarded: result.boarded,
            alighted: result.alighted,
            onboard: result.onboard,
            studentCount: result.studentIds.length,
          ),
        );
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        _showSnack(messenger, _errorMessage(error), AuthColors.error);
      }
    } catch (_) {
      if (mounted) {
        _showSnack(messenger, 'حدث خطأ غير متوقع', AuthColors.error);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  // -------------------------------------------------------------------------
  // Helpers
  // -------------------------------------------------------------------------

  Future<void> _run(
    Future<void> Function() action, {
    required String successMessage,
  }) async {
    if (!mounted) return;
    setState(() => _isBusy = true);
    final messenger = ScaffoldMessenger.of(context);

    try {
      await action();
      if (mounted) {
        _showSnack(messenger, successMessage, AuthColors.green);
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        _showSnack(messenger, _errorMessage(error), AuthColors.error);
      }
    } catch (_) {
      if (mounted) {
        _showSnack(messenger, 'حدث خطأ غير متوقع', AuthColors.error);
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String _errorMessage(FirebaseFunctionsException error) {
    final message = error.message ?? '';

    if (message.contains('scheduled day')) {
      return 'لا يمكن بدء الرحلة إلا في يومها المجدول';
    }
    if (message.contains('already has an active trip')) {
      return 'توجد رحلة نشطة أخرى لهذه الحافلة';
    }
    if (message.contains('driver changed')) {
      return 'تغيّر سائق الحافلة بعد إنشاء الرحلة. أنشئ رحلة جديدة';
    }

    return switch (error.code) {
      'permission-denied' => 'ليست لديك صلاحية لهذا الإجراء',
      'unauthenticated' => 'يرجى تسجيل الدخول مرة أخرى',
      'not-found' => 'الرحلة غير موجودة',
      'invalid-argument' => 'يرجى التحقق من البيانات المدخلة',
      'failed-precondition' => 'لا يمكن تنفيذ هذا الإجراء بحالة الرحلة الحالية',
      _ => 'تعذر تنفيذ الإجراء. حاول مرة أخرى',
    };
  }

  void _showSnack(
    ScaffoldMessengerState messenger,
    String message,
    Color color,
  ) {
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: color,
        content: Text(message, style: const TextStyle(color: Colors.white)),
      ),
    );
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          title: Text(
            title,
            style: const TextStyle(
              color: AuthColors.ink,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            message,
            style: const TextStyle(color: AuthColors.secondary, height: 1.6),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: FilledButton.styleFrom(backgroundColor: AuthColors.blue),
              child: Text(confirmLabel),
            ),
          ],
        ),
      ),
    );
    return result == true;
  }

  Future<String?> _askReason({
    required String title,
    required String hint,
    required String confirmLabel,
    required Color confirmColor,
  }) {
    return showDialog<String>(
      context: context,
      builder: (_) => _ReasonDialog(
        title: title,
        hint: hint,
        confirmLabel: confirmLabel,
        confirmColor: confirmColor,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Dialogs
// ---------------------------------------------------------------------------

String? _validateReason(String? value) {
  final text = value?.trim() ?? '';
  if (text.length < 3) return 'اكتب سبباً واضحاً (3 أحرف على الأقل)';
  if (text.length > 300) return 'السبب طويل جداً (300 حرف كحد أقصى)';
  return null;
}

InputDecoration _reasonDecoration(String hint) {
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: AuthColors.secondary),
    filled: true,
    fillColor: AuthColors.page,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: AuthColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: AuthColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: AuthColors.blue, width: 1.5),
    ),
  );
}

class _ReasonDialog extends StatefulWidget {
  const _ReasonDialog({
    required this.title,
    required this.hint,
    required this.confirmLabel,
    required this.confirmColor,
  });

  final String title;
  final String hint;
  final String confirmLabel;
  final Color confirmColor;

  @override
  State<_ReasonDialog> createState() => _ReasonDialogState();
}

class _ReasonDialogState extends State<_ReasonDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(
          widget.title,
          style: const TextStyle(
            color: AuthColors.ink,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: SizedBox(
          width: 420,
          child: Form(
            key: _formKey,
            child: TextFormField(
              controller: _controller,
              maxLines: 3,
              maxLength: 300,
              decoration: _reasonDecoration(widget.hint),
              validator: _validateReason,
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () {
              if (_formKey.currentState?.validate() ?? false) {
                Navigator.pop(context, _controller.text.trim());
              }
            },
            style: FilledButton.styleFrom(backgroundColor: widget.confirmColor),
            child: Text(widget.confirmLabel),
          ),
        ],
      ),
    );
  }
}

class _PhaseDialog extends StatefulWidget {
  const _PhaseDialog({required this.currentPhase, required this.phases});

  final String? currentPhase;
  final List<String> phases;

  @override
  State<_PhaseDialog> createState() => _PhaseDialogState();
}

class _PhaseDialogState extends State<_PhaseDialog> {
  final _formKey = GlobalKey<FormState>();
  final _controller = TextEditingController();
  String? _phase;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final options = widget.phases
        .where((phase) => phase != widget.currentPhase)
        .toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Text(
          'تغيير مرحلة الرحلة',
          style: TextStyle(color: AuthColors.ink, fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: 420,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'المرحلة الحالية: '
                  '${tripStatusStyle('active', widget.currentPhase).label}',
                  style: const TextStyle(color: AuthColors.secondary),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _phase,
                  decoration: _reasonDecoration('المرحلة الجديدة'),
                  dropdownColor: Colors.white,
                  items: [
                    for (final phase in options)
                      DropdownMenuItem<String>(
                        value: phase,
                        child: Text(tripStatusStyle('active', phase).label),
                      ),
                  ],
                  validator: (value) =>
                      value == null ? 'اختر المرحلة الجديدة' : null,
                  onChanged: (value) => setState(() => _phase = value),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _controller,
                  maxLines: 2,
                  maxLength: 300,
                  decoration: _reasonDecoration('سبب التغيير الإداري'),
                  validator: _validateReason,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('رجوع'),
          ),
          FilledButton(
            onPressed: () {
              final phase = _phase;
              if ((_formKey.currentState?.validate() ?? false) &&
                  phase != null) {
                Navigator.pop(context, (
                  phase: phase,
                  reason: _controller.text.trim(),
                ));
              }
            },
            style: FilledButton.styleFrom(backgroundColor: AuthColors.blue),
            child: const Text('تغيير المرحلة'),
          ),
        ],
      ),
    );
  }
}

class _SafetyBlockedDialog extends StatelessWidget {
  const _SafetyBlockedDialog({
    required this.boarded,
    required this.alighted,
    required this.onboard,
    required this.studentCount,
  });

  final int boarded;
  final int alighted;
  final int onboard;
  final int studentCount;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AuthColors.error),
            SizedBox(width: 8),
            Text(
              'تنبيه سلامة',
              style: TextStyle(
                color: AuthColors.error,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'لا يمكن إكمال الرحلة: يوجد اختلاف في عدد الطلاب.',
              style: TextStyle(color: AuthColors.ink, height: 1.6),
            ),
            const SizedBox(height: 12),
            Text(
              'عدد الصعود: $boarded\n'
              'عدد النزول: $alighted\n'
              'الفرق: ${boarded - alighted}\n'
              'داخل الحافلة: $onboard',
              style: const TextStyle(color: AuthColors.ink, height: 1.7),
            ),
            if (studentCount > 0) ...[
              const SizedBox(height: 8),
              Text(
                'عدد الطلاب المسجلين داخل الحافلة: $studentCount '
                '(يظهرون في قائمة الطلاب بحالة "داخل الحافلة").',
                style: const TextStyle(color: AuthColors.secondary),
              ),
            ],
            const SizedBox(height: 8),
            const Text(
              'تم إنشاء تنبيه سلامة. تبقى الرحلة نشطة حتى يُسجَّل نزول '
              'جميع الطلاب.',
              style: TextStyle(color: AuthColors.secondary, fontSize: 13),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(context),
            style: FilledButton.styleFrom(backgroundColor: AuthColors.blue),
            child: const Text('حسناً'),
          ),
        ],
      ),
    );
  }
}
