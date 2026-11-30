import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../trip_management/trip_labels.dart';
import '../trip_management/widgets/trip_details_dialog.dart';
import 'alert_service.dart';

/// Safety & Alerts page (Admin).
///
/// Reads `alerts` directly (ADMIN read rule). Handling an alert goes through
/// the handleAlert Cloud Function, which never changes the alert evidence.
class AdminAlertsScreen extends StatefulWidget {
  const AdminAlertsScreen({super.key});

  @override
  State<AdminAlertsScreen> createState() => _AdminAlertsScreenState();
}

class _AdminAlertsScreenState extends State<AdminAlertsScreen> {
  static const int _maxAlerts = 200;

  static const _statusFilters = <String, String>{
    'all': 'الكل',
    'open': 'مفتوح',
    'acknowledged': 'قيد المتابعة',
    'resolved': 'تمت المعالجة',
  };

  static const _severityFilters = <String, String>{
    'all': 'كل الدرجات',
    'critical': 'حرج',
    'high': 'مرتفع',
    'medium': 'متوسط',
  };

  String _statusFilter = 'open';
  String _severityFilter = 'all';
  final Set<String> _busyAlertIds = {};

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _alertsStream =
      FirebaseFirestore.instance
          .collection('alerts')
          .orderBy('createdAt', descending: true)
          .limit(_maxAlerts)
          .snapshots();

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _busesStream =
      FirebaseFirestore.instance.collection('buses').snapshots();

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: AuthColors.page,
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _busesStream,
          builder: (context, busesSnapshot) {
            final busNumbers = <String, String>{
              for (final bus in busesSnapshot.data?.docs ?? [])
                bus.id: bus.data()['busNumber']?.toString() ?? '',
            };

            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _alertsStream,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return const Center(
                    child: Text(
                      'تعذر تحميل التنبيهات',
                      style: TextStyle(color: AuthColors.error),
                    ),
                  );
                }
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                    child: CircularProgressIndicator(color: AuthColors.blue),
                  );
                }

                final alerts = snapshot.data?.docs ?? [];
                return _buildPage(alerts, busNumbers);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildPage(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> alerts,
    Map<String, String> busNumbers,
  ) {
    String statusOf(QueryDocumentSnapshot<Map<String, dynamic>> alert) =>
        alert.data()['status']?.toString() ?? 'open';

    final openCount = alerts.where((a) => statusOf(a) == 'open').length;
    final criticalOpen = alerts
        .where(
          (a) => statusOf(a) == 'open' && a.data()['severity'] == 'critical',
        )
        .length;
    final acknowledgedCount = alerts
        .where((a) => statusOf(a) == 'acknowledged')
        .length;
    final resolvedCount = alerts.where((a) => statusOf(a) == 'resolved').length;

    final filtered = alerts.where((alert) {
      if (_statusFilter != 'all' && statusOf(alert) != _statusFilter) {
        return false;
      }
      if (_severityFilter != 'all' &&
          alert.data()['severity'] != _severityFilter) {
        return false;
      }
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'السلامة والتنبيهات',
          style: TextStyle(
            color: AuthColors.ink,
            fontSize: 26,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'تنبيهات السلامة والأجهزة التي يولّدها النظام تلقائيًا',
          style: TextStyle(color: AuthColors.secondary, fontSize: 14),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            _summaryCard(
              icon: Icons.report_rounded,
              label: 'حرجة مفتوحة',
              value: criticalOpen,
              color: criticalOpen > 0 ? AuthColors.error : AuthColors.secondary,
            ),
            _summaryCard(
              icon: Icons.notifications_active_outlined,
              label: 'مفتوحة',
              value: openCount,
              color: openCount > 0 ? AuthColors.error : AuthColors.secondary,
            ),
            _summaryCard(
              icon: Icons.visibility_outlined,
              label: 'قيد المتابعة',
              value: acknowledgedCount,
              color: AuthColors.blue,
            ),
            _summaryCard(
              icon: Icons.check_circle_outline,
              label: 'تمت المعالجة',
              value: resolvedCount,
              color: AuthColors.green,
            ),
          ],
        ),
        const SizedBox(height: 20),
        _filterChips(
          filters: _statusFilters,
          selected: _statusFilter,
          onSelected: (value) => setState(() => _statusFilter = value),
        ),
        const SizedBox(height: 10),
        _filterChips(
          filters: _severityFilters,
          selected: _severityFilter,
          onSelected: (value) => setState(() => _severityFilter = value),
        ),
        const SizedBox(height: 20),
        if (alerts.isEmpty)
          _emptyState('لا توجد تنبيهات مسجلة.')
        else if (filtered.isEmpty)
          _emptyState('لا توجد تنبيهات تطابق التصفية الحالية.')
        else
          for (final alert in filtered) _buildAlertCard(alert, busNumbers),
        if (alerts.length >= _maxAlerts)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'يتم عرض أحدث 200 تنبيه فقط.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AuthColors.secondary, fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _buildAlertCard(
    QueryDocumentSnapshot<Map<String, dynamic>> alert,
    Map<String, String> busNumbers,
  ) {
    final data = alert.data();
    final status = data['status']?.toString() ?? 'open';
    final severity = data['severity']?.toString();
    final busId = data['busId']?.toString() ?? '';
    final tripId = data['tripId']?.toString() ?? '';
    final busNumber = busNumbers[busId] ?? '';
    final rawDetails = data['details'];
    final details = rawDetails is Map ? rawDetails : const <String, dynamic>{};
    final studentIds = data['studentIds'];
    final studentCount = studentIds is List ? studentIds.length : 0;
    final isBusy = _busyAlertIds.contains(alert.id);
    final isOpenCritical = status == 'open' && severity == 'critical';

    final infoLines = <String>[
      'الوقت: ${ltr(formatRiyadhTimestamp(data['createdAt']) ?? '—')}',
      if (busId.isNotEmpty)
        'الحافلة: ${busNumber.isEmpty ? ltr(busId) : busNumber}',
      if (data['school'] != null) 'المدرسة: ${data['school']}',
      if (data['deviceId'] != null)
        'الجهاز: ${ltr(data['deviceId'].toString())}',
      if (data['type'] == 'tally_mismatch')
        'صعد ${details['boarded'] ?? 0} · نزل ${details['alighted'] ?? 0}'
            ' · الفرق ${details['difference'] ?? 0}',
      if (details['uidMasked'] != null)
        'السوار: ${ltr(details['uidMasked'].toString())}',
      if (studentCount > 0) 'الطلاب المعنيون: $studentCount',
    ];

    final handlingLines = <String>[
      if (data['acknowledgedAt'] != null)
        'بدأت المتابعة: '
            '${ltr(formatRiyadhTimestamp(data['acknowledgedAt']) ?? '—')}',
      if (data['resolvedAt'] != null)
        'تمت المعالجة: '
            '${ltr(formatRiyadhTimestamp(data['resolvedAt']) ?? '—')}',
      if (data['resolutionNote'] != null)
        'ملاحظة المعالجة: ${data['resolutionNote']}',
    ];

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      color: Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isOpenCritical ? AuthColors.error : AuthColors.border,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  alertSeverityStyle(severity).icon,
                  color: alertSeverityStyle(severity).foreground,
                  size: 28,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    alertTypeLabel(data['type']?.toString()),
                    style: const TextStyle(
                      color: AuthColors.ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TripBadge(style: alertSeverityStyle(severity)),
                const SizedBox(width: 6),
                TripBadge(style: alertStatusStyle(status)),
              ],
            ),
            const SizedBox(height: 12),
            for (final line in infoLines) _line(line),
            if (handlingLines.isNotEmpty) ...[
              const Divider(height: 20, color: AuthColors.border),
              for (final line in handlingLines) _line(line),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (tripId.isNotEmpty)
                  OutlinedButton.icon(
                    onPressed: () =>
                        showTripDetailsDialog(context: context, tripId: tripId),
                    icon: const Icon(Icons.route_outlined, size: 18),
                    label: const Text('عرض الرحلة'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AuthColors.blue,
                      side: const BorderSide(color: AuthColors.border),
                    ),
                  ),
                if (status == 'open')
                  OutlinedButton.icon(
                    onPressed: isBusy
                        ? null
                        : () => _handle(alert.id, 'acknowledge'),
                    icon: const Icon(Icons.visibility_outlined, size: 18),
                    label: const Text('بدء المتابعة'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AuthColors.blue,
                      side: const BorderSide(color: AuthColors.blue),
                    ),
                  ),
                if (status == 'open' || status == 'acknowledged')
                  FilledButton.icon(
                    onPressed: isBusy ? null : () => _resolve(alert.id),
                    icon: isBusy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('تمت المعالجة'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AuthColors.green,
                      foregroundColor: Colors.white,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resolve(String alertId) async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => const _ResolutionNoteDialog(),
    );
    if (note == null) return;
    await _handle(alertId, 'resolve', note: note);
  }

  Future<void> _handle(String alertId, String action, {String? note}) async {
    if (!mounted) return;
    setState(() => _busyAlertIds.add(alertId));
    final messenger = ScaffoldMessenger.of(context);

    try {
      await AlertService.handleAlert(
        alertId: alertId,
        action: action,
        note: note,
      );
      if (!mounted) return;
      _showSnack(
        messenger,
        action == 'resolve' ? 'تمت معالجة التنبيه' : 'بدأت متابعة التنبيه',
        AuthColors.green,
      );
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      final message = switch (error.code) {
        'failed-precondition' => 'تغيّرت حالة التنبيه. حدّث الصفحة',
        'permission-denied' => 'ليست لديك صلاحية معالجة التنبيهات',
        'invalid-argument' => 'يرجى كتابة ملاحظة واضحة',
        'not-found' => 'التنبيه غير موجود',
        _ => 'تعذر تحديث التنبيه. حاول مرة أخرى',
      };
      _showSnack(messenger, message, AuthColors.error);
    } catch (_) {
      if (mounted) {
        _showSnack(messenger, 'حدث خطأ غير متوقع', AuthColors.error);
      }
    } finally {
      if (mounted) setState(() => _busyAlertIds.remove(alertId));
    }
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

  Widget _line(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: const TextStyle(
          color: AuthColors.secondary,
          fontSize: 14,
          height: 1.5,
        ),
      ),
    );
  }

  Widget _summaryCard({
    required IconData icon,
    required String label,
    required int value,
    required Color color,
  }) {
    return Container(
      width: 220,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AuthColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, color: color),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                color: AuthColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChips({
    required Map<String, String> filters,
    required String selected,
    required ValueChanged<String> onSelected,
  }) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in filters.entries)
          ChoiceChip(
            label: Text(entry.value),
            selected: selected == entry.key,
            onSelected: (_) => onSelected(entry.key),
            showCheckmark: false,
            backgroundColor: Colors.white,
            selectedColor: TripColors.blueBackground,
            side: BorderSide(
              color: selected == entry.key
                  ? AuthColors.blue
                  : AuthColors.border,
            ),
            labelStyle: TextStyle(
              color: selected == entry.key
                  ? AuthColors.blue
                  : AuthColors.secondary,
              fontWeight: FontWeight.w600,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
          ),
      ],
    );
  }

  Widget _emptyState(String message) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          message,
          style: const TextStyle(color: AuthColors.secondary),
        ),
      ),
    );
  }
}

