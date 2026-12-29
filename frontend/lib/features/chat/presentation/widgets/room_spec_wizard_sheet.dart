import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';

/// Friendly 3-step Guided Room Spec wizard that explains what every field and
/// tool means, provides room-size presets & tile-counting tips, lets users add
/// a full-wall photo directly, and previews exact paintable area live.
class RoomSpecWizardSheet extends StatefulWidget {
  const RoomSpecWizardSheet({
    super.key,
    required this.initial,
    required this.onSave,
    required this.onAttachPhoto,
  });

  final Map<String, dynamic> initial;
  final Future<void> Function(Map<String, dynamic> spec) onSave;
  final void Function(Uint8List bytes, String filename, String mime) onAttachPhoto;

  @override
  State<RoomSpecWizardSheet> createState() => _RoomSpecWizardSheetState();
}

class _RoomSpecWizardSheetState extends State<RoomSpecWizardSheet> {
  final ImagePicker _picker = ImagePicker();
  bool _quickMode = true; // Default: zero-jargon relative sizing!
  String _selectedRelativeKey = 'standard';
  int _step = 0; // 0: Room & Tools | 1: Size | 2: Openings & Photo
  bool _useMeters = false;
  bool _saving = false;
  String? _photoLabel;
  Uint8List? _photoBytes;

  static const List<({String key, String title, String anchor, double lFt, double wFt, IconData icon})>
      _relativeSizes = [
    (
      key: 'cozy',
      title: 'Cozy / Small',
      anchor: 'Fits a single bed or study desk + chair',
      lFt: 9,
      wFt: 8,
      icon: Icons.desk_outlined,
    ),
    (
      key: 'standard',
      title: 'Standard Room',
      anchor: 'Fits a queen bed + walking space',
      lFt: 11,
      wFt: 10,
      icon: Icons.bed_outlined,
    ),
    (
      key: 'spacious',
      title: 'Master / Living',
      anchor: 'Fits a 3-seater sofa + coffee table',
      lFt: 14,
      wFt: 12,
      icon: Icons.weekend_outlined,
    ),
    (
      key: 'hall',
      title: 'Open Hall',
      anchor: 'Fits sofa + 4-seater dining together',
      lFt: 18,
      wFt: 14,
      icon: Icons.living_outlined,
    ),
  ];

  late String _roomType;
  late final TextEditingController _customTypeCtrl;
  late final TextEditingController _lenCtrl;
  late final TextEditingController _widCtrl;
  late final TextEditingController _heiCtrl;
  late int _doors;
  late int _windows;

  static const List<String> _roomTypes = [
    'Living Room',
    'Bedroom',
    'Study Corner',
    'Kitchen',
    'Pooja Corner',
    'Dining',
    'Balcony',
  ];

  static const List<(String, double, double)> _sizePresetsFt = [
    ('Small', 10, 9),
    ('Medium', 12, 10),
    ('Large', 16, 12),
    ('Hall', 18, 14),
  ];

  @override
  void initState() {
    super.initState();
    final existingType = widget.initial['room_type']?.toString().trim() ?? '';
    _roomType = existingType.isEmpty ? 'Living Room' : existingType;
    _customTypeCtrl = TextEditingController(
      text: _roomTypes.contains(_roomType) ? '' : _roomType,
    );
    _lenCtrl = TextEditingController(
      text: widget.initial['length_ft']?.toString() ?? '12',
    );
    _widCtrl = TextEditingController(
      text: widget.initial['width_ft']?.toString() ?? '10',
    );
    _heiCtrl = TextEditingController(
      text: widget.initial['height_ft']?.toString() ?? '9.5',
    );
    _doors = (widget.initial['door_count'] as num?)?.toInt() ?? 1;
    _windows = (widget.initial['window_count'] as num?)?.toInt() ?? 1;
  }

  @override
  void dispose() {
    _customTypeCtrl.dispose();
    _lenCtrl.dispose();
    _widCtrl.dispose();
    _heiCtrl.dispose();
    super.dispose();
  }

  double get _unitToFt => _useMeters ? 3.28084 : 1.0;

  double? get _lengthFt {
    final v = double.tryParse(_lenCtrl.text.trim());
    return (v != null && v > 0) ? (v * _unitToFt) : null;
  }

  double? get _widthFt {
    final v = double.tryParse(_widCtrl.text.trim());
    return (v != null && v > 0) ? (v * _unitToFt) : null;
  }

  double get _heightFt {
    final v = double.tryParse(_heiCtrl.text.trim());
    return (v != null && v > 0) ? (v * _unitToFt) : 9.5;
  }

