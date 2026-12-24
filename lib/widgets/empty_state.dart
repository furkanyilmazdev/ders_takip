import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Liste boşken gösterilen, ne yapılacağını anlatan ekran.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  /// Başka içeriklerin altında gösterilirken daha az yer kaplar.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: 32,
          vertical: compact ? 24 : 48,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _MarkerStack(icon: icon, size: compact ? 76 : 92),
            const SizedBox(height: 28),
            Text(title, style: text.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              message,
              style: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
              textAlign: TextAlign.center,
            ),
            if (action != null) ...[const SizedBox(height: 24), action!],
          ],
        ),
      ),
    );
  }
}

/// Üst üste duran üç fosforlu kart; öndekinde simge var.
class _MarkerStack extends StatelessWidget {
  const _MarkerStack({required this.icon, required this.size});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget card(Color color, double angle, [Widget? child]) => Transform.rotate(
      angle: angle,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(size * 0.28),
        ),
        child: child,
      ),
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        card(AppTheme.openSlotColor, -0.32),
        card(AppTheme.lessonSlotColor, 0.24),
        card(
          AppTheme.marker,
          -0.05,
          Icon(icon, size: size * 0.46, color: AppTheme.ink),
        ),
      ],
    );
  }
}
