import 'package:flutter/material.dart';

import '../../../../screens/auth/auth_ui.dart';
import '../../../admin_dashboard/trip_management/trip_labels.dart';
import '../../services/driver_trip_service.dart';
import '../../widgets/driver_ui.dart';

/// Driver trip controls. Shows only the actions that are valid for the
/// current trip state; every action is confirmed and sent to a Cloud
/// Function. The backend remains the authority for every rule.
class TripActionsPanel extends StatefulWidget {
  const TripActionsPanel({
    super.key,
    required this.tripId,
    required this.trip,
    required this.busNumber,
    required this.expected,
    required this.absent,
    required this.studentNames,
    this.guestNamesOnBus = const [],
  });

  final String tripId;
  final Map<String, dynamic> trip;
  final String busNumber;
  final int expected;
  final int absent;
  final Map<String, String> studentNames;

  /// First-time students still on the bus (no wristband).
  final List<String> guestNamesOnBus;

  @override
  State<TripActionsPanel> createState() => _TripActionsPanelState();
}

class _TripActionsPanelState extends State<TripActionsPanel> {
  bool _busy = false;

  int _count(String field) {
    final value = widget.trip[field];
    return value is int && value >= 0 ? value : 0;
  }

  void _showMessage(String message, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, textDirection: TextDirection.rtl),
        backgroundColor: error ? AuthColors.error : AuthColors.green,
      ),
    );
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      _showMessage(DriverTripService.errorMessage(error), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  // ---------------------------------------------------------------------
  // Start trip
  // ---------------------------------------------------------------------

  Future<void> _startTrip() async {
    final toRide = (widget.expected - widget.absent).clamp(0, 1 << 30);
    final confirmed = await showDriverConfirmDialog(
      context,
      title: 'بدء الرحلة',
      confirmLabel: 'بدء الرحلة',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('الحافلة: ${ltr(widget.busNumber)}'),
          const SizedBox(height: 6),
          Text('الطلاب المتوقعون: ${widget.expected}'),
          const SizedBox(height: 6),
          Text('الطلاب الغائبون: ${widget.absent}'),
          const SizedBox(height: 6),
          Text('الطلاب المتوقع ركوبهم: $toRide'),
          const SizedBox(height: 14),
          const Text(
            'هل أنت متأكد من بدء الرحلة؟',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
    if (!confirmed) return;

    await _run(() async {
      await DriverTripService.startTrip(widget.tripId);
      _showMessage('تم بدء الرحلة بنجاح.');
    });
  }

  // ---------------------------------------------------------------------
  // Phase change
  // ---------------------------------------------------------------------

  Future<void> _changePhase(String phase) async {
    final label = tripStatusStyle('active', phase).label;
    final confirmed = await showDriverConfirmDialog(
      context,
      title: 'تغيير حالة الرحلة',
      confirmLabel: 'تأكيد',
      content: Text('هل تريد تغيير حالة الرحلة إلى «$label»؟'),
    );
    if (!confirmed) return;

    await _run(() async {
      await DriverTripService.updatePhase(tripId: widget.tripId, phase: phase);
      _showMessage('تم تغيير حالة الرحلة إلى «$label».');
    });
  }

  // ---------------------------------------------------------------------
  // Confirm bus empty (complete trip)
  // ---------------------------------------------------------------------

  Future<void> _confirmBusEmpty() async {
    final boarded = _count('boardedCount');
    final alighted = _count('alightedCount');
    final onboard = _count('onboardCount');
    final balanced = boarded == alighted && onboard == 0;

    final confirmed = await showDriverConfirmDialog(
      context,
      title: 'تأكيد خلو الحافلة',
      confirmLabel: 'تأكيد',
      confirmColor: balanced ? AuthColors.green : AuthColors.error,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('الطلاب الذين صعدوا: $boarded'),
          const SizedBox(height: 6),
          Text('الطلاب الذين نزلوا: $alighted'),
          const SizedBox(height: 14),
          if (balanced)
            const Text(
              'هل أنت متأكد أن الحافلة أصبحت خالية؟',
              style: TextStyle(fontWeight: FontWeight.w700),
            )
          else
            const Text(
              'الأعداد غير متطابقة. سيرفض النظام إكمال الرحلة وسيتم إبلاغ '
              'الإدارة بتنبيه سلامة. تحقق من الطلاب داخل الحافلة.',
              style: TextStyle(
                color: AuthColors.error,
                fontWeight: FontWeight.w700,
                height: 1.5,
              ),
            ),
        ],
      ),
    );
    if (!confirmed) return;

    await _run(() async {
      final result = await DriverTripService.completeTrip(widget.tripId);
      if (result.completed) {
        _showMessage('تم تأكيد خلو الحافلة وإكمال الرحلة بنجاح.');
        return;
      }
      if (!mounted) return;
      await _showMismatchDialog(
        boarded: result.boarded,
        alighted: result.alighted,
        studentIds: result.studentIds,
      );
    });
  }

  Future<void> _showMismatchDialog({
    required int boarded,
    required int alighted,
    required List<String> studentIds,
  }) {
    final names = [
      ...studentIds.map((id) {
        final name = widget.studentNames[id] ?? '';
        return name.isEmpty ? 'طالب غير معروف' : name;
      }),
      for (final name in widget.guestNamesOnBus)
        '${name.isEmpty ? 'طالب' : name} (لأول مرة)',
    ];

    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: Colors.white,
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AuthColors.error),
              SizedBox(width: 8),
              Text('تنبيه سلامة', style: TextStyle(color: AuthColors.error)),
            ],
          ),
          content: DefaultTextStyle.merge(
            style: const TextStyle(color: AuthColors.ink, fontSize: 15),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('يوجد اختلاف في عدد الطلاب.'),
                const SizedBox(height: 10),
                Text('عدد الصعود: $boarded'),
                Text('عدد النزول: $alighted'),
                Text('الفرق: ${boarded - alighted}'),
                if (names.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  const Text(
                    'لم يتم تسجيل نزول:',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  for (final name in names) Text('• $name'),
                ],
                const SizedBox(height: 12),
                const Text(
                  'لا يمكن إكمال الرحلة حتى يتم تسجيل نزول جميع الطلاب. '
                  'تم إبلاغ الإدارة.',
                  style: TextStyle(color: AuthColors.secondary, height: 1.5),
                ),
              ],
            ),
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext),
              style: FilledButton.styleFrom(backgroundColor: AuthColors.error),
              child: const Text('فهمت'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // UI
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final status = widget.trip['status']?.toString();
    final phase = widget.trip['phase']?.toString();

    if (status == 'completed') {
      return const DriverCard(
        background: TripColors.greenBackground,
        child: DriverMessageView(
          icon: Icons.verified_outlined,
          color: AuthColors.green,
          message: 'اكتملت الرحلة. تم تأكيد خلو الحافلة.',
        ),
      );
    }

    if (status == 'cancelled') {
      return const DriverCard(
        child: DriverMessageView(
          icon: Icons.cancel_outlined,
          message: 'ألغت الإدارة هذه الرحلة.',
        ),
      );
    }

    if (status == 'not_started') {
      return _BigButton(
        label: 'بدء الرحلة',
        icon: Icons.play_arrow_rounded,
        color: AuthColors.blue,
        busy: _busy,
        onPressed: _startTrip,
      );
    }

    if (status != 'active') {
      return const SizedBox.shrink();
    }

    final nextPhases =
        DriverTripService.driverPhaseTransitions[phase] ?? const <String>[];

    return DriverCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const DriverCardTitle('حالة الرحلة'),
          const SizedBox(height: 10),
          TripBadge(style: tripStatusStyle(status, phase)),
          if (nextPhases.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'تغيير الحالة إلى:',
              style: TextStyle(color: AuthColors.secondary, fontSize: 14),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                for (var i = 0; i < nextPhases.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(
                    child: _PhaseButton(
                      phase: nextPhases[i],
                      enabled: !_busy,
                      onPressed: () => _changePhase(nextPhases[i]),
                    ),
                  ),
                ],
              ],
            ),
          ],
          if (phase == 'arrived') ...[
            const SizedBox(height: 16),
            _BigButton(
              label: 'تأكيد خلو الحافلة',
              icon: Icons.fact_check_outlined,
              color: AuthColors.green,
              busy: _busy,
              onPressed: _confirmBusEmpty,
            ),
          ] else ...[
            const SizedBox(height: 12),
            const Text(
              'يظهر زر «تأكيد خلو الحافلة» بعد تغيير الحالة إلى «وصلت».',
              style: TextStyle(color: AuthColors.secondary, fontSize: 13),
            ),
          ],
        ],
      ),
    );
  }
}

class _PhaseButton extends StatelessWidget {
  const _PhaseButton({
    required this.phase,
    required this.enabled,
    required this.onPressed,
  });

  final String phase;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final style = tripStatusStyle('active', phase);
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: enabled ? onPressed : null,
        icon: Icon(style.icon, color: style.foreground),
        label: Text(
          style.label,
          style: TextStyle(color: style.foreground, fontSize: 15),
        ),
        style: OutlinedButton.styleFrom(
          backgroundColor: style.background,
          side: BorderSide(color: style.foreground.withValues(alpha: 0.4)),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }
}

class _BigButton extends StatelessWidget {
  const _BigButton({
    required this.label,
    required this.icon,
    required this.color,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final Color color;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton.icon(
        onPressed: busy ? null : onPressed,
        icon: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Colors.white,
                ),
              )
            : Icon(icon),
        label: Text(label, style: const TextStyle(fontSize: 17)),
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          disabledBackgroundColor: color.withValues(alpha: 0.6),
          disabledForegroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}
