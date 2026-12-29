import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';
import '../core/config/app_config.dart';
import '../core/network/dio_client.dart';
import '../data/mock/mock_seed_data.dart';
import '../data/repositories/api_repositories.dart';
import '../data/repositories/contracts.dart';
import '../data/repositories/mock_repositories.dart';
import '../shared/models/domain_models.dart';
import 'auth_providers.dart';
import 'billing_providers.dart';

/// Repository DI switching cleanly between Phase 1 mock mode and live FastAPI.
final conversationRepoProvider = Provider<ConversationRepository>((ref) {
  if (AppConfig.useMockData) return MockConversationRepository();
  return ApiConversationRepository(ref.watch(dioProvider));
});

final marketplaceRepoProvider = Provider<MarketplaceRepository>((ref) {
  if (AppConfig.useMockData) return MockMarketplaceRepository();
  return ApiMarketplaceRepository(ref.watch(dioProvider));
});

final pluginRepoProvider = Provider<PluginRepository>((ref) {
  return MockPluginRepository();
});

/// Logged-in user profile (from JWT auth in live mode, mock seed in preview mode).
final currentUserProvider = Provider<UserProfile>((ref) {
  final authUser = ref.watch(authProvider).user;
  return authUser ?? MockSeedData.currentUser;
});

/// Live PostgreSQL products (falls back to mock seed in preview mode).
final liveProductsProvider =
    FutureProvider<List<MarketplaceProduct>>((ref) async {
  if (AppConfig.useMockData) return MockSeedData.products;
  return ref.watch(marketplaceRepoProvider).listProducts();
});

/// Live PostgreSQL professionals (falls back to mock seed in preview mode).
final liveProfessionalsProvider =
    FutureProvider<List<ProfessionalProfile>>((ref) async {
  if (AppConfig.useMockData) return MockSeedData.professionals;
  return ref.watch(marketplaceRepoProvider).listProfessionals();
});

/// Selected logical model profile (Standard / Advanced / Creative).
final selectedModelKeyProvider = StateProvider<String>((ref) => 'standard');

/// Increment to replay the interactive Home spotlight tour from anywhere.
final tourReplayTriggerProvider = StateProvider<int>((ref) => 0);

final modelProfilesProvider = Provider<List<ModelProfile>>((ref) {
  return ref.watch(liveModelProfilesProvider).valueOrNull ??
      MockSeedData.modelProfiles;
});

/// Plugin toggle state for the expandable message composer.
class PluginsNotifier extends Notifier<List<PluginCapability>> {
  @override
  List<PluginCapability> build() => MockSeedData.plugins;

  void toggle(String pluginId) {
    state = [
      for (final p in state)
        if (p.id == pluginId) p.copyWith(isEnabled: !p.isEnabled) else p,
    ];
  }

  List<String> get enabledKeys =>
      state.where((p) => p.isEnabled).map((p) => p.key).toList();
}

final pluginsProvider =
    NotifierProvider<PluginsNotifier, List<PluginCapability>>(
  PluginsNotifier.new,
);

/// Saved design IDs (wishlist / bookmarks).
class SavedDesignsNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() =>
      AppConfig.useMockData ? {'des-contemporary-luxe'} : {};

  void toggle(String designId) {
    if (state.contains(designId)) {
      state = {...state}..remove(designId);
    } else {
      state = {...state, designId};
    }
  }
}

final savedDesignsProvider =
    NotifierProvider<SavedDesignsNotifier, Set<String>>(
  SavedDesignsNotifier.new,
);

/// Product wishlist IDs.
class WishlistNotifier extends Notifier<Set<String>> {
  @override
  Set<String> build() => AppConfig.useMockData ? {'prod-sofa-beige'} : {};

  void toggle(String productId) {
    if (state.contains(productId)) {
      state = {...state}..remove(productId);
    } else {
      state = {...state, productId};
    }
  }
}

final wishlistProvider = NotifierProvider<WishlistNotifier, Set<String>>(
  WishlistNotifier.new,
);

