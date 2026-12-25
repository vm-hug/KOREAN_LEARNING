import 'package:flutter/material.dart';

class SeoulPanel extends StatelessWidget {
  const SeoulPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(20),
    this.color,
    this.gradient,
    this.radius = 20,
    this.bordered = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Gradient? gradient;
  final double radius;
  final bool bordered;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: gradient == null ? color ?? colors.surface : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(radius),
        border: bordered ? Border.all(color: colors.outlineVariant) : null,
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 20,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }
}

class SeoulPill extends StatelessWidget {
  const SeoulPill(this.label, {super.key, this.status});
  final String label;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final dark = colors.brightness == Brightness.dark;
    final (foreground, background) = switch (status) {
      'PUBLISHED' || 'PAID' || 'ACTIVE' || 'FREE' =>
        dark
            ? (const Color(0xFF86EFAC), const Color(0xFF153C34))
            : (const Color(0xFF047857), const Color(0xFFECFDF5)),
      'PREMIUM' =>
        dark
            ? (const Color(0xFFFDE68A), const Color(0xFF443216))
            : (const Color(0xFF92400E), const Color(0xFFFEF3C7)),
      'PENDING' || 'IN_REVIEW' =>
        dark
            ? (const Color(0xFFFDE68A), const Color(0xFF443216))
            : (const Color(0xFF92400E), const Color(0xFFFFFBEB)),
      'FAILED' || 'CANCELLED' || 'SUSPENDED' || 'REJECTED' => (
        dark ? colors.error : const Color(0xFFB91C1C),
        colors.errorContainer,
      ),
      'REFUNDED' =>
        dark
            ? (const Color(0xFFDDD6FE), const Color(0xFF37265B))
            : (const Color(0xFF6D28D9), const Color(0xFFF5F3FF)),
      'DRAFT' => (colors.primary, colors.primaryContainer),
      _ => (colors.onSurfaceVariant, colors.surfaceContainer),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(30),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Text(
          label,
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: foreground,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
