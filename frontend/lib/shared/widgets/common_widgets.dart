import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Compact geometric Chaukath doorway/home logo mark.
class ChaukathLogoMark extends StatelessWidget {
  const ChaukathLogoMark({
    super.key,
    this.size = 28,
    this.color = AppColors.primaryAccent,
  });

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      alignment: Alignment.center,
      child: CustomPaint(
        size: Size(size * 0.56, size * 0.56),
        painter: const _DoorwayPainter(color: Colors.white),
      ),
    );
  }
}

class _DoorwayPainter extends CustomPainter {
  const _DoorwayPainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.12
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final path = Path()
      // Roofline
      ..moveTo(size.width * 0.08, size.height * 0.44)
      ..lineTo(size.width * 0.5, size.height * 0.08)
      ..lineTo(size.width * 0.92, size.height * 0.44)
      // Outer doorway frame ("Chaukath")
      ..moveTo(size.width * 0.2, size.height * 0.36)
      ..lineTo(size.width * 0.2, size.height * 0.92)
      ..lineTo(size.width * 0.8, size.height * 0.92)
      ..lineTo(size.width * 0.8, size.height * 0.36);

    canvas.drawPath(path, stroke);

    // Subtle arched inner threshold
    final inner = Path()
      ..moveTo(size.width * 0.39, size.height * 0.92)
      ..lineTo(size.width * 0.39, size.height * 0.62)
      ..arcToPoint(
        Offset(size.width * 0.61, size.height * 0.62),
        radius: Radius.circular(size.width * 0.11),
      )
      ..lineTo(size.width * 0.61, size.height * 0.92);

    canvas.drawPath(inner, stroke..strokeWidth = size.width * 0.09);
  }

  @override
  bool shouldRepaint(covariant _DoorwayPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Maps logical icon key strings (matching backend seed data) to Material icons.
IconData iconFromKey(String key) => switch (key) {
      'auto_awesome' => Icons.auto_awesome_outlined,
      'chair' => Icons.chair_outlined,
      'layers' => Icons.layers_outlined,
      'calculate' => Icons.calculate_outlined,
      'engineering' => Icons.engineering_outlined,
      'checklist' => Icons.checklist_rounded,
      'style' => Icons.style_outlined,
      'tune' => Icons.tune_rounded,
      'compare' => Icons.compare_arrows_rounded,
      'receipt_long' => Icons.receipt_long_outlined,
      'straighten' => Icons.straighten_rounded,
      'groups' => Icons.groups_outlined,
      _ => Icons.auto_awesome_outlined,
    };

/// Reusable soft rounded status pill.
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    this.backgroundColor = AppColors.successBg,
    this.foregroundColor = AppColors.success,
    this.icon,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: foregroundColor,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

/// Subtle badge indicating Phase 1 simulated responses / estimates.
class MockPreviewBanner extends StatelessWidget {
  const MockPreviewBanner({super.key, this.label = 'Preview estimate · Mock data'});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: AppColors.warmTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 12,
            color: AppColors.secondaryAccent,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.secondaryAccent,
                  fontSize: 10.5,
                ),
          ),
        ],
      ),
    );
  }
}