/// Shopping cart (productId -> quantity).
class CartNotifier extends Notifier<Map<String, int>> {
  @override
  Map<String, int> build() => AppConfig.useMockData
      ? {
          'prod-sofa-beige': 1,
          'prod-pendant-light': 1,
        }
      : {};

  void add(String productId) {
    final current = state[productId] ?? 0;
    state = {...state, productId: current + 1};
  }

  void decrement(String productId) {
    final current = state[productId] ?? 0;
    if (current <= 1) {
      final copy = {...state}..remove(productId);
      state = copy;
    } else {
      state = {...state, productId: current - 1};
    }
  }

  void clear() => state = {};

  int get totalItems => state.values.fold(0, (a, b) => a + b);

  num get totalAmount {
    final pool = ref.read(liveProductsProvider).valueOrNull ??
        (AppConfig.useMockData ? MockSeedData.products : const []);
    num sum = 0;
    for (final entry in state.entries) {
      final match = pool.where((p) => p.id == entry.key);
      if (match.isNotEmpty) {
        sum += match.first.price * entry.value;
      }
    }
    return sum;
  }
}

final cartProvider = NotifierProvider<CartNotifier, Map<String, int>>(
  CartNotifier.new,
);

/// Persistent projects list.
class ProjectsNotifier extends Notifier<List<HomeProject>> {
  @override
  List<HomeProject> build() =>
      AppConfig.useMockData ? MockSeedData.projects : const [];

  void addProductToProject(String projectId, String productId) {
    state = [
      for (final p in state)
        if (p.id == projectId && !p.productIds.contains(productId))
          p.copyWith(productIds: [...p.productIds, productId])
        else
          p,
    ];
  }

  void selectDesignForProject(String projectId, DesignConcept design) {
    state = [
      for (final p in state)
        if (p.id == projectId)
          p.copyWith(
            selectedDesignId: design.id,
            heroImageAsset: design.imageAsset,
            status: p.status == ProjectStatus.planning
                ? ProjectStatus.design
                : p.status,
          )
        else
          p,
    ];
  }

  HomeProject createFromDesign(DesignConcept design, String conversationId) {
    final project = HomeProject(
      id: 'proj-${const Uuid().v4().substring(0, 8)}',
      name: '${design.title} ${design.roomType}',
      propertyType: '3 BHK Apartment',
      roomName: design.roomType,
      location: MockSeedData.currentUser.city,
      status: ProjectStatus.design,
      budgetTarget: design.budgetMax,
      spentOrCommitted: 0,
      heroImageAsset: design.imageAsset,
      createdAt: DateTime.now(),
      conversationId: conversationId,
      selectedDesignId: design.id,
      nextStepTitle: 'Shortlist matching furniture',
      nextStepSubtitle: 'Review products & request contractor quotes',
      productIds: design.productIds,
      professionalIds: design.professionalIds,
      milestones: const [
        ProjectMilestone(
          id: 'pm-1',
          title: 'Design concept selected',
          subtitle: 'Ready for customization & BOQ',
          isCompleted: true,
        ),
        ProjectMilestone(
          id: 'pm-2',
          title: 'Products & material shortlist',
          subtitle: 'Add verified seller items',
          isCompleted: false,
          isCurrent: true,
        ),
        ProjectMilestone(
          id: 'pm-3',
          title: 'Execution & installation',
          subtitle: 'Book verified professionals',
          isCompleted: false,
        ),
      ],
    );
    state = [project, ...state];
    return project;
  }
}

final projectsProvider = NotifierProvider<ProjectsNotifier, List<HomeProject>>(
  ProjectsNotifier.new,
);

/// Quotation requests list.
class QuotationsNotifier extends Notifier<List<QuotationRecord>> {
  @override
  List<QuotationRecord> build() =>
      AppConfig.useMockData ? MockSeedData.quotations : const [];

