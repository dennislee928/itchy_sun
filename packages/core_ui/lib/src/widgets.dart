import 'package:flutter/material.dart';

/// Centered icon + message for empty lists.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final c = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: c.outline),
            const SizedBox(height: 12),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: c.onSurfaceVariant),
            ),
            if (action != null) ...[const SizedBox(height: 16), action!],
          ],
        ),
      ),
    );
  }
}

/// A full-screen black hit area: the whole screen is one big button.
/// Used when the phone is mounted on a bike or face-down on a nightstand.
class BlackoutPad extends StatelessWidget {
  const BlackoutPad({
    super.key,
    required this.onTap,
    this.onLongPress,
    this.onDoubleTap,
    this.hint,
    this.semanticsLabel = 'Capture pad',
  });

  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap;
  final String? hint;
  final String semanticsLabel;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onLongPress: onLongPress,
        onDoubleTap: onDoubleTap,
        child: ColoredBox(
          color: Colors.black,
          child: Center(
            child: hint == null
                ? const SizedBox.expand()
                : Text(
                    hint!,
                    style: const TextStyle(
                      color: Color(0xFF3A0A0A),
                      fontSize: 14,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Small labelled metric used by dashboards (crowd, sleep, signal).
class MetricTile extends StatelessWidget {
  const MetricTile({
    super.key,
    required this.label,
    required this.value,
    this.caption,
  });

  final String label;
  final String value;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label, style: t.labelMedium),
            const SizedBox(height: 4),
            Text(value, style: t.headlineSmall),
            if (caption != null) Text(caption!, style: t.bodySmall),
          ],
        ),
      ),
    );
  }
}
