import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import '../../../core/config/app_config.dart';
import '../../../core/constants/app_assets.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../providers/app_providers.dart';
import '../../../providers/billing_providers.dart';
import '../../../shared/models/domain_models.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../tour/presentation/guided_tour_overlay.dart';
import 'widgets/chat_message_bubble.dart';
import 'widgets/composer_sheets.dart';
import 'widgets/expandable_message_composer.dart';
import 'widgets/room_spec_wizard_sheet.dart';

const _kTourSeenKey = 'chaukath_seen_tour_v1';

/// Primary Chaukath screen: AI-first conversational home planner.
class HomeChatScreen extends ConsumerStatefulWidget {
  const HomeChatScreen({super.key});

  @override
  ConsumerState<HomeChatScreen> createState() => _HomeChatScreenState();
}

class _HomeChatScreenState extends ConsumerState<HomeChatScreen> {
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _picker = ImagePicker();
  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  final Uuid _uuid = const Uuid();

  final GlobalKey _historyKey = GlobalKey();
  final GlobalKey _newChatKey = GlobalKey();
  final GlobalKey _roomSpecKey = GlobalKey();
  final GlobalKey _projectsKey = GlobalKey();
  final GlobalKey _composerKey = GlobalKey();
  bool _showTour = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      if (!AppConfig.useMockData) {
        ref.read(chatControllerProvider.notifier).syncFromBackend();
      }
      await _maybeStartTourOnFirstLaunch();
    });
  }

  Future<void> _maybeStartTourOnFirstLaunch() async {
    try {
      final seen = await _storage.read(key: _kTourSeenKey);
      if (seen == 'true') return;
    } catch (_) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 550));
    if (mounted) setState(() => _showTour = true);
  }

  Future<void> _finishTour() async {
    if (mounted) setState(() => _showTour = false);
    try {
      await _storage.write(key: _kTourSeenKey, value: 'true');
    } catch (_) {}
  }

  void _startTour() {
    setState(() => _showTour = true);
  }

  List<TourStep> _tourSteps() => [
        const TourStep(
          icon: Icons.home_outlined,
          title: 'Welcome to Chaukath',
          description:
              'Design your room from a real photo, check exact paint & furniture fit, and connect with local pros — without guessing.',
          tip: 'This quick 30-second tour shows the best path for accurate results.',
        ),
        TourStep(
          targetKey: _historyKey,
          icon: Icons.history_rounded,
          title: 'Saved Room Chats',
          description:
              'Tap Chaukath anytime to reopen a previous room conversation or replay this tour.',
          tip: 'Each room works best in its own chat so dimensions never mix.',
        ),
        TourStep(
          targetKey: _newChatKey,
          icon: Icons.add_comment_outlined,
          title: 'Start a Fresh Room',
          description:
              'Tap this bubble to begin a clean chat whenever you switch from living room to bedroom, kitchen, or study.',
        ),
        TourStep(
          targetKey: _roomSpecKey,
          icon: Icons.straighten_rounded,
          title: 'Best Results: Room Spec, 3D & Paint',
          description:
              'Add your L × W × H, doors & windows here. You also get 1-tap access to 3D Room Scan (with ARCore check & furniture fit) and Exact Wall Paint / Erase.',
          tip: 'Confirmed dimensions stop the AI from recommending oversized sofas or wrong paint quantities.',
        ),
        TourStep(
          targetKey: _composerKey,
          icon: Icons.camera_alt_outlined,
          title: 'Photo First, Then Describe',
          description:
              'Attach a clear photo of your room, or tap + to toggle Plugins (Cost Estimator, Product Search, Pro Finder).',
          tip: 'Say "replace only the desk" to keep your walls, floor, windows & sockets identical.',
        ),
        TourStep(
          targetKey: _projectsKey,
          icon: Icons.work_outline_rounded,
          title: 'Projects, Before/After & Onboarding',
          description:
              'Review saved renders with the drag-to-compare Before/After slider, live orders, and side-by-side Quote Comparison here.',
          tip: 'Explore shows real Furniture, Carpets & Paints. Sellers/Pros can join under Account → Partner.',
        ),
      ];

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent + 120,
        duration: AppTokens.animMedium,
        curve: AppTokens.animCurve,
      );
    });
  }

  Future<void> _send([String? overrideText]) async {
    final text = overrideText ?? _inputController.text;
    if (overrideText == null) _inputController.clear();
    _scrollToBottom();
    await ref.read(chatControllerProvider.notifier).sendMessage(text);
    _scrollToBottom();
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final file = await _picker.pickImage(source: source, imageQuality: 85);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      final lowerName = file.name.toLowerCase();
      final mime = lowerName.endsWith('.png')
          ? 'image/png'
          : lowerName.endsWith('.webp')
              ? 'image/webp'
              : 'image/jpeg';
      ref.read(chatControllerProvider.notifier).addAttachment(
            MessageAttachment(
              id: 'att-${_uuid.v4()}',
              label: file.name,
              localFilePath: file.path,
              previewBytes: bytes,
              mimeType: mime,
            ),
          );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Camera/gallery unavailable on this device. Try the sample room photo.',
          ),
        ),
      );
    }
  }

  void _useSampleEmptyRoom() {
    ref.read(chatControllerProvider.notifier).addAttachment(
          MessageAttachment(
            id: 'att-${_uuid.v4()}',
            label: 'Empty Living Room (Sample)',
            assetPath: AppAssets.emptyRoom,
          ),
        );
    if (_inputController.text.trim().isEmpty) {
      _inputController.text =
          'Redesign this living room in warm wooden tones with soft natural lighting.';
    }
  }

  void _showRoomSpecSheet() {
    final existing = ref.read(chatControllerProvider).roomContext ?? const {};
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => RoomSpecWizardSheet(
        initial: existing,
        onAttachPhoto: (bytes, filename, mime) {
          ref.read(chatControllerProvider.notifier).addAttachment(
                MessageAttachment(
                  id: 'att-${_uuid.v4()}',
                  label: filename,
                  previewBytes: bytes,
                  mimeType: mime,
                ),
              );
        },
        onSave: (spec) async {
          final ok = await ref
              .read(chatControllerProvider.notifier)
              .saveRoomSpec(spec);
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                ok
                    ? 'Room details saved — AI & paint math now grounded to your room.'
                    : 'Saved locally for this chat (retry when online).',
              ),
            ),
          );
        },
      ),
    );
  }

  void _startNewChat() {
    _inputController.clear();
    ref.read(chatControllerProvider.notifier).startNewConversation();
  }

  void _showConversationsSheet() {
    if (!AppConfig.useMockData) {
      ref.read(chatControllerProvider.notifier).syncFromBackend();
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Consumer(
        builder: (context, sheetRef, _) {
          final chatState = sheetRef.watch(chatControllerProvider);
          final maxHeight = MediaQuery.of(context).size.height * 0.6;
          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: maxHeight),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Conversations',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton.icon(
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                _startTour();
                              },
                              icon: const Icon(Icons.help_outline_rounded, size: 17),
                              label: const Text('Tour'),
                            ),
                            TextButton.icon(
                              onPressed: () {
                                Navigator.pop(sheetContext);
                                _startNewChat();
                              },
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('New Chat'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (chatState.conversations.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            'No past chats yet. Start designing below.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: chatState.conversations.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 2),
                          itemBuilder: (context, index) {
                            final conv = chatState.conversations[index];
                            final isActive =
                                conv.id == chatState.activeConversationId;
                            final isDraft = conv.id.startsWith('draft-');
                            return ListTile(
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius:
                                    BorderRadius.circular(AppTokens.radiusSm),
                              ),
                              tileColor: isActive
                                  ? AppColors.sageTint
                                  : Colors.transparent,
                              leading: Icon(
                                isDraft
                                    ? Icons.add_comment_outlined
                                    : Icons.chat_bubble_outline_rounded,
                                color: isActive
                                    ? AppColors.primaryAccent
                                    : AppColors.textSecondary,
                              ),
                              title: Text(
                                conv.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              subtitle: Text(
                                isDraft
                                    ? 'Current new chat'
                                    : (conv.activeRoomType ??
                                        'Home Design Assistant'),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                              onTap: () {
                                Navigator.pop(sheetContext);
                                sheetRef
                                    .read(chatControllerProvider.notifier)
                                    .openConversation(conv.id);
                              },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatControllerProvider);
    final user = ref.watch(currentUserProvider);
    final models = ref.watch(modelProfilesProvider);
    final activeModelKey = ref.watch(selectedModelKeyProvider);
    final activeModel = models.firstWhere(
      (m) => m.key == activeModelKey,
      orElse: () => models.first,
    );
    final shortModelName = activeModel.name;
    final billingSummary = ref.watch(billingSummaryProvider).valueOrNull ??
        BillingSummary.mockDefault;
    final creditsBalance = billingSummary.walletFor(activeModelKey).totalCredits;
    final theme = Theme.of(context);

    ref.listen<int>(tourReplayTriggerProvider, (prev, next) {
      if (next != prev && mounted) {
        _startTour();
      }
    });

    final scaffold = Scaffold(
      backgroundColor: AppColors.primaryBg,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(58),
        child: Container(
          decoration: const BoxDecoration(
            color: AppColors.primaryBg,
            border: Border(
              bottom: BorderSide(color: AppColors.divider, width: 0.7),
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  InkWell(
                    key: _historyKey,
                    borderRadius: BorderRadius.circular(10),
                    onTap: _showConversationsSheet,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          const ChaukathLogoMark(size: 28),
                          const SizedBox(width: 9),
                          Text(
                            AppConfig.appName,
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              fontSize: 17.5,
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 18,
                            color: AppColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  // Dedicated New Chat button
                  IconButton(
                    key: _newChatKey,
                    tooltip: 'New chat',
                    onPressed: _startNewChat,
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.secondaryBg,
                      foregroundColor: AppColors.textPrimary,
                      minimumSize: const Size(34, 34),
                      padding: EdgeInsets.zero,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    icon: const Icon(Icons.add_comment_outlined, size: 17),
                  ),
                  const SizedBox(width: 6),
                  // Projects shortcut
                  TextButton.icon(
                    key: _projectsKey,
                    style: TextButton.styleFrom(
                      backgroundColor: AppColors.secondaryBg,
                      foregroundColor: AppColors.textPrimary,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: const Size(0, 34),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                    onPressed: () => context.go('/projects'),
                    icon: const Icon(Icons.work_outline_rounded, size: 15),
                    label: const Text(
                      'Projects',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // User profile avatar
                  InkWell(
                    onTap: () => context.go('/account'),
                    customBorder: const CircleBorder(),
                    child: CircleAvatar(
                      radius: 17,
                      backgroundImage: AssetImage(user.avatarAsset),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          // Compact Model Selector, Credits Balance & Room Spec bar (zero vendor names!)
          Container(
            width: double.infinity,
            color: AppConfig.useMockData
                ? AppColors.warmTint
                : AppColors.sageTint,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => showModelSelectorBottomSheet(context),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppColors.primaryAccent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.auto_awesome_rounded,
                          size: 12,
                          color: AppColors.primaryAccent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          shortModelName,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryAccent,
                          ),
                        ),
                        const Icon(
                          Icons.arrow_drop_down_rounded,
                          size: 15,
                          color: AppColors.primaryAccent,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () =>
                      context.push('/subscription?model=$activeModelKey'),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppColors.secondaryAccent.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.bolt_rounded,
                          size: 12,
                          color: AppColors.secondaryAccent,
                        ),
                        const SizedBox(width: 2),
                        Text(
                          '$creditsBalance cr',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const Spacer(),
                InkWell(
                  key: _roomSpecKey,
                  borderRadius: BorderRadius.circular(999),
                  onTap: _showRoomSpecSheet,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: AppColors.primaryAccent.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.straighten_rounded,
                          size: 12,
                          color: AppColors.primaryAccent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          (chatState.roomContext?['length_ft'] != null &&
                                  chatState.roomContext?['width_ft'] != null)
                              ? '${chatState.roomContext!['length_ft']}×${chatState.roomContext!['width_ft']} ft'
                              : 'Room Spec',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: AppColors.primaryAccent,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Scrollable conversation thread
          Expanded(
            child: chatState.isLoadingMessages
                ? const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: AppColors.primaryAccent,
                          ),
                        ),
                        SizedBox(height: 10),
                        Text(
                          'Loading conversation...',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                    itemCount: chatState.messages.length +
                        (chatState.isGenerating ? 1 : 0) +
                        (chatState.errorMessage != null ? 1 : 0),
                    itemBuilder: (context, index) {
                      if (index < chatState.messages.length) {
                        final message = chatState.messages[index];
                        return ChatMessageBubble(
                          message: message,
                          onSuggestionTap: (prompt) => _send(prompt),
                          onModifyDesign: (design) {
                            ref
                                .read(chatControllerProvider.notifier)
                                .selectDesign(design.id);
                            _send(
                              'Modify the ${design.title} design: make it warmer with slightly better budget.',
                            );
                          },
                        );
                      }

                      if (chatState.isGenerating &&
                          index == chatState.messages.length) {
                        return const _ThinkingIndicator();
                      }

                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.errorBg,
                          borderRadius:
                              BorderRadius.circular(AppTokens.radiusMd),
                        ),
                        child: Text(
                          chatState.errorMessage ?? '',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      );
                    },
                  ),
          ),

          // Compact expandable composer docked cleanly at bottom
          KeyedSubtree(
            key: _composerKey,
            child: ExpandableMessageComposer(
              controller: _inputController,
              isGenerating: chatState.isGenerating,
              onSend: _send,
              onPickGallery: () => _pickImage(ImageSource.gallery),
              onCaptureCamera: () => _pickImage(ImageSource.camera),
              onUseSampleRoom: _useSampleEmptyRoom,
              onToolPrompt: (template) => _send(template),
            ),
          ),
        ],
      ),
    );

    return Stack(
      children: [
        scaffold,
        if (_showTour)
          Positioned.fill(
            child: GuidedTourOverlay(
              steps: _tourSteps(),
              onFinish: _finishTour,
            ),
          ),
      ],
    );
  }
}

class _RoomSpecSheet extends StatefulWidget {
  const _RoomSpecSheet({required this.initial, required this.onSave});
  final Map<String, dynamic> initial;
  final Future<void> Function(Map<String, dynamic> spec) onSave;

  @override
  State<_RoomSpecSheet> createState() => _RoomSpecSheetState();
}

class _RoomSpecSheetState extends State<_RoomSpecSheet> {
  late final TextEditingController _typeCtrl;
  late final TextEditingController _lenCtrl;
  late final TextEditingController _widCtrl;
  late final TextEditingController _heiCtrl;
  late int _doors;
  late int _windows;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _typeCtrl = TextEditingController(
      text: widget.initial['room_type']?.toString() ?? '',
    );
    _lenCtrl = TextEditingController(
      text: widget.initial['length_ft']?.toString() ?? '',
    );
    _widCtrl = TextEditingController(
      text: widget.initial['width_ft']?.toString() ?? '',
    );
    _heiCtrl = TextEditingController(
      text: widget.initial['height_ft']?.toString() ?? '9.5',
    );
    _doors = (widget.initial['door_count'] as num?)?.toInt() ?? 1;
    _windows = (widget.initial['window_count'] as num?)?.toInt() ?? 1;
  }

  @override
  void dispose() {
    _typeCtrl.dispose();
    _lenCtrl.dispose();
    _widCtrl.dispose();
    _heiCtrl.dispose();
    super.dispose();
  }

  String _previewAreas() {
    final l = double.tryParse(_lenCtrl.text.trim());
    final w = double.tryParse(_widCtrl.text.trim());
    final h = double.tryParse(_heiCtrl.text.trim()) ?? 9.5;
    if (l == null || w == null || l <= 0 || w <= 0) {
      return 'Enter Length & Width to calculate exact floor and paintable wall area.';
    }
    final floor = l * w;
    final gross = 2 * (l + w) * h;
    final ded = ((_doors * 21.0) + (_windows * 16.0)).clamp(0.0, gross * 0.65);
    final net = (gross - ded).clamp(0.0, gross);
    return 'Floor: ${floor.toStringAsFixed(0)} sqft · Net wall (paintable): ~${net.toStringAsFixed(0)} sqft '
        '(deducted ${ded.toStringAsFixed(0)} sqft for $_doors door(s) & $_windows window(s))';
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Guided Room Spec',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Used for exact paint quantities & furniture fit checks — never guessed.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      context.push('/room-scan');
                    },
                    icon: const Icon(Icons.view_in_ar_rounded, size: 17),
                    label: const Text('3D Scan', style: TextStyle(fontSize: 12.5)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      context.push('/paint-preview');
                    },
                    icon: const Icon(Icons.format_paint_outlined, size: 17),
                    label: const Text('Paint / Erase', style: TextStyle(fontSize: 12.5)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _typeCtrl,
              decoration: const InputDecoration(
                labelText: 'Room Type (e.g. Living Room, Study, Bedroom)',
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _lenCtrl,
                    onChanged: (_) => setState(() {}),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Length (ft)'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _widCtrl,
                    onChanged: (_) => setState(() {}),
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
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Doors', style: TextStyle(fontSize: 13)),
                      Row(
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: _doors > 0
                                ? () => setState(() => _doors--)
                                : null,
                            icon: const Icon(Icons.remove_circle_outline, size: 19),
                          ),
                          Text('$_doors'),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: _doors < 10
                                ? () => setState(() => _doors++)
                                : null,
                            icon: const Icon(Icons.add_circle_outline, size: 19),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Windows', style: TextStyle(fontSize: 13)),
                      Row(
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: _windows > 0
                                ? () => setState(() => _windows--)
                                : null,
                            icon: const Icon(Icons.remove_circle_outline, size: 19),
                          ),
                          Text('$_windows'),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            onPressed: _windows < 12
                                ? () => setState(() => _windows++)
                                : null,
                            icon: const Icon(Icons.add_circle_outline, size: 19),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.sageTint,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Text(
                _previewAreas(),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.primaryAccent,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving
                    ? null
                    : () async {
                        final l = double.tryParse(_lenCtrl.text.trim());
                        final w = double.tryParse(_widCtrl.text.trim());
                        final h = double.tryParse(_heiCtrl.text.trim());
                        if (l == null || w == null || l <= 2 || w <= 2) {
                          return;
                        }
                        setState(() => _saving = true);
                        await widget.onSave({
                          if (_typeCtrl.text.trim().isNotEmpty)
                            'room_type': _typeCtrl.text.trim(),
                          'length_ft': l,
                          'width_ft': w,
                          if (h != null && h > 5) 'height_ft': h,
                          'door_count': _doors,
                          'window_count': _windows,
                        });
                        if (mounted) Navigator.pop(context);
                      },
                child: Text(_saving ? 'Saving...' : 'Save Room Spec'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ThinkingIndicator extends StatelessWidget {
  const _ThinkingIndicator();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          const ChaukathLogoMark(size: 26),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              boxShadow: AppTokens.cardShadow,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.primaryAccent,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'Curating ideas for your space...',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textPrimary,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