  void addRequest({
    required String projectId,
    required String providerName,
    required String scope,
    required num estimatedAmount,
  }) {
    final record = QuotationRecord(
      id: 'quo-${const Uuid().v4().substring(0, 6)}',
      projectId: projectId,
      providerName: providerName,
      scope: scope,
      estimatedAmount: estimatedAmount,
      status: 'Requested',
      createdAt: DateTime.now(),
    );
    state = [record, ...state];
  }
}

final quotationsProvider =
    NotifierProvider<QuotationsNotifier, List<QuotationRecord>>(
  QuotationsNotifier.new,
);

/// Conversational AI Home state.
class ChatState {
  const ChatState({
    required this.activeConversationId,
    required this.conversations,
    required this.messages,
    required this.pendingAttachments,
    this.isGenerating = false,
    this.isLoadingMessages = false,
    this.errorMessage,
    this.selectedDesignId,
    this.roomContext,
  });

  final String activeConversationId;
  final List<ConversationThread> conversations;
  final List<ChatMessage> messages;
  final List<MessageAttachment> pendingAttachments;
  final bool isGenerating;
  final bool isLoadingMessages;
  final String? errorMessage;
  final String? selectedDesignId;
  final Map<String, dynamic>? roomContext;

  ConversationThread? get activeConversation {
    try {
      return conversations.firstWhere((c) => c.id == activeConversationId);
    } catch (_) {
      return conversations.isEmpty ? null : conversations.first;
    }
  }

  ChatState copyWith({
    String? activeConversationId,
    List<ConversationThread>? conversations,
    List<ChatMessage>? messages,
    List<MessageAttachment>? pendingAttachments,
    bool? isGenerating,
    bool? isLoadingMessages,
    String? errorMessage,
    String? selectedDesignId,
    bool clearSelectedDesign = false,
    Map<String, dynamic>? roomContext,
    bool clearRoomContext = false,
    bool clearError = false,
  }) {
    return ChatState(
      activeConversationId: activeConversationId ?? this.activeConversationId,
      conversations: conversations ?? this.conversations,
      messages: messages ?? this.messages,
      pendingAttachments: pendingAttachments ?? this.pendingAttachments,
      isGenerating: isGenerating ?? this.isGenerating,
      isLoadingMessages: isLoadingMessages ?? this.isLoadingMessages,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      selectedDesignId: clearSelectedDesign
          ? null
          : (selectedDesignId ?? this.selectedDesignId),
      roomContext: clearRoomContext ? null : (roomContext ?? this.roomContext),
    );
  }
}

class ChatController extends Notifier<ChatState> {
  final Uuid _uuid = const Uuid();
  static final RegExp _uuidRegex = RegExp(r'^[0-9a-fA-F\-]{36}$');

  bool _isBackendId(String id) => _uuidRegex.hasMatch(id);

  bool _isEmptyDraft(ConversationThread c) =>
      !_isBackendId(c.id) && c.messages.every((m) => m.role != MessageRole.user);

  ChatMessage _buildWelcomeMessage() => ChatMessage(
        id: 'msg-${_uuid.v4()}',
        role: MessageRole.assistant,
        content: MockConversationRepository.welcomeMessage,
        createdAt: DateTime.now(),
        suggestions: MockSeedData.initialPrompts,
      );

  ConversationThread _buildDraftConversation({
    String? title,
    ChatMessage? welcome,
  }) {
    final greeting = welcome ?? _buildWelcomeMessage();
    return ConversationThread(
      id: 'draft-${_uuid.v4().substring(0, 8)}',
      title: title ?? 'New Chat',
      updatedAt: DateTime.now(),
      messages: [greeting],
    );
  }

