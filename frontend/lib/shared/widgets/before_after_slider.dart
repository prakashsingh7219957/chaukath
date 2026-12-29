import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';

/// Interactive drag-to-compare Before/After image slider so homeowners can
/// verify no walls, windows, sockets, or fixtures were hallucinated.
class BeforeAfterSlider extends StatefulWidget {
  const BeforeAfterSlider({
    super.key,
    required this.beforeUrl,
    required this.afterUrl,
    this.fallbackAsset,
    this.height = 280,
  });

  final String beforeUrl;
  final String afterUrl;
  final String? fallbackAsset;
  final double height;

  @override
  State<BeforeAfterSlider> createState() => _BeforeAfterSliderState();
}

class _BeforeAfterSliderState extends State<BeforeAfterSlider> {
  double _fraction = 0.5;

  Widget _netImage(String url) {
    return Image.network(
      url,
      headers: const {'ngrok-skip-browser-warning': 'true'},
      fit: BoxFit.cover,
      width: double.infinity,
      height: widget.height,
      errorBuilder: (_, __, ___) => widget.fallbackAsset != null
          ? Image.asset(
              widget.fallbackAsset!,
              fit: BoxFit.cover,
              width: double.infinity,
              height: widget.height,
            )
          : Container(
              color: AppColors.secondaryBg,
              alignment: Alignment.center,
              child: const Icon(Icons.broken_image_outlined),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final dividerX = (width * _fraction).clamp(24.0, width - 24.0);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (details) {
            setState(() {
              _fraction =
                  ((details.localPosition.dx) / width).clamp(0.05, 0.95);
            });
          },
          onTapDown: (details) {
            setState(() {
              _fraction =
                  ((details.localPosition.dx) / width).clamp(0.05, 0.95);
            });
          },
          child: SizedBox(
            width: width,
            height: widget.height,
            child: Stack(
              fit: StackFit.expand,
              children: [
                // Full "After" (AI generated)
                _netImage(widget.afterUrl),

                // Clipped "Before" (Original room photo)
                ClipRect(
                  clipper: _LeftClipper(dividerX),
                  child: _netImage(widget.beforeUrl),
                ),

                // Labels
                Positioned(
                  left: 12,
                  bottom: 12,
                  child: _PillTag(label: 'BEFORE'),
                ),
                Positioned(
                  right: 12,
                  bottom: 12,
                  child: _PillTag(label: 'AFTER'),
                ),

                // Divider line + drag handle
                Positioned(
                  left: dividerX - 1.25,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 2.5, color: Colors.white),
                ),
                Positioned(
                  left: dividerX - 18,
                  top: (widget.height / 2) - 18,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 8,
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.compare_arrows_rounded,
                      size: 19,
                      color: AppColors.primaryAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LeftClipper extends CustomClipper<Rect> {
  const _LeftClipper(this.width);
  final double width;

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, width, size.height);

  @override
  bool shouldReclip(covariant _LeftClipper oldClipper) =>
      oldClipper.width != width;
}

class _PillTag extends StatelessWidget {
  const _PillTag({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.62),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}
