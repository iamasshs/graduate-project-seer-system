import 'package:flutter/material.dart';

import '../../../screens/auth/auth_ui.dart';

/// Shared building blocks for the driver app screens.
///
/// Colors come from the approved SEER identity (AuthColors). Text colors
/// are always set explicitly because the global theme uses a dark text
/// theme.
class DriverCard extends StatelessWidget {
  const DriverCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.borderColor = AuthColors.border,
    this.background = Colors.white,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color borderColor;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor),
      ),
      child: child,
    );
  }
}

/// A section title used at the top of each tab.
class DriverSectionTitle extends StatelessWidget {
  const DriverSectionTitle({super.key, required this.title, this.subtitle});

  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AuthColors.navy,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 4),
          Text(
            subtitle!,
            style: const TextStyle(color: AuthColors.secondary, fontSize: 14),
          ),
        ],
      ],
    );
  }
}

/// A label/value row, e.g. "الحافلة: 101".
class DriverInfoRow extends StatelessWidget {
  const DriverInfoRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AuthColors.blue),
          const SizedBox(width: 10),
          Text(
            '$label: ',
            style: const TextStyle(color: AuthColors.secondary, fontSize: 15),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                color: AuthColors.ink,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Loading indicator with an Arabic message.
class DriverLoadingView extends StatelessWidget {
  const DriverLoadingView({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          const SizedBox(
            width: 28,
            height: 28,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AuthColors.blue,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AuthColors.secondary, fontSize: 14),
          ),
        ],
      ),
    );
  }
}

/// Empty or informational state inside a card.
class DriverMessageView extends StatelessWidget {
  const DriverMessageView({
    super.key,
    required this.icon,
    required this.message,
    this.color = AuthColors.secondary,
  });

  final IconData icon;
  final String message;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 15, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }
}

/// Error state with an Arabic message (never a raw Firebase error).
class DriverErrorView extends StatelessWidget {
  const DriverErrorView({super.key, required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return DriverCard(
      background: AuthColors.errorBackground,
      borderColor: AuthColors.error.withValues(alpha: 0.25),
      child: DriverMessageView(
        icon: Icons.error_outline,
        message: message,
        color: AuthColors.error,
      ),
    );
  }
}

/// Temporary content for tabs that are built in later steps.
class DriverComingSoonTab extends StatelessWidget {
  const DriverComingSoonTab({
    super.key,
    required this.title,
    required this.icon,
    required this.message,
  });

  final String title;
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        DriverSectionTitle(title: title),
        const SizedBox(height: 16),
        DriverCard(
          child: DriverMessageView(icon: icon, message: message),
        ),
      ],
    );
  }
}

/// A small number tile, e.g. "صعد 3". Wrap several in a Row.
class DriverCountTile extends StatelessWidget {
  const DriverCountTile({
    super.key,
    required this.label,
    required this.value,
    this.color = AuthColors.ink,
  });

  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
        decoration: BoxDecoration(
          color: AuthColors.page,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Text(
              '$value',
              style: TextStyle(
                color: color,
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AuthColors.secondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

/// Card heading text.
class DriverCardTitle extends StatelessWidget {
  const DriverCardTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        color: AuthColors.navy,
        fontSize: 17,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// Standard confirmation dialog. Returns true when confirmed.
Future<bool> showDriverConfirmDialog(
  BuildContext context, {
  required String title,
  required Widget content,
  required String confirmLabel,
  Color confirmColor = AuthColors.blue,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: Colors.white,
        title: Text(title, style: const TextStyle(color: AuthColors.navy)),
        content: DefaultTextStyle.merge(
          style: const TextStyle(color: AuthColors.ink, fontSize: 15),
          child: content,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(backgroundColor: confirmColor),
            child: Text(confirmLabel),
          ),
        ],
      ),
    ),
  );
  return confirmed == true;
}