  @override
  ChatState build() {
    // Rebuild cleanly when the authenticated user changes (logout / switch user).
    ref.watch(authProvider.select((s) => s.user?.id));

    final welcome = _buildWelcomeMessage();
    if (AppConfig.useMockData) {
      final initialConv = ConversationThread(
        id: 'conv-living-room',
        title: 'Living Room Redesign',
        projectId: 'proj-living-luxe',
        activeRoomType: 'Living Room',
        activeDesignId: 'des-contemporary-luxe',
        updatedAt: DateTime.now(),
        messages: [welcome],
      );
      return ChatState(
        activeConversationId: initialConv.id,
        conversations: [initialConv],
        messages: [welcome],
        pendingAttachments: const [],
        selectedDesignId: 'des-contemporary-luxe',
      );
    }

    // Live mode starts on a fresh chat; saved threads load into the history sheet.
    final draft = _buildDraftConversation(welcome: welcome);
    return ChatState(
      activeConversationId: draft.id,
      conversations: [draft],
      messages: [welcome],
      pendingAttachments: const [],
    );
  }

  void addAttachment(MessageAttachment attachment) {
    state = state.copyWith(
      pendingAttachments: [...state.pendingAttachments, attachment],
    );
  }

  void removeAttachment(String attachmentId) {
    state = state.copyWith(
      pendingAttachments: state.pendingAttachments
          .where((a) => a.id != attachmentId)
          .toList(),
    );
  }

  void selectDesign(String designId) {
    state = state.copyWith(selectedDesignId: designId);
  }

  void startNewConversation({String? title}) {
    final current = state.activeConversation;
    if (title == null &&
        current != null &&
        _isEmptyDraft(current) &&
        !state.isLoadingMessages) {
      state = state.copyWith(
        pendingAttachments: const [],
        clearSelectedDesign: true,
        clearError: true,
      );
      return;
    }

    final draft = _buildDraftConversation(title: title);
    final retained =
        state.conversations.where((c) => !_isEmptyDraft(c)).toList();
    state = state.copyWith(
      activeConversationId: draft.id,
      conversations: [draft, ...retained],
      messages: draft.messages,
      pendingAttachments: const [],
      isLoadingMessages: false,
      clearSelectedDesign: true,
      clearRoomContext: true,
      clearError: true,
    );
  }