class _ResolutionNoteDialog extends StatefulWidget {
  const _ResolutionNoteDialog();

  @override
  State<_ResolutionNoteDialog> createState() => _ResolutionNoteDialogState();
}

class _ResolutionNoteDialogState extends State<_ResolutionNoteDialog> {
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
        title: const Text(
          'معالجة التنبيه',
          style: TextStyle(color: AuthColors.ink, fontWeight: FontWeight.w700),
        ),
        content: SizedBox(
          width: 440,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'اكتب ما تم اتخاذه. لن يتغير التنبيه الأصلي، '
                  'وستُحفظ ملاحظتك في سجل التدقيق.',
                  style: TextStyle(
                    color: AuthColors.secondary,
                    fontSize: 13,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _controller,
                  maxLines: 3,
                  maxLength: 300,
                  decoration: InputDecoration(
                    hintText: 'مثال: تواصلنا مع السائق وتأكدنا من نزول الطالب',
                    hintStyle: const TextStyle(color: AuthColors.secondary),
                    filled: true,
                    fillColor: AuthColors.page,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AuthColors.border),
                    ),
                  ),
                  validator: (value) {
                    final text = value?.trim() ?? '';
                    if (text.length < 3) {
                      return 'اكتب ملاحظة واضحة (3 أحرف على الأقل)';
                    }
                    return null;
                  },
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
              if (_formKey.currentState?.validate() ?? false) {
                Navigator.pop(context, _controller.text.trim());
              }
            },
            style: FilledButton.styleFrom(backgroundColor: AuthColors.green),
            child: const Text('تأكيد المعالجة'),
          ),
        ],
      ),
    );
  }
}
