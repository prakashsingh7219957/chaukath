import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../models/room_scan_models.dart';

/// Smooth 60fps pure-Flutter interactive 3D isometric / top-down room preview.
/// Solid deep-green walls = CONFIRMED via photo/scan; dashed gray = ASSUMED.
class Room3DPreview extends StatefulWidget {
  const Room3DPreview({
    super.key,
    required this.lengthFt,
    required this.widthFt,
    required this.heightFt,
    required this.walls,
    this.placedFurniture = const [],
    this.wallHexColor,
    this.wallImages = const {},
    this.height = 240,
  });

  final double lengthFt;
  final double widthFt;
  final double heightFt;
  final List<ScannedWall> walls;
  final List<PlacedFurnitureItem> placedFurniture;
  final String? wallHexColor;
  /// Optional real wall photos mapped onto North/East/South/West 3D walls.
  final Map<String, ui.Image> wallImages;
  final double height;

  @override
  State<Room3DPreview> createState() => _Room3DPreviewState();
}

class _Room3DPreviewState extends State<Room3DPreview> {
  double _yaw = -0.68; // radians
  double _pitch = 0.52;
  bool _topDown = false;
  bool _showPhotos = true;

  Color _wallTint() {
    final hex = widget.wallHexColor?.trim() ?? '';
    if (RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) {
      return Color(int.parse('FF${hex.substring(1)}', radix: 16));
    }
    return const Color(0xFFEDE6DA);
  }