  /// Saves guided Room Spec dimensions (L×W×H, doors, windows) directly to backend.
  Future<bool> saveRoomSpec(Map<String, dynamic> spec) async {
    final merged = <String, dynamic>{...?state.roomContext, ...spec};
    // Compute local preview areas immediately for snappy UI feedback
    final l = (merged['length_ft'] as num?)?.toDouble();
    final w = (merged['width_ft'] as num?)?.toDouble();
    final h = (merged['height_ft'] as num?)?.toDouble() ?? 9.5;
    if (l != null && w != null) {
      merged['floor_area_sqft'] = double.parse((l * w).toStringAsFixed(1));
      final gross = 2 * (l + w) * h;
      final dCnt = (merged['door_count'] as num?)?.toInt() ?? 0;
      final wCnt = (merged['window_count'] as num?)?.toInt() ?? 0;
      final ded = ((dCnt * 21.0) + (wCnt * 16.0)).clamp(0.0, gross * 0.65);
      merged['paintable_wall_sqft'] =
          double.parse((gross - ded).clamp(0.0, gross).toStringAsFixed(1));
      merged['dimensions_source'] = 'user_provided';
    }
    state = state.copyWith(roomContext: merged);

    if (AppConfig.useMockData) return true;
    try {
      final repo = ref.read(conversationRepoProvider);
      String activeId = state.activeConversationId;
      if (!_isBackendId(activeId)) {
        final created = await repo.createConversation(
          title: merged['room_type']?.toString().isNotEmpty == true
              ? '${merged['room_type']} Plan'
              : 'Room Plan',
        );
        final prevDraftId = activeId;
        activeId = created.id;
        final promoted = created.copyWith(messages: state.messages);
        final rest = state.conversations
            .where((c) => c.id != prevDraftId && c.id != created.id)
            .toList();
        state = state.copyWith(
          activeConversationId: activeId,
          conversations: [promoted, ...rest],
        );
      }
      final dio = ref.read(dioProvider);
      final res = await dio.patch<Map<String, dynamic>>(
        '/conversations/$activeId/room-context',
        data: spec,
      );
      final serverCtx = res.data?['room_context_json'];
      if (serverCtx is Map<String, dynamic>) {
        state = state.copyWith(roomContext: serverCtx);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Saves structured Option C Room Scan (walls + exact openings) to backend.
  Future<bool> saveRoomScan(Map<String, dynamic> scanPayload) async {
    state = state.copyWith(roomContext: scanPayload);
    if (AppConfig.useMockData) return true;
    try {
      final repo = ref.read(conversationRepoProvider);
      String activeId = state.activeConversationId;
      if (!_isBackendId(activeId)) {
        final created = await repo.createConversation(
          title: '${scanPayload['room_type'] ?? 'Room'} 3D Scan',
        );
        final prevDraftId = activeId;
        activeId = created.id;
        final promoted = created.copyWith(messages: state.messages);
        final rest = state.conversations
            .where((c) => c.id != prevDraftId && c.id != created.id)
            .toList();
        state = state.copyWith(
          activeConversationId: activeId,
          conversations: [promoted, ...rest],
        );
      }
      final dio = ref.read(dioProvider);
      final res = await dio.post<Map<String, dynamic>>(
        '/conversations/$activeId/room-scan',
        data: scanPayload,
      );
      final serverCtx = res.data?['room_context'];
      if (serverCtx is Map<String, dynamic>) {
        state = state.copyWith(roomContext: serverCtx);
      }
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Loads saved conversation metadata into the history list without
  /// overwriting the active fresh chat.
  Future<void> syncFromBackend() async {
    if (AppConfig.useMockData) return;
    if (!ref.read(authProvider).isAuthenticated) return;
    try {
      final repo = ref.read(conversationRepoProvider);
      if (repo is! ApiConversationRepository) return;
      final remoteList = await repo.listConversations();

      final cachedById = {
        for (final c in state.conversations)
          if (_isBackendId(c.id)) c.id: c,
      };
      final mergedRemote = [
        for (final remote in remoteList)
          if (cachedById[remote.id] != null &&
              cachedById[remote.id]!.messages.isNotEmpty)
            remote.copyWith(messages: cachedById[remote.id]!.messages)
          else
            remote,
      ];

      final active = state.activeConversation;
      final keepActiveLocal = active != null && !_isBackendId(active.id);
      final merged = [
        if (keepActiveLocal) active,
        ...mergedRemote,
      ];

      state = state.copyWith(conversations: merged);
    } catch (_) {
      // Keep current chat state silently if offline
    }
  }

  Future<void> openConversation(
    String conversationId, {
    String? fallbackTitle,
  }) async {
    final matches = state.conversations.where((c) => c.id == conversationId);
    if (matches.isEmpty) {
      startNewConversation(title: fallbackTitle ?? 'Project Conversation');
      return;
    }

    final conv = matches.first;
    final needsFetch = !AppConfig.useMockData &&
        _isBackendId(conv.id) &&
        conv.messages.isEmpty;

    if (!needsFetch) {
      state = state.copyWith(
        activeConversationId: conv.id,
        messages:
            conv.messages.isNotEmpty ? conv.messages : [_buildWelcomeMessage()],
        pendingAttachments: const [],
        isLoadingMessages: false,
        clearSelectedDesign: conv.activeDesignId == null,
        selectedDesignId: conv.activeDesignId,
        clearError: true,
      );
      return;
    }

    // Never leak messages from the previous conversation while fetching.
    state = state.copyWith(
      activeConversationId: conv.id,
      messages: const [],
      pendingAttachments: const [],
      isLoadingMessages: true,
      clearSelectedDesign: true,
      clearError: true,
    );

    try {
      final repo = ref.read(conversationRepoProvider);
      if (repo is! ApiConversationRepository) {
        if (state.activeConversationId == conv.id) {
          state = state.copyWith(isLoadingMessages: false);
        }
        return;
      }

      final fetched = await repo.getConversationMessages(conv.id);
      final resolved =
          fetched.isNotEmpty ? fetched : [_buildWelcomeMessage()];

      final updatedConvs = [
        for (final c in state.conversations)
          if (c.id == conv.id) c.copyWith(messages: resolved) else c,
      ];

      if (state.activeConversationId == conv.id) {
        state = state.copyWith(
          conversations: updatedConvs,
          messages: resolved,
          isLoadingMessages: false,
          clearError: true,
        );
      } else {
        state = state.copyWith(conversations: updatedConvs);
      }
    } catch (_) {
      if (state.activeConversationId == conv.id) {
        state = state.copyWith(
          isLoadingMessages: false,
          errorMessage: 'Unable to load this conversation. Please try again.',
        );
      }
    }
  }

  Future<void> sendMessage(String rawText) async {
    final text = rawText.trim();
    final attachments = List<MessageAttachment>.from(state.pendingAttachments);
    if (text.isEmpty && attachments.isEmpty) return;
    if (state.isGenerating || state.isLoadingMessages) return;

    final userMsg = ChatMessage(
      id: 'msg-${_uuid.v4()}',
      role: MessageRole.user,
      content: text.isEmpty ? 'Uploaded room photo for design ideas.' : text,
      attachments: attachments,
      createdAt: DateTime.now(),
    );

    final updatedWithUser = [...state.messages, userMsg];
    state = state.copyWith(
      messages: updatedWithUser,
      pendingAttachments: const [],
      isGenerating: true,
      clearError: true,
    );

    try {
      final repo = ref.read(conversationRepoProvider);
      String activeId = state.activeConversationId;
      if (!AppConfig.useMockData && !_isBackendId(activeId)) {
        final previousDraftId = activeId;
        final titleBase = text.isEmpty ? 'Room photo design' : text;
        final created = await repo.createConversation(
          title: titleBase.length > 48 ? titleBase.substring(0, 48) : titleBase,
        );
        activeId = created.id;
        final promoted = created.copyWith(messages: updatedWithUser);
        final withoutOldDraft = state.conversations
            .where((c) => c.id != previousDraftId && c.id != created.id)
            .toList();
        state = state.copyWith(
          activeConversationId: activeId,
          conversations: [promoted, ...withoutOldDraft],
        );
      }

      final modelKey = ref.read(selectedModelKeyProvider);
      final enabledPlugins =
          ref.read(pluginsProvider.notifier).enabledKeys;
      final selectedDesign = AppConfig.useMockData
          ? MockSeedData.designs.firstWhere(
              (d) => d.id == state.selectedDesignId,
              orElse: () => MockSeedData.designs[1],
            )
          : null;

      final reply = await repo.sendMessage(
        conversationId: activeId,
        text: userMsg.content,
        attachments: attachments,
        modelKey: modelKey,
        enabledPluginKeys: enabledPlugins,
        selectedDesign: selectedDesign,
      );

      final allMessages = [...updatedWithUser, reply];
      final updatedConvs = [
        for (final c in state.conversations)
          if (c.id == activeId)
            c.copyWith(messages: allMessages, updatedAt: DateTime.now())
          else
            c,
      ];

      final replyRoomCtx = reply.roomContext;
      state = state.copyWith(
        messages: allMessages,
        conversations: updatedConvs,
        roomContext: replyRoomCtx ?? state.roomContext,
        isGenerating: false,
      );
      if (!AppConfig.useMockData) {
        ref.invalidate(billingSummaryProvider);
        ref.invalidate(billingLedgerProvider);
      }
    } catch (e) {
      String msg = 'Unable to get a response right now. Please try again.';
      if (e is DioException && e.response?.statusCode == 402) {
        final detail = e.response?.data;
        if (detail is Map && detail['detail'] is Map) {
          msg = detail['detail']['message']?.toString() ??
              'Not enough credits. Upgrade starting at ₹100 for 100 credits.';
        } else {
          msg = 'Not enough credits. Upgrade starting at ₹100 for 100 credits.';
        }
      }
      state = state.copyWith(
        isGenerating: false,
        errorMessage: msg,
      );
    }
  }
}

final chatControllerProvider = NotifierProvider<ChatController, ChatState>(
  ChatController.new,
);
