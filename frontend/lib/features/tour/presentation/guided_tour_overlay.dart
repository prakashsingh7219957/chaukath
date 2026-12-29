import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';

/// A single stop in the interactive spotlight Guided Tour.
class TourStep {
  const TourStep({
    required this.title,
    required this.description,
    this.tip,
    this.icon = Icons.auto_awesome_rounded,
    this.targetKey,
    this.padding = 6,
  });

  final String title;
  final String description;
  final String? tip;
  final IconData icon;
  final GlobalKey? targetKey;
  final double padding;
}

/// Pure-Flutter animated spotlight coach-mark overlay (zero extra packages).
/// Highlights real UI buttons with a rounded cutout and positions the card
/// cleanly above or below so nothing overlaps or feels cluttered.
class GuidedTourOverlay extends StatefulWidget {
  const GuidedTourOverlay({
    super.key,
    required this.steps,
    required this.onFinish,
  });

  final List<TourStep> steps;
  final VoidCallback onFinish;

  @override
  State<GuidedTourOverlay> createState() => _GuidedTourOverlayState();
}

class _GuidedTourOverlayState extends State<GuidedTourOverlay> {
  int _index = 0;

  Rect? _measureTarget(GlobalKey? key) {
    if (key == null) return null;
    final ctx = key.currentContext;
    if (ctx == null) return null;
    final box = ctx.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return null;
    final topLeft = box.localToGlobal(Offset.zero);
    return topLeft & box.size;
  }

  void _next() {
    if (_index >= widget.steps.length - 1) {
      widget.onFinish();
    } else {
      setState(() => _index++);
    }
  }

  void _back() {
    if (_index > 0) setState(() => _index--);
  }

  @override
  Widget build(BuildContext context) {
    final step = widget.steps[_index];
    final size = MediaQuery.of(context).size;
    final viewPadding = MediaQuery.of(context).padding;
    final target = _measureTarget(step.targetKey);
    final paddedTarget = target?.inflate(step.padding);

    // Choose whether card sits centered, above, or below spotlight
    final double? cardTop;
    final double? cardBottom;
    if (paddedTarget == null) {
      cardTop = null;
      cardBottom = null;
    } else {
      final spaceBelow = size.height - paddedTarget.bottom - viewPadding.bottom;
      final spaceAbove = paddedTarget.top - viewPadding.top;
      if (spaceBelow >= 235 || spaceBelow >= spaceAbove) {
        cardTop = (paddedTarget.bottom + 14).clamp(
          viewPadding.top + 16,
          size.height - 250 - viewPadding.bottom,
        );
        cardBottom = null;
      } else {
        cardTop = null;
        cardBottom = (size.height - paddedTarget.top + 14).clamp(
          viewPadding.bottom + 16,
          size.height - 250 - viewPadding.top,
        );
      }
    }

    final isFirst = _index == 0;
    final isLast = _index == widget.steps.length - 1;

    return Material(
      color: Colors.transparent,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Dimmed scrim with real spotlight cutout
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _next,
            child: CustomPaint(
              size: size,
              painter: _SpotlightPainter(hole: paddedTarget),
            ),
          ),

          // Highlight ring around active target
          if (paddedTarget != null)
            Positioned.fromRect(
              rect: paddedTarget,
              child: IgnorePointer(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white, width: 2.2),
                  ),
                ),
              ),
            ),

          // Floating explanation card
          if (paddedTarget == null)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: _buildCard(context, step, isFirst, isLast),
              ),
            )
          else
            Positioned(
              left: 18,
              right: 18,
              top: cardTop,
              bottom: cardBottom,
              child: _buildCard(context, step, isFirst, isLast),
            ),
        ],
      ),
    );
  }

  Widget _buildCard(
    BuildContext context,
    TourStep step,
    bool isFirst,
    bool isLast,
  ) {
    final theme = Theme.of(context);
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 220),
      child: Container(
        key: ValueKey(_index),
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.22),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.sageTint,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    step.icon,
                    size: 19,
                    color: AppColors.primaryAccent,
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: AppColors.secondaryBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Step ${_index + 1} of ${widget.steps.length}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.primaryAccent,
                      fontWeight: FontWeight.w700,
                      fontSize: 10.5,
                    ),
                  ),
                ),
                const Spacer(),
                TextButton(
                  style: TextButton.styleFrom(
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  onPressed: widget.onFinish,
                  child: const Text(
                    'Skip',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              step.title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontSize: 16.5,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              step.description,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textPrimary.withValues(alpha: 0.85),
                height: 1.4,
                fontSize: 13.5,
              ),
            ),
            if (step.tip != null && step.tip!.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding:
                    const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.warmTint,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.lightbulb_outline_rounded,
                      size: 15,
                      color: AppColors.secondaryAccent,
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        step.tip!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.secondaryAccent,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                // Subtle progress dots
                Row(
                  children: List.generate(
                    widget.steps.length,
                    (i) => Container(
                      width: i == _index ? 16 : 6,
                      height: 6,
                      margin: const EdgeInsets.only(right: 4),
                      decoration: BoxDecoration(
                        color: i == _index
                            ? AppColors.primaryAccent
                            : AppColors.divider,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                ),
                const Spacer(),
                if (!isFirst) ...[
                  TextButton(
                    onPressed: _back,
                    child: const Text('Back'),
                  ),
                  const SizedBox(width: 6),
                ],
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: _next,
                  child: Text(isLast ? 'Start Designing' : 'Next →'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpotlightPainter extends CustomPainter {
  const _SpotlightPainter({this.hole});
  final Rect? hole;

  @override
  void paint(Canvas canvas, Size size) {
    final overlay = Path()..addRect(Offset.zero & size);
    if (hole != null) {
      final cutout = Path()
        ..addRRect(RRect.fromRectAndRadius(hole!, const Radius.circular(14)));
      final combined =
          Path.combine(PathOperation.difference, overlay, cutout);
      canvas.drawPath(
        combined,
        Paint()..color = const Color(0xB8181612),
      );
    } else {
      canvas.drawPath(
        overlay,
        Paint()..color = const Color(0xB8181612),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _SpotlightPainter oldDelegate) =>
      oldDelegate.hole != hole;
}