  @override
  Widget build(BuildContext context) {
    final confirmedCount = widget.walls.where((w) => w.confirmed).length;
    return Container(
      height: widget.height,
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanUpdate: _topDown
                ? null
                : (details) {
                    setState(() {
                      _yaw += details.delta.dx * 0.012;
                      _pitch =
                          (_pitch + details.delta.dy * 0.009).clamp(0.18, 1.25);
                    });
                  },
            child: CustomPaint(
              size: Size.infinite,
              painter: _RoomPainter(
                lengthFt: widget.lengthFt,
                widthFt: widget.widthFt,
                heightFt: widget.heightFt,
                walls: widget.walls,
                placedFurniture: widget.placedFurniture,
                wallTint: _wallTint(),
                wallImages: _showPhotos ? widget.wallImages : const {},
                yaw: _yaw,
                pitch: _pitch,
                topDown: _topDown,
              ),
            ),
          ),
          // Legend chip (top left)
          Positioned(
            left: 10,
            top: 10,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.92),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(
                widget.wallImages.isNotEmpty
                    ? '${widget.wallImages.length}/4 photo walls · drag'
                    : '$confirmedCount/4 walls confirmed · drag',
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
          // Photo Texture toggle (bottom right when any photo attached)
          if (widget.wallImages.isNotEmpty && !_topDown)
            Positioned(
              right: 10,
              bottom: 6,
              child: InkWell(
                borderRadius: BorderRadius.circular(999),
                onTap: () => setState(() => _showPhotos = !_showPhotos),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: _showPhotos
                        ? AppColors.primaryAccent
                        : Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _showPhotos ? 'Photos: ON' : 'Photos: OFF',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontWeight: FontWeight.w700,
                      color:
                          _showPhotos ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                ),
              ),
            ),
          // Toggle 3D / Floor Plan (top right)
          Positioned(
            right: 10,
            top: 8,
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                textStyle: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600),
                padding: const EdgeInsets.symmetric(horizontal: 8),
              ),
              segments: const [
                ButtonSegment(value: false, label: Text('3D')),
                ButtonSegment(value: true, label: Text('Plan')),
              ],
              selected: {_topDown},
              onSelectionChanged: (s) => setState(() => _topDown = s.first),
            ),
          ),
          // Bottom status legend
          Positioned(
            left: 10,
            bottom: 8,
            child: Row(
              children: [
                _dot(AppColors.primaryAccent, 'Confirmed'),
                const SizedBox(width: 10),
                _dot(const Color(0xFFA09A91), 'Assumed'),
                const SizedBox(width: 10),
                _dot(const Color(0xFF4C80A8), 'Opening'),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _dot(Color c, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 9.5, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _Vec3 {
  const _Vec3(this.x, this.y, this.z);
  final double x, y, z;
}

class _RoomPainter extends CustomPainter {
  _RoomPainter({
    required this.lengthFt,
    required this.widthFt,
    required this.heightFt,
    required this.walls,
    required this.placedFurniture,
    required this.wallTint,
    required this.wallImages,
    required this.yaw,
    required this.pitch,
    required this.topDown,
  });

  final double lengthFt;
  final double widthFt;
  final double heightFt;
  final List<ScannedWall> walls;
  final List<PlacedFurnitureItem> placedFurniture;
  final Color wallTint;
  final Map<String, ui.Image> wallImages;
  final double yaw;
  final double pitch;
  final bool topDown;

  /// Perspective-smooth 4x4 bilinear mesh warp mapping a real wall photo onto
  /// its projected 3D quad (`bl -> br -> tr -> tl`).
  void _drawTexturedWallQuad(
    Canvas canvas,
    ui.Image image,
    Offset bl,
    Offset br,
    Offset tr,
    Offset tl,
  ) {
    const int n = 4;
    final imgW = image.width.toDouble();
    final imgH = image.height.toDouble();
    final positions = <Offset>[];
    final texCoords = <Offset>[];
    final indices = <int>[];

    Offset bilerp(Offset a0, Offset a1, Offset b0, Offset b1, double u, double v) {
      final top = Offset.lerp(b0, b1, u)!;
      final bot = Offset.lerp(a0, a1, u)!;
      return Offset.lerp(top, bot, v)!;
    }

    for (int j = 0; j <= n; j++) {
      final v = j / n;
      for (int i = 0; i <= n; i++) {
        final u = i / n;
        positions.add(bilerp(bl, br, tl, tr, u, v));
        texCoords.add(Offset(u * imgW, v * imgH));
      }
    }
    final stride = n + 1;
    for (int j = 0; j < n; j++) {
      for (int i = 0; i < n; i++) {
        final idx = j * stride + i;
        indices.addAll([
          idx,
          idx + 1,
          idx + stride + 1,
          idx,
          idx + stride + 1,
          idx + stride,
        ]);
      }
    }
    final verts = ui.Vertices(
      ui.VertexMode.triangles,
      positions,
      textureCoordinates: texCoords,
      indices: indices,
    );
    final shader = ui.ImageShader(
      image,
      TileMode.clamp,
      TileMode.clamp,
      Float64List.fromList([
        1, 0, 0, 0,
        0, 1, 0, 0,
        0, 0, 1, 0,
        0, 0, 0, 1,
      ]),
    );
    canvas.drawVertices(
      verts,
      BlendMode.srcOver,
      Paint()
        ..shader = shader
        ..filterQuality = FilterQuality.medium
        ..color = Colors.white.withValues(alpha: 0.94),
    );
  }

  Color _itemColor(PlacedFurnitureItem item, bool hasIssue) {
    if (hasIssue) return const Color(0xFFB33A2E);
    final hex = item.colorHex?.trim() ?? '';
    if (RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(hex)) {
      return Color(int.parse('FF${hex.substring(1)}', radix: 16));
    }
    return const Color(0xFF9C724A); // warm oak default
  }

  bool _hasCollision(int idx, double l, double w, double h) {
    final item = placedFurniture[idx];
    if (item.isOutOfBounds(l, w, h)) return true;
    for (int j = 0; j < placedFurniture.length; j++) {
      if (j != idx && item.overlaps(placedFurniture[j])) return true;
    }
    return false;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final l = lengthFt.clamp(4.0, 50.0);
    final w = widthFt.clamp(4.0, 50.0);
    final h = heightFt.clamp(6.0, 18.0);
    final cx = size.width / 2;
    final cy = size.height / 2 + (topDown ? 0 : 12);

    if (topDown) {
      final scale = math.min((size.width - 72) / l, (size.height - 80) / w);
      final rect = Rect.fromCenter(
        center: Offset(cx, cy),
        width: l * scale,
        height: w * scale,
      );
      canvas.drawRect(rect, Paint()..color = const Color(0xFFF5EFE6));

      final edges = [
        (Offset(rect.left, rect.top), Offset(rect.right, rect.top), 'North'),
        (Offset(rect.right, rect.top), Offset(rect.right, rect.bottom), 'East'),
        (Offset(rect.right, rect.bottom), Offset(rect.left, rect.bottom), 'South'),
        (Offset(rect.left, rect.bottom), Offset(rect.left, rect.top), 'West'),
      ];
      for (final (a, b, label) in edges) {
        final wall = _wallByLabel(label);
        final confirmed = wall?.confirmed ?? false;
        final paint = Paint()
          ..color = confirmed
              ? AppColors.primaryAccent
              : const Color(0xFFA09A91)
          ..strokeWidth = confirmed ? 4 : 2.5
          ..style = PaintingStyle.stroke;
        if (confirmed) {
          canvas.drawLine(a, b, paint);
        } else {
          _drawDashedLine(canvas, a, b, paint);
        }
        // Draw openings
        if (wall != null && wall.lengthFt > 0) {
          for (final op in wall.openings) {
            final t0 = (op.offsetFt / wall.lengthFt).clamp(0.0, 0.92);
            final t1 =
                ((op.offsetFt + op.widthFt) / wall.lengthFt).clamp(t0 + 0.04, 1.0);
            final p0 = Offset.lerp(a, b, t0)!;
            final p1 = Offset.lerp(a, b, t1)!;
            canvas.drawLine(
              p0,
              p1,
              Paint()
                ..color = op.openingType == 'window'
                    ? const Color(0xFF4C80A8)
                    : AppColors.secondaryAccent
                ..strokeWidth = 6,
            );
          }
        }
      }

      // Draw top-down placed furniture footprints with collision colors
      for (int i = 0; i < placedFurniture.length; i++) {
        final f = placedFurniture[i];
        final issue = _hasCollision(i, l, w, h);
        final col = _itemColor(f, issue);
        final fr = Rect.fromLTWH(
          rect.left + f.xFt * scale,
          rect.top + f.zFt * scale,
          f.effWidth * scale,
          f.effDepth * scale,
        );
        canvas.drawRect(fr, Paint()..color = col.withValues(alpha: 0.72));
        canvas.drawRect(
          fr,
          Paint()
            ..color = issue ? const Color(0xFF7B1F16) : AppColors.textPrimary
            ..style = PaintingStyle.stroke
            ..strokeWidth = issue ? 2.2 : 1.0,
        );
        _drawLabel(canvas, f.name.split(' ').first, fr.center);
      }

      _drawLabel(
        canvas,
        '${l.toStringAsFixed(1)} ft',
        Offset(rect.center.dx, rect.top - 16),
      );
      _drawLabel(
        canvas,
        '${w.toStringAsFixed(1)} ft',
        Offset(rect.right + 28, rect.center.dy),
      );
      return;
    }

    // Isometric / orbit 3D projection
    final maxDim = math.max(l, math.max(w, h));
    final scale = math.min(size.width, size.height) * 0.56 / maxDim;
    final cosY = math.cos(yaw);
    final sinY = math.sin(yaw);
    final cosP = math.cos(pitch);
    final sinP = math.sin(pitch);

    Offset proj(_Vec3 v) {
      final x = v.x - l / 2;
      final z = v.z - w / 2;
      final y = v.y - h / 2;
      final rx = x * cosY - z * sinY;
      final rz = x * sinY + z * cosY;
      final ry = y * cosP - rz * sinP;
      return Offset(cx + rx * scale, cy - ry * scale);
    }

    // Floor quad
    final f0 = proj(const _Vec3(0, 0, 0));
    final f1 = proj(_Vec3(l, 0, 0));
    final f2 = proj(_Vec3(l, 0, w));
    final f3 = proj(_Vec3(0, 0, w));
    final floorPath = Path()..addPolygon([f0, f1, f2, f3], true);
    canvas.drawPath(floorPath, Paint()..color = const Color(0xFFEAE2D4));
    canvas.drawPath(
      floorPath,
      Paint()
        ..color = AppColors.borderSubtle
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    // 4 walls as quads (sort back-to-front by center depth)
    final wallDefs = [
      ('North', const _Vec3(0, 0, 0), _Vec3(l, 0, 0), _Vec3(l, h, 0), _Vec3(0, h, 0)),
      ('East', _Vec3(l, 0, 0), _Vec3(l, 0, w), _Vec3(l, h, w), _Vec3(l, h, 0)),
      ('South', _Vec3(l, 0, w), _Vec3(0, 0, w), _Vec3(0, h, w), _Vec3(l, h, w)),
      ('West', _Vec3(0, 0, w), const _Vec3(0, 0, 0), _Vec3(0, h, 0), _Vec3(0, h, w)),
    ];

    wallDefs.sort((a, b) {
      double depth((String, _Vec3, _Vec3, _Vec3, _Vec3) wd) {
        final mx = (wd.$2.x + wd.$3.x) / 2 - l / 2;
        final mz = (wd.$2.z + wd.$3.z) / 2 - w / 2;
        return mx * sinY + mz * cosY;
      }

      return depth(a).compareTo(depth(b));
    });

    for (final (label, pA, pB, pC, pD) in wallDefs) {
      final wall = _wallByLabel(label);
      final confirmed = wall?.confirmed ?? false;
      final q = [proj(pA), proj(pB), proj(pC), proj(pD)];
      final path = Path()..addPolygon(q, true);
      final wallPhoto = wallImages[label];
      if (wallPhoto != null) {
        _drawTexturedWallQuad(canvas, wallPhoto, q[0], q[1], q[2], q[3]);
        // Subtle translucent paint-tint wash when user selects a custom shade
        if (wallTint != const Color(0xFFEDE6DA)) {
          canvas.drawPath(
            path,
            Paint()
              ..color = wallTint.withValues(alpha: 0.28)
              ..blendMode = BlendMode.multiply,
          );
        }
      } else {
        final fillAlpha = confirmed ? 0.62 : 0.22;
        canvas.drawPath(
          path,
          Paint()..color = wallTint.withValues(alpha: fillAlpha),
        );
      }
      final edgePaint = Paint()
        ..color = confirmed
            ? AppColors.primaryAccent
            : const Color(0xFFA09A91)
        ..strokeWidth = confirmed ? 2.0 : 1.2
        ..style = PaintingStyle.stroke;
      if (confirmed) {
        canvas.drawPath(path, edgePaint);
      } else {
        for (int i = 0; i < 4; i++) {
          _drawDashedLine(canvas, q[i], q[(i + 1) % 4], edgePaint);
        }
      }

      // Render openings proportionally on wall
      if (wall != null && wall.lengthFt > 0) {
        for (final op in wall.openings) {
          final t0 = (op.offsetFt / wall.lengthFt).clamp(0.0, 0.9);
          final t1 =
              ((op.offsetFt + op.widthFt) / wall.lengthFt).clamp(t0 + 0.05, 1.0);
          final y0 = op.openingType == 'window' ? (h * 0.30) : 0.0;
          final y1 = (y0 + op.heightFt).clamp(y0 + 0.8, h - 0.1);
          _Vec3 lerpBase(double t, double y) => _Vec3(
                pA.x + (pB.x - pA.x) * t,
                y,
                pA.z + (pB.z - pA.z) * t,
              );
          final opPath = Path()
            ..addPolygon([
              proj(lerpBase(t0, y0)),
              proj(lerpBase(t1, y0)),
              proj(lerpBase(t1, y1)),
              proj(lerpBase(t0, y1)),
            ], true);
          final opColor = op.openingType == 'window'
              ? const Color(0xFF4C80A8)
              : AppColors.secondaryAccent;
          canvas.drawPath(
            opPath,
            Paint()..color = opColor.withValues(alpha: 0.45),
          );
          canvas.drawPath(
            opPath,
            Paint()
              ..color = opColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1.4,
          );
        }
      }
    }

    // Draw scaled 3D extruded furniture boxes on top of floor
    for (int i = 0; i < placedFurniture.length; i++) {
      final f = placedFurniture[i];
      final issue = _hasCollision(i, l, w, h);
      final baseCol = _itemColor(f, issue);
      final x0 = f.xFt;
      final x1 = f.xFt + f.effWidth;
      final z0 = f.zFt;
      final z1 = f.zFt + f.effDepth;
      final y1 = f.heightFt.clamp(0.2, h);

      final b0 = proj(_Vec3(x0, 0, z0));
      final b1 = proj(_Vec3(x1, 0, z0));
      final b2 = proj(_Vec3(x1, 0, z1));
      final b3 = proj(_Vec3(x0, 0, z1));
      final t0 = proj(_Vec3(x0, y1, z0));
      final t1 = proj(_Vec3(x1, y1, z0));
      final t2 = proj(_Vec3(x1, y1, z1));
      final t3 = proj(_Vec3(x0, y1, z1));

      final stroke = Paint()
        ..color = issue ? const Color(0xFF7B1F16) : const Color(0xFF3E342A)
        ..style = PaintingStyle.stroke
        ..strokeWidth = issue ? 1.8 : 0.9;

      final faces = [
        ([b0, b1, t1, t0], 0.72),
        ([b1, b2, t2, t1], 0.60),
        ([b2, b3, t3, t2], 0.78),
        ([b3, b0, t0, t3], 0.66),
        ([t0, t1, t2, t3], 0.92), // top face brightest
      ];
      for (final (pts, alpha) in faces) {
        final p = Path()..addPolygon(pts, true);
        canvas.drawPath(p, Paint()..color = baseCol.withValues(alpha: alpha));
        canvas.drawPath(p, stroke);
      }
    }
  }

  ScannedWall? _wallByLabel(String label) {
    for (final w in walls) {
      if (w.label.toLowerCase() == label.toLowerCase()) return w;
    }
    return null;
  }

  void _drawDashedLine(Canvas canvas, Offset a, Offset b, Paint paint) {
    final total = (b - a).distance;
    const dash = 5.0;
    const gap = 4.0;
    final dir = (b - a) / (total == 0 ? 1 : total);
    double d = 0;
    while (d < total) {
      final end = math.min(d + dash, total);
      canvas.drawLine(a + dir * d, a + dir * end, paint);
      d += dash + gap;
    }
  }

  void _drawLabel(Canvas canvas, String text, Offset center) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _RoomPainter oldDelegate) => true;
}
