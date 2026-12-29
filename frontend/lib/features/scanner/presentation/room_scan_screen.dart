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
import '../models/room_scan_models.dart';
import '../services/room_scan_channel.dart';
import 'room_3d_preview.dart';

/// Option C Room Scanner: detects real Android ARCore / iPhone LiDAR capability,
/// supports guided 4-wall photo capture with exact door/window openings, shows
/// a live 60fps interactive 3D & Floor Plan preview, and saves to PostgreSQL.
class RoomScanScreen extends ConsumerStatefulWidget {
  const RoomScanScreen({super.key});

  @override
  ConsumerState<RoomScanScreen> createState() => _RoomScanScreenState();
}

class _RoomScanScreenState extends ConsumerState<RoomScanScreen> {
  final ImagePicker _picker = ImagePicker();
  final _typeCtrl = TextEditingController(text: 'Living Room');
  final _lenCtrl = TextEditingController(text: '12');
  final _widCtrl = TextEditingController(text: '10');
  final _heiCtrl = TextEditingController(text: '9.5');
  final _hexCtrl = TextEditingController(text: '#EDE6DA');

  ScanCapabilities _caps = ScanCapabilities.fallback;
  String _sensorUsed = 'guided_4wall';
  bool _saving = false;
  int _activeWallIdx = 0;
  List<PlacedFurnitureItem> _furniture = const [];
  final Map<String, ui.Image> _wallImages = {};

  late List<ScannedWall> _walls = const [
    ScannedWall(
      label: 'North',
      lengthFt: 12,
      openings: [
        ScannedOpening(openingType: 'window', widthFt: 4, heightFt: 4, offsetFt: 4),
      ],
    ),
    ScannedWall(label: 'East', lengthFt: 10),
    ScannedWall(
      label: 'South',
      lengthFt: 12,
      openings: [
        ScannedOpening(openingType: 'door', widthFt: 3, heightFt: 7, offsetFt: 1),
      ],
    ),
    ScannedWall(label: 'West', lengthFt: 10),
  ];

  @override
  void initState() {
    super.initState();
    _initFromExisting();
    _detectCapabilities();
  }

