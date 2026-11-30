import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';
import '../../admin_dashboard/trip_management/trip_labels.dart';
import '../../driver/widgets/driver_ui.dart';
import '../services/parent_notifications_service.dart';
import '../services/parent_overview_service.dart';
import '../widgets/parent_ui.dart';

/// Notifications: chronological list with child and period filters,
/// unread indicator, details and "mark all as read". Read-only for the
/// parent; nothing can be edited.
class ParentNotificationsTab extends StatefulWidget {
  const ParentNotificationsTab({
    super.key,
    required this.feed,
    required this.overview,
    this.initialChildId,
    this.showTitle = true,
  });

  final ParentNotificationsFeed feed;
  final ParentOverviewController overview;

  /// Pre-selected child (used from Student Details).
  final String? initialChildId;
  final bool showTitle;

  @override
  State<ParentNotificationsTab> createState() => _ParentNotificationsTabState();
}

enum _Period { today, week, all }

class _ParentNotificationsTabState extends State<ParentNotificationsTab> {
  late String? _childId = widget.initialChildId;
  _Period _period = _Period.all;
  bool _markingAll = false;

  static DateTime _riyadh(DateTime time) =>
      time.toUtc().add(const Duration(hours: 3));

  bool _inPeriod(ParentNotification item) {
    if (_period == _Period.all) return true;
    final time = item.occurredAt;
    if (time == null) return false;
    final now = _riyadh(DateTime.now());
    final at = _riyadh(time);
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(at.year, at.month, at.day);
    if (_period == _Period.today) return day == today;
    return !day.isBefore(today.subtract(const Duration(days: 6)));
  }

  String _dateLabel(DateTime? time) {
    if (time == null) return '';
    final at = _riyadh(time);
    final now = _riyadh(DateTime.now());
    final sameDay =
        at.year == now.year && at.month == now.month && at.day == now.day;
    final date =
        '${at.year}-${at.month.toString().padLeft(2, '0')}-'
        '${at.day.toString().padLeft(2, '0')}';
    return sameDay
        ? 'اليوم · ${formatParentTime(time)}'
        : '${ltr(date)} · ${formatParentTime(time)}';
  }

  ({Color color, IconData icon}) _visual(ParentNotification item) {
    switch (item.type) {
      case 'boarding':
        return (color: AuthColors.green, icon: Icons.login_rounded);
      case 'alighting':
      case 'arrival':
        return (color: AuthColors.green, icon: Icons.logout_rounded);
      case 'trip_completed':
        return (color: AuthColors.green, icon: Icons.verified_outlined);
      case 'phase_delayed':
        return (color: TripColors.warning, icon: Icons.schedule_outlined);
      case 'phase_arrived':
        return (color: AuthColors.green, icon: Icons.flag_outlined);
    }
    return (color: AuthColors.blue, icon: Icons.directions_bus_outlined);
  }