  void _toggleUnit(bool meters) {
    if (meters == _useMeters) return;
    final factor = meters ? (1 / 3.28084) : 3.28084;
    String conv(TextEditingController c) {
      final v = double.tryParse(c.text.trim());
      if (v == null || v <= 0) return c.text;
      return (v * factor).toStringAsFixed(1);
    }

    setState(() {
      _lenCtrl.text = conv(_lenCtrl);
      _widCtrl.text = conv(_widCtrl);
      _heiCtrl.text = conv(_heiCtrl);
      _useMeters = meters;
    });
  }

  void _applyPreset(double lFt, double wFt) {
    final f = _useMeters ? (1 / 3.28084) : 1.0;
    setState(() {
      _lenCtrl.text = (lFt * f).toStringAsFixed(_useMeters ? 1 : 0);
      _widCtrl.text = (wFt * f).toStringAsFixed(_useMeters ? 1 : 0);
    });
  }

  Future<void> _pickWallPhoto(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source, imageQuality: 85);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final lower = file.name.toLowerCase();
      final mime = lower.endsWith('.png')
          ? 'image/png'
          : lower.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      widget.onAttachPhoto(bytes, file.name, mime);
      setState(() {
        _photoBytes = bytes;
        _photoLabel = file.name;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Camera/gallery unavailable on this device.'),
        ),
      );
    }
  }

  Future<void> _submit({bool isRelative = false}) async {
    final l = _lengthFt;
    final w = _widthFt;
    if (l == null || w == null || l <= 2 || w <= 2) {
      setState(() {
        _quickMode = false;
        _step = 1;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter valid Length and Width for your room.'),
        ),
      );
      return;
    }
    final customName = _customTypeCtrl.text.trim();
    final finalRoomType = customName.isNotEmpty ? customName : _roomType;
    setState(() => _saving = true);
    await widget.onSave({
      'room_type': finalRoomType,
      'length_ft': double.parse(l.toStringAsFixed(1)),
      'width_ft': double.parse(w.toStringAsFixed(1)),
      'height_ft': double.parse(_heightFt.clamp(6, 22).toStringAsFixed(1)),
      'door_count': _doors,
      'window_count': _windows,
      if (isRelative) 'dimensions_source': 'relative_estimate',
      if (isRelative) 'dimensions_confidence': 'medium',
    });
    if (mounted) Navigator.pop(context);
  }

  Widget _buildQuickRelativeBody(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'No tape measure needed — just pick what feels closest. We\'ll keep furniture safely sized and flag it as approximate.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        Text('Room type', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: _roomTypes.map((t) {
            final sel = _roomType == t;
            return ChoiceChip(
              label: Text(t),
              selected: sel,
              showCheckmark: false,
              onSelected: (_) => setState(() {
                _roomType = t;
                _customTypeCtrl.clear();
              }),
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        Text('How big does it feel?', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        ..._relativeSizes.map((opt) {
          final sel = _selectedRelativeKey == opt.key;
          return InkWell(
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            onTap: () {
              setState(() {
                _selectedRelativeKey = opt.key;
                _useMeters = false;
                _lenCtrl.text = opt.lFt.toStringAsFixed(0);
                _widCtrl.text = opt.wFt.toStringAsFixed(0);
              });
            },
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: sel ? AppColors.sageTint : AppColors.cardBg,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                border: Border.all(
                  color: sel ? AppColors.primaryAccent : AppColors.borderSubtle,
                  width: sel ? 1.4 : 0.8,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    opt.icon,
                    color: sel
                        ? AppColors.primaryAccent
                        : AppColors.textSecondary,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(opt.title, style: theme.textTheme.titleSmall),
                        Text(opt.anchor, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  Text(
                    '~${opt.lFt.toInt()}×${opt.wFt.toInt()} ft',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.primaryAccent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 8),
        Text('Ceiling height', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          children: [
            ('Normal (~9 ft)', '9'),
            ('Tall (~10.5 ft)', '10.5'),
            ('Very Tall (~12 ft)', '12'),
          ].map((pair) {
            final sel = _heiCtrl.text.trim() == pair.$2;
            return ChoiceChip(
              label: Text(pair.$1),
              selected: sel,
              showCheckmark: false,
              onSelected: (_) => setState(() {
                _useMeters = false;
                _heiCtrl.text = pair.$2;
              }),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        Text('Doors & windows', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            ChoiceChip(
              label: const Text('1 Door'),
              selected: _doors == 1,
              showCheckmark: false,
              onSelected: (_) => setState(() => _doors = 1),
            ),
            ChoiceChip(
              label: const Text('2+ Doors'),
              selected: _doors >= 2,
              showCheckmark: false,
              onSelected: (_) => setState(() => _doors = 2),
            ),
            ChoiceChip(
              label: const Text('No Window'),
              selected: _windows == 0,
              showCheckmark: false,
              onSelected: (_) => setState(() => _windows = 0),
            ),
            ChoiceChip(
              label: const Text('1 Window'),
              selected: _windows == 1,
              showCheckmark: false,
              onSelected: (_) => setState(() => _windows = 1),
            ),
            ChoiceChip(
              label: const Text('2+ / Balcony'),
              selected: _windows >= 2,
              showCheckmark: false,
              onSelected: (_) => setState(() => _windows = 2),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextButton.icon(
          onPressed: () => setState(() {
            _quickMode = false;
            _step = 1;
          }),
          icon: const Icon(Icons.straighten_rounded, size: 16),
          label: const Text('Know exact ft/m? Enter measurements →'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final maxH = MediaQuery.of(context).size.height * 0.86;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxH),
        child: Padding(
          padding: EdgeInsets.fromLTRB(20, 6, 20, 18 + bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header + mode toggle
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _quickMode ? 'Quick Room Size' : 'Exact Room Details',
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() {
                      _quickMode = !_quickMode;
                      if (!_quickMode) _step = 1;
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.sageTint,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        _quickMode ? 'Exact ft/m' : 'Quick Estimate',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryAccent,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (!_quickMode) ...[
                // Progress bar
                Row(
                  children: List.generate(3, (i) {
                    final active = i <= _step;
                    return Expanded(
                      child: Container(
                        height: 4,
                        margin: EdgeInsets.only(right: i < 2 ? 6 : 0),
                        decoration: BoxDecoration(
                          color: active
                              ? AppColors.primaryAccent
                              : AppColors.divider,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 14),
              ],

              // Scrollable body
              Flexible(
                child: SingleChildScrollView(
                  child: _quickMode
                      ? _buildQuickRelativeBody(theme)
                      : (_step == 0
                          ? _buildStepBasics(theme)
                          : (_step == 1
                              ? _buildStepSize(theme)
                              : _buildStepOpenings(theme))),
                ),
              ),
              const SizedBox(height: 14),

              // Bottom navigation buttons
              Row(
                children: [
                  if (!_quickMode && _step > 0) ...[
                    OutlinedButton(
                      onPressed: () => setState(() => _step--),
                      child: const Text('Back'),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    child: ElevatedButton(
                      onPressed: _saving
                          ? null
                          : () {
                              if (_quickMode) {
                                _submit(isRelative: true);
                              } else if (_step < 2) {
                                setState(() => _step++);
                              } else {
                                _submit(isRelative: false);
                              }
                            },
                      child: Text(
                        _saving
                            ? 'Saving...'
                            : (_quickMode
                                ? 'Save Approximate Size'
                                : (_step == 0
                                    ? 'Next: Room Size →'
                                    : (_step == 1
                                        ? 'Next: Doors & Photo →'
                                        : 'Save Room Details'))),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // STEP 1: Room type + crystal-clear explanation of the 2 power tools
  Widget _buildStepBasics(ThemeData theme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '1. Which room are we designing?',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 3),
        Text(
          'This helps Chaukath suggest realistic furniture sizes, paint quantities, and layouts.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _roomTypes.map((type) {
            final selected = _roomType == type && _customTypeCtrl.text.isEmpty;
            return ChoiceChip(
              label: Text(type),
              selected: selected,
              showCheckmark: false,
              onSelected: (_) {
                setState(() {
                  _roomType = type;
                  _customTypeCtrl.clear();
                });
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _customTypeCtrl,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'Or type another room (optional)',
            hintText: 'e.g. Kids Room, Home Office, Foyer',
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'Need a specialized tool instead?',
          style: theme.textTheme.labelMedium?.copyWith(
            color: AppColors.textSecondary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        _ToolExplainerCard(
          icon: Icons.view_in_ar_rounded,
          title: '3D Room Scan & Wall-by-Wall Sizes',
          description:
              'Add photos of each wall (North/East/South/West), exact door/window widths, and test real-size furniture in 3D.',
          onTap: () {
            Navigator.pop(context);
            context.push('/room-scan');
          },
        ),
        const SizedBox(height: 8),
        _ToolExplainerCard(
          icon: Icons.format_paint_outlined,
          title: 'Exact Wall Paint & Erase Object',
          description:
              'Brush directly over a wall to try true paint colors (real shadows preserved) or erase unwanted clutter.',
          onTap: () {
            Navigator.pop(context);
            context.push('/paint-preview');
          },
        ),
      ],
    );
  }

  // STEP 2: Visual room diagram + presets + friendly unit helpers
  Widget _buildStepSize(ThemeData theme) {
    final unit = _useMeters ? 'm' : 'ft';
    final l = double.tryParse(_lenCtrl.text.trim()) ?? 0;
    final w = double.tryParse(_widCtrl.text.trim()) ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                '2. Approximate room size',
                style: theme.textTheme.titleMedium,
              ),
            ),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                textStyle:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
              ),
              segments: const [
                ButtonSegment(value: false, label: Text('ft')),
                ButtonSegment(value: true, label: Text('m')),
              ],
              selected: {_useMeters},
              onSelectionChanged: (s) => _toggleUnit(s.first),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Visual illustrated rectangle showing Length vs Width clearly
        Container(
          height: 116,
          width: double.infinity,
          decoration: BoxDecoration(
            color: AppColors.secondaryBg.withValues(alpha: 0.6),
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: CustomPaint(
            painter: _DimensionGuidePainter(
              lengthLabel: 'Length: ${l > 0 ? l.toStringAsFixed(_useMeters ? 1 : 0) : "?"} $unit',
              widthLabel: 'Width: ${w > 0 ? w.toStringAsFixed(_useMeters ? 1 : 0) : "?"} $unit',
            ),
          ),
        ),
        const SizedBox(height: 10),

        Text(
          'Quick presets (tap if unsure):',
          style: theme.textTheme.labelSmall?.copyWith(fontSize: 11),
        ),
        const SizedBox(height: 6),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: _sizePresetsFt.map((p) {
            return ActionChip(
              label: Text(
                '${p.$1} (${p.$2.round()}×${p.$3.round()} ft)',
                style: const TextStyle(fontSize: 11.5),
              ),
              onPressed: () => _applyPreset(p.$2, p.$3),
            );
          }).toList(),
        ),
        const SizedBox(height: 12),

        _GuidedNumberField(
          controller: _lenCtrl,
          label: 'Length ($unit)',
          helper: 'Longest wall, measured corner to corner.',
          accentColor: AppColors.primaryAccent,
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 10),
        _GuidedNumberField(
          controller: _widCtrl,
          label: 'Width ($unit)',
          helper: 'Shorter wall next to it.',
          accentColor: AppColors.secondaryAccent,
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 10),
        _GuidedNumberField(
          controller: _heiCtrl,
          label: 'Ceiling Height ($unit)',
          helper: 'Most flats are 9–10 ft (2.9 m). Leave 9.5 ft if unsure.',
          accentColor: AppColors.textSecondary,
          onChanged: () => setState(() {}),
        ),
        const SizedBox(height: 10),

        // Friendly "no tape measure" trick
        Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: AppColors.warmTint,
            borderRadius: BorderRadius.circular(AppTokens.radiusSm),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.lightbulb_outline_rounded,
                size: 16,
                color: AppColors.secondaryAccent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'No tape measure? Count your floor tiles! One standard 2×2 ft tile = 2 ft (6 tiles across ≈ 12 ft).',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.secondaryAccent,
                    fontSize: 11.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // STEP 3: Doors/windows + full-wall photo + live paint/area summary
  Widget _buildStepOpenings(ThemeData theme) {
    final l = _lengthFt ?? 12;
    final w = _widthFt ?? 10;
    final h = _heightFt;
    final floorSqft = l * w;
    final gross = 2 * (l + w) * h;
    final deduction = ((_doors * 21.0) + (_windows * 16.0)).clamp(0.0, gross * 0.65);
    final netWall = (gross - deduction).clamp(0.0, gross);
    // Rough estimate: 2 coats at ~120 sqft/coat per 4L bucket
    final approxBuckets = ((netWall * 2) / 120).ceil().clamp(1, 99);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '3. Doors, windows & wall photo',
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 3),
        Text(
          'We subtract openings so we don’t over-estimate paint or block doorways.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 12),

        _OpeningStepperRow(
          icon: Icons.door_front_door_outlined,
          title: 'Doors',
          subtitle: 'Standard ~3×7 ft (subtracts ~21 sq.ft each)',
          value: _doors,
          min: 0,
          max: 10,
          onChanged: (v) => setState(() => _doors = v),
        ),
        const SizedBox(height: 8),
        _OpeningStepperRow(
          icon: Icons.window_outlined,
          title: 'Windows / Balcony Doors',
          subtitle: 'Standard ~4×4 ft (subtracts ~16 sq.ft each)',
          value: _windows,
          min: 0,
          max: 12,
          onChanged: (v) => setState(() => _windows = v),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () {
              Navigator.pop(context);
              context.push('/room-scan');
            },
            icon: const Icon(Icons.view_in_ar_rounded, size: 16),
            label: const Text(
              'Have exact door/window widths? Open 3D Scan →',
              style: TextStyle(fontSize: 12),
            ),
          ),
        ),
        const SizedBox(height: 8),

        // Optional Full-Wall Photo Card (attaches directly into the chat!)
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: AppColors.cardBg,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add a Full-Wall Photo (optional)',
                style: theme.textTheme.titleSmall,
              ),
              const SizedBox(height: 3),
              Text(
                'Stand back so the floor, ceiling, doors & windows fit in one photo. This prevents the AI from inventing extra windows.',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
              const SizedBox(height: 10),
              if (_photoBytes != null) ...[
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.memory(
                        _photoBytes!,
                        width: 54,
                        height: 54,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Attached to chat: ${_photoLabel ?? "room.jpg"}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.primaryAccent,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickWallPhoto(ImageSource.camera),
                      icon: const Icon(Icons.camera_alt_outlined, size: 17),
                      label: const Text('Take Photo'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickWallPhoto(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library_outlined, size: 17),
                      label: const Text('Gallery'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Live clear summary
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: AppColors.sageTint,
            borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Live Room Summary',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryAccent,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Floor area: ${floorSqft.round()} sq.ft  ·  Paintable wall: ~${netWall.round()} sq.ft',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'Subtracted ${deduction.round()} sq.ft for $_doors door(s) & $_windows window(s). '
                'Approx. ~$approxBuckets × 4L bucket(s) for 2 coats.',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ToolExplainerCard extends StatelessWidget {
  const _ToolExplainerCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.sageTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: AppColors.primaryAccent, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    description,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }
}

class _GuidedNumberField extends StatelessWidget {
  const _GuidedNumberField({
    required this.controller,
    required this.label,
    required this.helper,
    required this.accentColor,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String helper;
  final Color accentColor;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: (_) => onChanged(),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        helperText: helper,
        helperMaxLines: 2,
        prefixIcon: Padding(
          padding: const EdgeInsets.all(14),
          child: Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: accentColor,
              shape: BoxShape.circle,
            ),
          ),
        ),
      ),
    );
  }
}

class _OpeningStepperRow extends StatelessWidget {
  const _OpeningStepperRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final int value;
  final int min;
  final int max;
  final void Function(int) onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Row(
        children: [
          Icon(icon, color: AppColors.primaryAccent, size: 22),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 13.5, fontWeight: FontWeight.w600)),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 11, color: AppColors.textSecondary)),
              ],
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline, size: 21),
          ),
          SizedBox(
            width: 22,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline, size: 21),
          ),
        ],
      ),
    );
  }
}

class _DimensionGuidePainter extends CustomPainter {
  const _DimensionGuidePainter({
    required this.lengthLabel,
    required this.widthLabel,
  });

  final String lengthLabel;
  final String widthLabel;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromCenter(
      center: Offset(size.width / 2 - 14, size.height / 2 + 8),
      width: size.width * 0.56,
      height: size.height * 0.54,
    );
    canvas.drawRect(rect, Paint()..color = const Color(0xFFFFFFFF));
    canvas.drawRect(
      rect,
      Paint()
        ..color = AppColors.borderSubtle
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );
    // Highlight Length (top edge) in deep forest green
    canvas.drawLine(
      Offset(rect.left, rect.top),
      Offset(rect.right, rect.top),
      Paint()
        ..color = AppColors.primaryAccent
        ..strokeWidth = 3.5,
    );
    // Highlight Width (right edge) in terracotta
    canvas.drawLine(
      Offset(rect.right, rect.top),
      Offset(rect.right, rect.bottom),
      Paint()
        ..color = AppColors.secondaryAccent
        ..strokeWidth = 3.5,
    );

    _drawText(
      canvas,
      lengthLabel,
      Offset(rect.center.dx, rect.top - 13),
      AppColors.primaryAccent,
    );
    _drawText(
      canvas,
      widthLabel,
      Offset(rect.right + 44, rect.center.dy),
      AppColors.secondaryAccent,
    );
    _drawText(
      canvas,
      'Top-down view',
      rect.center,
      AppColors.textTertiary,
    );
  }

  void _drawText(Canvas canvas, String text, Offset center, Color color) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _DimensionGuidePainter oldDelegate) =>
      oldDelegate.lengthLabel != lengthLabel ||
      oldDelegate.widthLabel != widthLabel;
}
