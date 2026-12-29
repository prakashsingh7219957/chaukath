import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../providers/app_providers.dart';
import '../../../shared/widgets/before_after_slider.dart';

class _BrushStroke {
  _BrushStroke(this.points, this.radius);
  final List<Offset> points;
  final double radius;
}

/// Clean, uncluttered Finger-Paint Brush Editor supporting:
/// 1. Exact `#RRGGBB` Wall Paint Preview (lighting-preserving, zero AI drift)
/// 2. Erase Clutter / Object (AWS Bedrock Stability Erase Object)
class WallPaintPreviewScreen extends ConsumerStatefulWidget {
  const WallPaintPreviewScreen({super.key, this.initialHex});
  final String? initialHex;

  @override
  ConsumerState<WallPaintPreviewScreen> createState() =>
      _WallPaintPreviewScreenState();
}

class _WallPaintPreviewScreenState
    extends ConsumerState<WallPaintPreviewScreen> {
  final ImagePicker _picker = ImagePicker();
  final List<_BrushStroke> _strokes = [];
  _BrushStroke? _activeStroke;

  Uint8List? _roomBytes;
  String? _roomStorageKey;
  double _brushSize = 26;
  String _mode = 'paint'; // paint | erase
  String _finish = 'matte';
  late String _selectedHex =
      (widget.initialHex != null &&
              RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(widget.initialHex!))
          ? widget.initialHex!.toUpperCase()
          : '#D8CFC2';
  bool _busy = false;
  String? _beforeUrl;
  String? _afterUrl;
  String? _errorMsg;
  Size _canvasSize = const Size(320, 320);

  static const List<(String, String)> _starterSwatches = [
    ('Warm Ivory', '#F1ECE1'),
    ('Greige Sand', '#D8CFC2'),
    ('Sage Mist', '#6D8063'),
    ('Clay Blush', '#C79B85'),
    ('Slate Blue', '#6C8496'),
    ('Charcoal', '#4A4D4E'),
  ];

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source, imageQuality: 85);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() {
        _roomBytes = bytes;
        _roomStorageKey = null;
        _beforeUrl = null;
        _afterUrl = null;
        _errorMsg = null;
        _strokes.clear();
      });
    } catch (_) {
      setState(() => _errorMsg = 'Camera/gallery unavailable on this device.');
    }
  }

  Future<String> _uploadBytes(Uint8List bytes, String name, String mime) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        bytes,
        filename: name,
        contentType: DioMediaType.parse(mime),
      ),
    });
    final res = await ref
        .read(dioProvider)
        .post<Map<String, dynamic>>('/uploads', data: form);
    return res.data?['storage_key']?.toString() ?? '';
  }

  Future<Uint8List> _exportMaskPng() async {
    final w = _canvasSize.width.round().clamp(128, 1280);
    final h = _canvasSize.height.round().clamp(128, 1280);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(
      recorder,
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
    );
    // Black background = keep; White strokes = paint/erase
    canvas.drawRect(
      Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
      Paint()..color = const Color(0xFF000000),
    );
    final sx = w / _canvasSize.width;
    final sy = h / _canvasSize.height;
    for (final s in _strokes) {
      if (s.points.isEmpty) continue;
      final paint = Paint()
        ..color = const Color(0xFFFFFFFF)
        ..strokeWidth = s.radius * 2 * ((sx + sy) / 2)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.points.length == 1) {
        canvas.drawCircle(
          Offset(s.points.first.dx * sx, s.points.first.dy * sy),
          s.radius * ((sx + sy) / 2),
          Paint()..color = const Color(0xFFFFFFFF),
        );
      } else {
        final path = Path()
          ..moveTo(s.points.first.dx * sx, s.points.first.dy * sy);
        for (int i = 1; i < s.points.length; i++) {
          path.lineTo(s.points[i].dx * sx, s.points[i].dy * sy);
        }
        canvas.drawPath(path, paint);
      }
    }
    final img = await recorder.endRecording().toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Future<void> _applyPreview() async {
    if (_roomBytes == null || _strokes.isEmpty) {
      setState(() => _errorMsg = 'Upload a room photo and brush over the wall/object first.');
      return;
    }
    if (AppConfig.useMockData) {
      setState(() => _errorMsg = 'Switch to live backend to generate real wall paint previews.');
      return;
    }
    setState(() {
      _busy = true;
      _errorMsg = null;
    });
    try {
      _roomStorageKey ??= await _uploadBytes(_roomBytes!, 'room.jpg', 'image/jpeg');
      final maskPng = await _exportMaskPng();
      final maskKey = await _uploadBytes(maskPng, 'mask.png', 'image/png');
      final dio = ref.read(dioProvider);
      final res = _mode == 'paint'
          ? await dio.post<Map<String, dynamic>>(
              '/designs/paint-preview',
              data: {
                'reference_storage_key': _roomStorageKey,
                'mask_storage_key': maskKey,
                'hex_code': _selectedHex,
                'finish': _finish,
                'strength': 0.88,
              },
            )
          : await dio.post<Map<String, dynamic>>(
              '/designs/edit-masked',
              data: {
                'reference_storage_key': _roomStorageKey,
                'mask_storage_key': maskKey,
                'mode': 'erase',
              },
            );
      final data = res.data ?? {};
      final rawAfter = data['image_url']?.toString() ?? '';
      final rawBefore = data['source_image_url']?.toString() ?? '';
      final origin = Uri.parse(AppConfig.apiBaseUrl);
      String abs(String p) => p.startsWith('http')
          ? p
          : '${origin.scheme}://${origin.authority}$p';

      setState(() {
        _beforeUrl = rawBefore.isNotEmpty ? abs(rawBefore) : null;
        _afterUrl = rawAfter.isNotEmpty ? abs(rawAfter) : null;
        _busy = false;
      });
    } catch (e) {
      String msg = 'Preview failed. Please retry.';
      if (e is DioException && e.response?.data is Map) {
        final d = (e.response!.data as Map)['detail'];
        if (d is String) msg = d;
      }
      setState(() {
        _busy = false;
        _errorMsg = msg;
      });
    }
  }

  Color _colorFromHex(String hex) {
    final s = hex.trim();
    if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(s)) return const Color(0xFFD8CFC2);
    return Color(int.parse('FF${s.substring(1)}', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catalogPaints = (ref.watch(liveProductsProvider).valueOrNull ?? const [])
        .where((p) => p.category == 'Paints' && p.hexCode != null)
        .map((p) => (p.name, p.hexCode!.toUpperCase()))
        .toList();
    final swatches = [...catalogPaints, ..._starterSwatches];

    return Scaffold(
      backgroundColor: AppColors.primaryBg,
      appBar: AppBar(
        title: const Text('Wall Paint & Erase'),
        actions: [
          if (_afterUrl != null)
            TextButton(
              onPressed: () => setState(() => _afterUrl = null),
              child: const Text('Edit Mask'),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Simple 2-mode switch
          SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: 'paint',
                icon: Icon(Icons.format_paint_outlined, size: 17),
                label: Text('Exact Paint'),
              ),
              ButtonSegment(
                value: 'erase',
                icon: Icon(Icons.cleaning_services_outlined, size: 17),
                label: Text('Erase Object'),
              ),
            ],
            selected: {_mode},
            onSelectionChanged: (s) => setState(() => _mode = s.first),
          ),
          const SizedBox(height: 12),

          if (_afterUrl != null && _beforeUrl != null) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              child: BeforeAfterSlider(
                beforeUrl: _beforeUrl!,
                afterUrl: _afterUrl!,
                height: 310,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _mode == 'paint'
                  ? 'Drag slider to compare. Real room shadows preserved — still test a physical swatch in natural daylight.'
                  : 'Drag slider to verify only the brushed item was removed.',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ] else if (_roomBytes == null) ...[
            Container(
              height: 250,
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.format_paint_outlined,
                    size: 40,
                    color: AppColors.primaryAccent,
                  ),
                  const SizedBox(height: 10),
                  Text('Pick a room photo to begin',
                      style: theme.textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Brush only the wall or object you want to change.',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      ElevatedButton.icon(
                        onPressed: () => _pickPhoto(ImageSource.camera),
                        icon: const Icon(Icons.camera_alt_outlined, size: 17),
                        label: const Text('Camera'),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: () => _pickPhoto(ImageSource.gallery),
                        icon: const Icon(Icons.photo_library_outlined, size: 17),
                        label: const Text('Gallery'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ] else ...[
            // Interactive finger-paint brush canvas
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  _canvasSize = Size(constraints.maxWidth, 310);
                  return SizedBox(
                    width: _canvasSize.width,
                    height: 310,
                    child: GestureDetector(
                      onPanStart: (d) {
                        final s = _BrushStroke([d.localPosition], _brushSize);
                        setState(() {
                          _activeStroke = s;
                          _strokes.add(s);
                        });
                      },
                      onPanUpdate: (d) {
                        setState(() {
                          _activeStroke?.points.add(d.localPosition);
                        });
                      },
                      onPanEnd: (_) => _activeStroke = null,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(_roomBytes!, fit: BoxFit.cover),
                          CustomPaint(
                            painter: _MaskOverlayPainter(
                              strokes: _strokes,
                              previewColor: _mode == 'paint'
                                  ? _colorFromHex(_selectedHex)
                                      .withValues(alpha: 0.45)
                                  : Colors.redAccent.withValues(alpha: 0.45),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Text('Brush', style: TextStyle(fontSize: 12)),
                Expanded(
                  child: Slider(
                    min: 10,
                    max: 52,
                    value: _brushSize,
                    onChanged: (v) => setState(() => _brushSize = v),
                  ),
                ),
                IconButton(
                  tooltip: 'Undo',
                  onPressed: _strokes.isNotEmpty
                      ? () => setState(() => _strokes.removeLast())
                      : null,
                  icon: const Icon(Icons.undo_rounded, size: 20),
                ),
                IconButton(
                  tooltip: 'Clear mask',
                  onPressed: _strokes.isNotEmpty
                      ? () => setState(() => _strokes.clear())
                      : null,
                  icon: const Icon(Icons.delete_outline, size: 20),
                ),
              ],
            ),
          ],

          if (_mode == 'paint') ...[
            const SizedBox(height: 10),
            Text('Select Shade ($_selectedHex)',
                style: theme.textTheme.titleSmall),
            const SizedBox(height: 8),
            SizedBox(
              height: 62,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: swatches.length,
                separatorBuilder: (_, __) => const SizedBox(width: 10),
                itemBuilder: (context, idx) {
                  final (label, hex) = swatches[idx];
                  final selected = _selectedHex == hex;
                  return InkWell(
                    onTap: () => setState(() => _selectedHex = hex),
                    child: Column(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _colorFromHex(hex),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: selected
                                  ? AppColors.primaryAccent
                                  : AppColors.borderSubtle,
                              width: selected ? 3 : 1,
                            ),
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          label.split(' ').first,
                          style: const TextStyle(fontSize: 10),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: ['matte', 'eggshell', 'satin']
                  .map((f) => ChoiceChip(
                        label: Text(f.toUpperCase(),
                            style: const TextStyle(fontSize: 11)),
                        selected: _finish == f,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _finish = f),
                      ))
                  .toList(),
            ),
          ],

          if (_errorMsg != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorMsg!,
              style: const TextStyle(color: AppColors.error, fontSize: 12.5),
            ),
          ],
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: _busy ? null : _applyPreview,
            icon: _busy
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Icon(
                    _mode == 'paint'
                        ? Icons.format_paint_rounded
                        : Icons.auto_fix_high_rounded,
                    size: 18,
                  ),
            label: Text(
              _busy
                  ? 'Applying...'
                  : (_mode == 'paint'
                      ? 'Preview Exact Paint Color'
                      : 'Erase Selected Object'),
            ),
          ),
        ],
      ),
    );
  }
}

class _MaskOverlayPainter extends CustomPainter {
  _MaskOverlayPainter({required this.strokes, required this.previewColor});
  final List<_BrushStroke> strokes;
  final Color previewColor;

  @override
  void paint(Canvas canvas, Size size) {
    for (final s in strokes) {
      if (s.points.isEmpty) continue;
      final paint = Paint()
        ..color = previewColor
        ..strokeWidth = s.radius * 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..style = PaintingStyle.stroke;
      if (s.points.length == 1) {
        canvas.drawCircle(
          s.points.first,
          s.radius,
          Paint()..color = previewColor,
        );
      } else {
        final path = Path()..moveTo(s.points.first.dx, s.points.first.dy);
        for (int i = 1; i < s.points.length; i++) {
          path.lineTo(s.points[i].dx, s.points[i].dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MaskOverlayPainter oldDelegate) => true;
}