  Future<void> _markAll() async {
    setState(() => _markingAll = true);
    try {
      await ParentNotificationsService.markAllRead();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر تحديث الإشعارات. حاول مجدداً.',
              textDirection: TextDirection.rtl,
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _markingAll = false);
    }
  }

  void _openDetails(ParentNotification item, String childName) {
    if (!item.read) {
      // Best effort: the list updates itself when the backend confirms.
      ParentNotificationsService.markRead([item.id]).catchError((_) {});
    }
    final visual = _visual(item);
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(visual.icon, color: visual.color, size: 28),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item.title,
                      style: const TextStyle(
                        color: AuthColors.navy,
                        fontSize: 19,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                item.body,
                style: const TextStyle(
                  color: AuthColors.ink,
                  fontSize: 16,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 14),
              DriverInfoRow(
                icon: Icons.child_care_outlined,
                label: 'الطالب',
                value: childName,
              ),
              DriverInfoRow(
                icon: Icons.schedule_outlined,
                label: 'الوقت',
                value: _dateLabel(item.occurredAt),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ParentOverviewState>(
      valueListenable: widget.overview.state,
      builder: (context, overviewState, _) {
        final children = overviewState.data?.children ?? const <ParentChild>[];
        final names = {
          for (final child in children) child.studentId: child.displayName,
        };

        return ValueListenableBuilder<List<ParentNotification>>(
          valueListenable: widget.feed.items,
          builder: (context, all, _) {
            final filtered = all
                .where((item) => _childId == null || item.studentId == _childId)
                .where(_inPeriod)
                .toList();
            final unread = all.where((item) => !item.read).length;

            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                if (widget.showTitle) ...[
                  const DriverSectionTitle(title: 'الإشعارات'),
                  const SizedBox(height: 12),
                ],
                _buildFilters(children, unread),
                const SizedBox(height: 14),
                ValueListenableBuilder<String?>(
                  valueListenable: widget.feed.error,
                  builder: (context, error, _) => error == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: DriverErrorView(message: error),
                        ),
                ),
                if (filtered.isEmpty)
                  const DriverCard(
                    child: DriverMessageView(
                      icon: Icons.notifications_off_outlined,
                      message: 'لا توجد إشعارات حالياً.',
                    ),
                  )
                else
                  for (final item in filtered)
                    _buildItem(item, names[item.studentId] ?? 'الطالب'),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildFilters(List<ParentChild> children, int unread) {
    Widget chip(String label, _Period value) {
      final selected = _period == value;
      return ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _period = value),
        selectedColor: TripColors.blueBackground,
        backgroundColor: Colors.white,
        side: BorderSide(color: selected ? AuthColors.blue : AuthColors.border),
        labelStyle: TextStyle(
          color: selected ? AuthColors.blue : AuthColors.secondary,
          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        ),
        showCheckmark: false,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (children.length > 1)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AuthColors.border),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                value: _childId,
                isExpanded: true,
                dropdownColor: Colors.white,
                style: const TextStyle(color: AuthColors.ink, fontSize: 15),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('كل الأبناء'),
                  ),
                  for (final child in children)
                    DropdownMenuItem<String?>(
                      value: child.studentId,
                      child: Text(child.displayName),
                    ),
                ],
                onChanged: (value) => setState(() => _childId = value),
              ),
            ),
          ),
        if (children.length > 1) const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            chip('اليوم', _Period.today),
            chip('هذا الأسبوع', _Period.week),
            chip('الكل', _Period.all),
          ],
        ),
        if (unread > 0) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                'غير مقروءة: $unread',
                style: const TextStyle(
                  color: AuthColors.blue,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _markingAll ? null : _markAll,
                icon: const Icon(Icons.done_all, size: 18),
                label: const Text('تعليم الكل كمقروء'),
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildItem(ParentNotification item, String childName) {
    final visual = _visual(item);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: item.read ? Colors.white : TripColors.blueBackground,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => _openDetails(item, childName),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AuthColors.border),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: visual.color.withValues(alpha: 0.12),
                  child: Icon(visual.icon, color: visual.color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.title,
                        style: TextStyle(
                          color: AuthColors.ink,
                          fontSize: 15,
                          fontWeight: item.read
                              ? FontWeight.w600
                              : FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.body,
                        style: const TextStyle(
                          color: AuthColors.ink,
                          fontSize: 14,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _dateLabel(item.occurredAt),
                        style: const TextStyle(
                          color: AuthColors.secondary,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!item.read)
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.only(top: 6),
                    decoration: const BoxDecoration(
                      color: AuthColors.blue,
                      shape: BoxShape.circle,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Notifications of one child, opened from Student Details.
class ParentChildNotificationsScreen extends StatelessWidget {
  const ParentChildNotificationsScreen({
    super.key,
    required this.feed,
    required this.overview,
    required this.studentId,
  });

  final ParentNotificationsFeed feed;
  final ParentOverviewController overview;
  final String studentId;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AuthColors.page,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          foregroundColor: AuthColors.navy,
          elevation: 0,
          title: const Text(
            'سجل الإشعارات',
            style: TextStyle(
              color: AuthColors.navy,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        body: DefaultTextStyle.merge(
          style: const TextStyle(color: AuthColors.ink),
          child: ParentNotificationsTab(
            feed: feed,
            overview: overview,
            initialChildId: studentId,
            showTitle: false,
          ),
        ),
      ),
    );
  }
}