  void _initFromExisting() {
    final ctx = ref.read(chatControllerProvider).roomContext;
    if (ctx == null) return;
    if (ctx['room_type'] != null) _typeCtrl.text = ctx['room_type'].toString();
    if (ctx['length_ft'] != null) _lenCtrl.text = ctx['length_ft'].toString();
    if (ctx['width_ft'] != null) _widCtrl.text = ctx['width_ft'].toString();
    if (ctx['height_ft'] != null) _heiCtrl.text = ctx['height_ft'].toString();
    final finish = ctx['wall_finish']?.toString() ?? '';
    if (RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(finish)) _hexCtrl.text = finish;
    final rawWalls = ctx['walls'];
    if (rawWalls is List && rawWalls.length == 4) {
      _walls = rawWalls.whereType<Map<String, dynamic>>().map((w) {
        final ops = (w['openings'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .map((o) => ScannedOpening(
                  openingType: o['opening_type']?.toString() ?? 'door',
                  widthFt: (o['width_ft'] as num?)?.toDouble() ?? 3,
                  heightFt: (o['height_ft'] as num?)?.toDouble() ?? 7,
                  offsetFt: (o['offset_ft'] as num?)?.toDouble() ?? 1,
                ))
            .toList();
        return ScannedWall(
          label: w['label']?.toString() ?? 'Wall',
          lengthFt: (w['length_ft'] as num?)?.toDouble() ?? 10,
          confirmed: w['confirmed'] == true,
          imageStorageKey: w['image_storage_key']?.toString(),
          openings: ops,
        );
      }).toList();
    } else {
      _syncWallLengths();
    }
    final rawFurn = ctx['placed_furniture'];
    if (rawFurn is List) {
      _furniture = rawFurn.whereType<Map<String, dynamic>>().map((f) {
        return PlacedFurnitureItem(
          id: 'pf-${DateTime.now().microsecondsSinceEpoch}-${f['name']}',
          productId: f['product_id']?.toString(),
          name: f['name']?.toString() ?? 'Item',
          widthFt: (f['width_ft'] as num?)?.toDouble() ?? 3,
          depthFt: (f['depth_ft'] as num?)?.toDouble() ?? 2,
          heightFt: (f['height_ft'] as num?)?.toDouble() ?? 2.5,
          xFt: (f['x_ft'] as num?)?.toDouble() ?? 0.5,
          zFt: (f['z_ft'] as num?)?.toDouble() ?? 0.5,
          colorHex: f['color_hex']?.toString(),
          rotated: f['rotated'] == true,
        );
      }).toList();
    }
  }

  Future<void> _detectCapabilities() async {
    final c = await RoomScanChannel.checkCapabilities();
    if (mounted) setState(() => _caps = c);
  }

  Future<void> _runArCoreMeasure() async {
    final res = await RoomScanChannel.startNativeScan();
    if (res == null || !mounted) return;
    final l = (res['lengthFt'] as num?)?.toDouble() ?? 0;
    final w = (res['widthFt'] as num?)?.toDouble() ?? 0;
    final h = (res['heightFt'] as num?)?.toDouble() ?? 0;
    setState(() {
      _sensorUsed = res['sensorType']?.toString() ?? 'arcore_depth';
      if (l >= 3) _lenCtrl.text = l.toStringAsFixed(1);
      if (w >= 3) _widCtrl.text = w.toStringAsFixed(1);
      if (h >= 6) _heiCtrl.text = h.toStringAsFixed(1);
    });
    _syncWallLengths();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'ARCore measured ${l.toStringAsFixed(1)}×${w.toStringAsFixed(1)} ft'
          '${h >= 6 ? "×${h.toStringAsFixed(1)} ft" : ""}.',
        ),
      ),
    );
  }

  void _addFurnitureSheet() {
    final products = ref.read(liveProductsProvider).valueOrNull ?? const [];
    final nameCtrl = TextEditingController(text: 'Sofa');
    final wCtrl = TextEditingController(text: '200');
    final dCtrl = TextEditingController(text: '85');
    final hCtrl = TextEditingController(text: '80');
    final colCtrl = TextEditingController(text: '#9C724A');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        final bottom = MediaQuery.of(ctx).viewInsets.bottom;
        return SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Place Furniture in 3D',
                    style: Theme.of(ctx).textTheme.titleMedium),
                if (products.where((p) => p.widthCm != null && p.depthCm != null).isNotEmpty) ...[
                  const SizedBox(height: 8),
                  const Text('From live catalog:', style: TextStyle(fontSize: 11.5)),
                  const SizedBox(height: 6),
                  SizedBox(
                    height: 36,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: products
                          .where((p) => p.widthCm != null && p.depthCm != null)
                          .map((p) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: ActionChip(
                                  label: Text(
                                    '${p.name} (${p.widthCm!.round()}×${p.depthCm!.round()}cm)',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _furniture = [
                                        ..._furniture,
                                        PlacedFurnitureItem(
                                          id: 'pf-${DateTime.now().microsecondsSinceEpoch}',
                                          productId: p.id,
                                          name: p.name,
                                          widthFt: (p.widthCm! / 30.48),
                                          depthFt: (p.depthCm! / 30.48),
                                          heightFt: ((p.heightCm ?? 75) / 30.48),
                                          xFt: 0.5,
                                          zFt: 0.5,
                                          colorHex: p.hexCode,
                                        ),
                                      ];
                                    });
                                    Navigator.pop(ctx);
                                  },
                                ),
                              ))
                          .toList(),
                    ),
                  ),
                  const Divider(height: 20),
                ],
                const SizedBox(height: 6),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Item Name'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: wCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'W (cm)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: dCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'D (cm)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: hCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'H (cm)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: colCtrl,
                  decoration: const InputDecoration(labelText: 'Color Hex (#RRGGBB)'),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      final wCm = double.tryParse(wCtrl.text.trim()) ?? 100;
                      final dCm = double.tryParse(dCtrl.text.trim()) ?? 50;
                      final hCm = double.tryParse(hCtrl.text.trim()) ?? 75;
                      setState(() {
                        _furniture = [
                          ..._furniture,
                          PlacedFurnitureItem(
                            id: 'pf-${DateTime.now().microsecondsSinceEpoch}',
                            name: nameCtrl.text.trim().isEmpty
                                ? 'Item'
                                : nameCtrl.text.trim(),
                            widthFt: (wCm / 30.48).clamp(0.4, 25),
                            depthFt: (dCm / 30.48).clamp(0.4, 25),
                            heightFt: (hCm / 30.48).clamp(0.2, 12),
                            xFt: 0.5,
                            zFt: 0.5,
                            colorHex: colCtrl.text.trim(),
                          ),
                        ];
                      });
                      Navigator.pop(ctx);
                    },
                    child: const Text('Add to 3D Room'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  double get _lengthFt => (double.tryParse(_lenCtrl.text.trim()) ?? 12).clamp(3, 60);
  double get _widthFt => (double.tryParse(_widCtrl.text.trim()) ?? 10).clamp(3, 60);
  double get _heightFt => (double.tryParse(_heiCtrl.text.trim()) ?? 9.5).clamp(6, 20);

  void _syncWallLengths() {
    setState(() {
      _walls = [
        _walls[0].copyWith(lengthFt: _lengthFt),
        _walls[1].copyWith(lengthFt: _widthFt),
        _walls[2].copyWith(lengthFt: _lengthFt),
        _walls[3].copyWith(lengthFt: _widthFt),
      ];
    });
  }

  double get _netPaintableSqft {
    final gross = 2 * (_lengthFt + _widthFt) * _heightFt;
    final opArea = _walls.fold(0.0, (s, w) => s + w.openingsAreaSqft);
    return (gross - opArea.clamp(0.0, gross * 0.65)).clamp(0.0, gross);
  }

  Future<void> _captureWallPhoto(int idx) async {
    try {
      final file =
          await _picker.pickImage(source: ImageSource.camera, imageQuality: 82);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      ui.Image? decoded;
      try {
        final codec = await ui.instantiateImageCodec(bytes, targetWidth: 720);
        final frame = await codec.getNextFrame();
        decoded = frame.image;
      } catch (_) {}
      String? storageKey;
      if (!AppConfig.useMockData) {
        final form = FormData.fromMap({
          'file': MultipartFile.fromBytes(
            bytes,
            filename: '${_walls[idx].label.toLowerCase()}_wall.jpg',
            contentType: DioMediaType.parse('image/jpeg'),
          ),
        });
        final res = await ref
            .read(dioProvider)
            .post<Map<String, dynamic>>('/uploads', data: form);
        storageKey = res.data?['storage_key']?.toString();
      }
      setState(() {
        final copy = [..._walls];
        copy[idx] = copy[idx].copyWith(
          confirmed: true,
          imageStorageKey: storageKey,
        );
        _walls = copy;
        if (decoded != null) {
          _wallImages[_walls[idx].label] = decoded;
        }
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${_walls[idx].label} wall confirmed!')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Camera unavailable — you can still toggle wall confirmed manually.'),
          ),
        );
      }
    }
  }

  void _addOpeningDialog(int idx) {
    String type = 'window';
    final wCtrl = TextEditingController(text: '4');
    final hCtrl = TextEditingController(text: '4');
    final offCtrl = TextEditingController(text: '2');
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          final bottom = MediaQuery.of(ctx).viewInsets.bottom;
          return SafeArea(
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Add Door / Window on ${_walls[idx].label} Wall',
                      style: Theme.of(ctx).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    'Stand facing this wall. "Offset" is how far the door/window starts from the left corner.',
                    style: Theme.of(ctx).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    children: ['door', 'window', 'arch']
                        .map((t) => ChoiceChip(
                              label: Text(t.toUpperCase()),
                              selected: type == t,
                              onSelected: (_) {
                                setLocal(() {
                                  type = t;
                                  if (t == 'door') {
                                    wCtrl.text = '3';
                                    hCtrl.text = '7';
                                  } else {
                                    wCtrl.text = '4';
                                    hCtrl.text = '4';
                                  }
                                });
                              },
                            ))
                        .toList(),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: wCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Width (ft)',
                            helperText: 'Door ~3, Window ~4',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: hCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Height (ft)',
                            helperText: 'Door ~7, Window ~4',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: offCtrl,
                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'From Left (ft)',
                            helperText: 'Left corner gap',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        final ow = double.tryParse(wCtrl.text.trim()) ?? 3;
                        final oh = double.tryParse(hCtrl.text.trim()) ?? 4;
                        final oo = double.tryParse(offCtrl.text.trim()) ?? 0;
                        setState(() {
                          final copy = [..._walls];
                          copy[idx] = copy[idx].copyWith(
                            openings: [
                              ...copy[idx].openings,
                              ScannedOpening(
                                openingType: type,
                                widthFt: ow.clamp(0.5, 25),
                                heightFt: oh.clamp(0.5, 18),
                                offsetFt: oo.clamp(0, _walls[idx].lengthFt),
                              ),
                            ],
                          );
                          _walls = copy;
                        });
                        Navigator.pop(ctx);
                      },
                      child: const Text('Add Opening'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _saveScan() async {
    setState(() => _saving = true);
    final hex = RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(_hexCtrl.text.trim())
        ? _hexCtrl.text.trim().toUpperCase()
        : null;
    final payload = RoomScanResult(
      roomType: _typeCtrl.text.trim().isEmpty ? 'Room' : _typeCtrl.text.trim(),
      sensorType: _caps.recommendedSensorType == 'roomplan_lidar'
          ? 'roomplan_lidar'
          : _sensorUsed,
      lengthFt: _lengthFt,
      widthFt: _widthFt,
      heightFt: _heightFt,
      walls: _walls,
      placedFurniture: _furniture,
      wallHexColor: hex,
    );

    final ok = await ref
        .read(chatControllerProvider.notifier)
        .saveRoomScan(payload.toJson());
    setState(() => _saving = false);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? '3D Room Scan saved · Net wall ${_netPaintableSqft.round()} sqft.'
              : 'Saved locally (backend sync will retry online).',
        ),
      ),
    );
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _typeCtrl.dispose();
    _lenCtrl.dispose();
    _widCtrl.dispose();
    _heiCtrl.dispose();
    _hexCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final activeWall = _walls[_activeWallIdx];
    final confirmedCount = _walls.where((w) => w.confirmed).length;

    return Scaffold(
      backgroundColor: AppColors.primaryBg,
      appBar: AppBar(title: const Text('3D Room Scan')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Honest hardware capability pill
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _caps.hasLiDAR || _caps.depthApiSupported
                  ? AppColors.sageTint
                  : AppColors.warmTint,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            ),
            child: Row(
              children: [
                Icon(
                  _caps.hasLiDAR
                      ? Icons.view_in_ar_rounded
                      : (_caps.arCoreSupported
                          ? Icons.camera_alt_outlined
                          : Icons.straighten_rounded),
                  color: AppColors.primaryAccent,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_caps.badgeLabel, style: theme.textTheme.titleSmall),
                      Text(_caps.statusMessage,
                          style: theme.textTheme.bodySmall?.copyWith(fontSize: 11)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Interactive 3D / Plan preview (with live photo-textured walls!)
          Room3DPreview(
            lengthFt: _lengthFt,
            widthFt: _widthFt,
            heightFt: _heightFt,
            walls: _walls,
            placedFurniture: _furniture,
            wallHexColor: _hexCtrl.text,
            wallImages: _wallImages,
            height: 255,
          ),
          if (_caps.arCoreSupported) ...[
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _runArCoreMeasure,
                icon: const Icon(Icons.view_in_ar_rounded, size: 18),
                label: const Text('Measure Corners with ARCore Camera'),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            'Floor: ${(_lengthFt * _widthFt).round()} sqft · Exact paintable wall: ~${_netPaintableSqft.round()} sqft · $confirmedCount/4 walls confirmed',
            style: theme.textTheme.labelMedium
                ?.copyWith(color: AppColors.primaryAccent),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),

          // Room dimensions + wall tint
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _typeCtrl,
                  decoration: const InputDecoration(labelText: 'Room Type'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _hexCtrl,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(labelText: 'Wall Hex'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _lenCtrl,
                  onChanged: (_) => _syncWallLengths(),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Length (ft)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _widCtrl,
                  onChanged: (_) => _syncWallLengths(),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Width (ft)'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _heiCtrl,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Height (ft)'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Wall selector tabs (North / East / South / West)
          Text(
            'Tap each wall to add a full-wall photo and exact doors/windows (solid green = confirmed, dashed gray = assumed):',
            style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
          ),
          const SizedBox(height: 8),
          Row(
            children: List.generate(4, (i) {
              final w = _walls[i];
              final sel = i == _activeWallIdx;
              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(right: i < 3 ? 6 : 0),
                  child: ChoiceChip(
                    showCheckmark: false,
                    label: Text(
                      '${w.label}${w.confirmed ? " ✓" : ""}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    selected: sel,
                    onSelected: (_) => setState(() => _activeWallIdx = i),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),

          // Selected wall card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              boxShadow: AppTokens.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${activeWall.label} Wall (${activeWall.lengthFt.toStringAsFixed(1)} ft)',
                      style: theme.textTheme.titleSmall,
                    ),
                    TextButton.icon(
                      onPressed: () => _captureWallPhoto(_activeWallIdx),
                      icon: const Icon(Icons.photo_camera_outlined, size: 17),
                      label: Text(
                        activeWall.confirmed ? 'Retake' : 'Photo',
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text(
                    'Mark wall confirmed (exact layout)',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  subtitle: const Text(
                    'Turn ON after photographing or measuring this wall. Leave OFF if assumed.',
                    style: TextStyle(fontSize: 11),
                  ),
                  value: activeWall.confirmed,
                  onChanged: (v) {
                    setState(() {
                      final copy = [..._walls];
                      copy[_activeWallIdx] = copy[_activeWallIdx].copyWith(confirmed: v);
                      _walls = copy;
                    });
                  },
                ),
                const Divider(),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Doors & Windows', style: theme.textTheme.labelMedium),
                    TextButton.icon(
                      onPressed: () => _addOpeningDialog(_activeWallIdx),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                if (activeWall.openings.isEmpty)
                  Text(
                    'No openings on this wall (full wall area counted).',
                    style: theme.textTheme.bodySmall,
                  )
                else
                  ...activeWall.openings.asMap().entries.map((e) {
                    final op = e.value;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(
                        op.openingType == 'window'
                            ? Icons.window_outlined
                            : Icons.door_front_door_outlined,
                        size: 18,
                      ),
                      title: Text(
                        '${op.openingType.toUpperCase()} · ${op.widthFt}×${op.heightFt} ft',
                        style: const TextStyle(fontSize: 12.5),
                      ),
                      subtitle: Text(
                        'Offset ${op.offsetFt} ft from corner · -${op.areaSqft.toStringAsFixed(0)} sqft',
                        style: const TextStyle(fontSize: 11),
                      ),
                      trailing: IconButton(
                        icon: const Icon(Icons.close_rounded, size: 17),
                        onPressed: () {
                          setState(() {
                            final ops = [...activeWall.openings]..removeAt(e.key);
                            final copy = [..._walls];
                            copy[_activeWallIdx] =
                                copy[_activeWallIdx].copyWith(openings: ops);
                            _walls = copy;
                          });
                        },
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 14),
          // Placed Furniture in 3D section with live collision check
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              boxShadow: AppTokens.cardShadow,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('3D Furniture Layout', style: theme.textTheme.titleSmall),
                    TextButton.icon(
                      onPressed: _addFurnitureSheet,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Place Item'),
                    ),
                  ],
                ),
                if (_furniture.isEmpty)
                  Text(
                    'Add catalog or custom furniture to verify exact fit & collisions in 3D.',
                    style: theme.textTheme.bodySmall,
                  )
                else
                  ..._furniture.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final f = entry.value;
                    final oob = f.isOutOfBounds(_lengthFt, _widthFt, _heightFt);
                    final overlap = _furniture.asMap().entries.any(
                        (o) => o.key != idx && f.overlaps(o.value));
                    final hasIssue = oob || overlap;
                    return Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  '${f.name} · ${f.effWidth.toStringAsFixed(1)}×${f.effDepth.toStringAsFixed(1)} ft'
                                  '${hasIssue ? " (FIT ISSUE)" : " (Fits)"}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: hasIssue
                                        ? AppColors.error
                                        : AppColors.primaryAccent,
                                  ),
                                ),
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Rotate 90°',
                                icon: const Icon(Icons.rotate_90_degrees_cw, size: 18),
                                onPressed: () {
                                  setState(() {
                                    final copy = [..._furniture];
                                    copy[idx] = f.copyWith(rotated: !f.rotated);
                                    _furniture = copy;
                                  });
                                },
                              ),
                              IconButton(
                                visualDensity: VisualDensity.compact,
                                icon: const Icon(Icons.delete_outline, size: 18),
                                onPressed: () {
                                  setState(() {
                                    _furniture = [..._furniture]..removeAt(idx);
                                  });
                                },
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              const Text('X', style: TextStyle(fontSize: 11)),
                              Expanded(
                                child: Slider(
                                  min: 0,
                                  max: (_lengthFt - f.effWidth).clamp(0.1, _lengthFt),
                                  value: f.xFt.clamp(
                                    0,
                                    (_lengthFt - f.effWidth).clamp(0.1, _lengthFt),
                                  ),
                                  onChanged: (v) {
                                    setState(() {
                                      final copy = [..._furniture];
                                      copy[idx] = f.copyWith(xFt: v);
                                      _furniture = copy;
                                    });
                                  },
                                ),
                              ),
                              const Text('Z', style: TextStyle(fontSize: 11)),
                              Expanded(
                                child: Slider(
                                  min: 0,
                                  max: (_widthFt - f.effDepth).clamp(0.1, _widthFt),
                                  value: f.zFt.clamp(
                                    0,
                                    (_widthFt - f.effDepth).clamp(0.1, _widthFt),
                                  ),
                                  onChanged: (v) {
                                    setState(() {
                                      final copy = [..._furniture];
                                      copy[idx] = f.copyWith(zFt: v);
                                      _furniture = copy;
                                    });
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  }),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: _saving ? null : _saveScan,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(_saving ? 'Saving Scan...' : 'Save 3D Room Scan'),
          ),
        ],
      ),
    );
  }
}
