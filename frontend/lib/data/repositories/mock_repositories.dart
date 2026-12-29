import 'package:uuid/uuid.dart';
import '../../shared/models/domain_models.dart';
import '../mock/mock_seed_data.dart';
import 'contracts.dart';

/// Phase 1 mock implementation of [ConversationRepository].
/// Simulates the full conversational home-design workflow (including
/// photo follow-up, 3 design concepts, modifications, product matching,
/// cost breakdowns, and professional discovery) with clear mock tags.
class MockConversationRepository implements ConversationRepository {
  final Uuid _uuid = const Uuid();

  static const String welcomeMessage =
      "Hi! I'm your Chaukath assistant.\n"
      "For the best results: (1) upload a clear room photo, (2) tap Room Spec above to add your size or 3D scan, "
      "and (3) tell me what to keep vs. change — I'll keep your walls, windows & lighting authentic.";

  @override
  Future<List<ConversationThread>> listConversations() async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    return [
      ConversationThread(
        id: 'conv-living-room',
        title: 'Living Room Redesign',
        projectId: 'proj-living-luxe',
        activeRoomType: 'Living Room',
        activeDesignId: 'des-contemporary-luxe',
        updatedAt: DateTime.now(),
        messages: [
          ChatMessage(
            id: 'msg-welcome-1',
            role: MessageRole.assistant,
            content: welcomeMessage,
            createdAt: DateTime.now().subtract(const Duration(minutes: 20)),
            suggestions: MockSeedData.initialPrompts,
          ),
        ],
      ),
      ConversationThread(
        id: 'conv-kitchen-plan',
        title: 'Sage & Oak Modular Kitchen',
        projectId: 'proj-kitchen',
        activeRoomType: 'Kitchen',
        updatedAt: DateTime.now().subtract(const Duration(hours: 6)),
        messages: [
          ChatMessage(
            id: 'msg-kitchen-welcome',
            role: MessageRole.assistant,
            content:
                "We've started planning your Sage & Oak modular kitchen. Share a quick photo or wall dimensions whenever you're ready, and I'll prepare 3 layout concepts with indicative INR estimates.",
            createdAt: DateTime.now().subtract(const Duration(hours: 6)),
            suggestions: const [
              'Estimate modular kitchen cost',
              'Compare matte sage vs oak finishes',
              'Find kitchen professionals nearby',
            ],
          ),
        ],
      ),
    ];
  }

  @override
  Future<ConversationThread> createConversation({
    String? projectId,
    String? title,
  }) async {
    return ConversationThread(
      id: 'conv-${_uuid.v4()}',
      title: title ?? 'New Home Design Chat',
      projectId: projectId,
      updatedAt: DateTime.now(),
      messages: [
        ChatMessage(
          id: 'msg-${_uuid.v4()}',
          role: MessageRole.assistant,
          content: welcomeMessage,
          createdAt: DateTime.now(),
          suggestions: MockSeedData.initialPrompts,
        ),
      ],
    );
  }

  @override
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String text,
    required List<MessageAttachment> attachments,
    required String modelKey,
    required List<String> enabledPluginKeys,
    DesignConcept? selectedDesign,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 650));
    final lower = text.toLowerCase();
    final now = DateTime.now();

    final shouldGenerateDesigns = attachments.isNotEmpty ||
        lower.contains('generate') ||
        lower.contains('concept') ||
        lower.contains('3 design') ||
        lower.contains('palette') ||
        lower.contains('dining') ||
        lower.contains('natural lighting') ||
        lower.contains('modify') ||
        lower.contains('budget-friendly') ||
        lower.contains('warm') ||
        (lower.contains('living room') && !lower.contains('furniture'));

    if (lower.contains('furniture') || lower.contains('product') || lower.contains('sofa')) {
      return ChatMessage(
        id: 'msg-${_uuid.v4()}',
        role: MessageRole.assistant,
        type: MessageContentType.productCarousel,
        content:
            "Here are matching pieces from verified multi-seller partners on Chaukath that pair cleanly with a warm wooden living room:",
        products: MockSeedData.products,
        suggestions: const [
          'Estimate total cost for these items',
          'Find a carpenter for TV wall',
          'Compare lighting options',
        ],
        createdAt: now,
        isMockSimulated: true,
      );
    }

    if (lower.contains('cost') ||
        lower.contains('budget') ||
        lower.contains('estimate') ||
        lower.contains('quotation') ||
        lower.contains('material')) {
      return ChatMessage(
        id: 'msg-${_uuid.v4()}',
        role: MessageRole.assistant,
        type: MessageContentType.costBreakdown,
        content:
            "Here is an indicative renovation budget for a ~280 sq ft living room in Bengaluru (using ${modelKey.toUpperCase()} profile). Prices vary by finish and contractor quotes:",
        costBreakdown: const CostBreakdown(
          title: 'Estimated Living Room Budget',
          totalMin: 120000,
          totalMax: 150000,
          disclaimer:
              'Simulated Phase 1 estimate. Connect live vendors & AI cost engine in Phase 3 for binding quotes.',
          items: [
            CostLineItem(
              category: 'Furniture & Seating',
              description: '3-seater linen sofa, walnut coffee table & wool rug',
              amountMin: 64000,
              amountMax: 72000,
            ),
            CostLineItem(
              category: 'Carpentry & TV Wall',
              description: 'Fluted walnut veneer panel + floating console',
              amountMin: 34000,
              amountMax: 46000,
            ),
            CostLineItem(
              category: 'Lighting & Electrical',
              description: 'Brass pendant, concealed LED cove & dimmer wiring',
              amountMin: 12000,
              amountMax: 18000,
            ),
            CostLineItem(
              category: 'Paint & Installation',
              description: 'Warm ivory emulsion (2 coats) + final placement',
              amountMin: 10000,
              amountMax: 14000,
            ),
          ],
        ),
        suggestions: const [
          'Make it budget-friendly',
          'Find professionals',
          'Show matching furniture',
        ],
        createdAt: now,
        isMockSimulated: true,
      );
    }

    if (lower.contains('professional') ||
        lower.contains('designer') ||
        lower.contains('carpenter') ||
        lower.contains('electrician') ||
        lower.contains('contractor') ||
        lower.contains('book')) {
      return ChatMessage(
        id: 'msg-${_uuid.v4()}',
        role: MessageRole.assistant,
        type: MessageContentType.professionalList,
        content:
            "These verified professionals near Bengaluru match your living room execution scope. Tap a profile to view experience or request a quote:",
        professionals: MockSeedData.professionals,
        suggestions: const [
          'Estimate renovation costs',
          'Show matching furniture',
          'View my project progress',
        ],
        createdAt: now,
        isMockSimulated: true,
      );
    }

    if (shouldGenerateDesigns) {
      final isModification = lower.contains('palette') ||
          lower.contains('dining') ||
          lower.contains('natural lighting') ||
          lower.contains('modify') ||
          lower.contains('budget-friendly');

      final intro = attachments.isNotEmpty
          ? "Thanks for sharing your room photo! Based on its natural window light and layout, I've created 3 personalized design concepts (preview data):"
          : isModification
              ? "Updated your concepts with your preference (\"$text\"). Here are 3 refined options tuned to your room:"
              : "Here are 3 curated living room concepts crafted around warm woods, soft neutrals, and practical Indian apartment layouts (preview data):";

      return ChatMessage(
        id: 'msg-${_uuid.v4()}',
        role: MessageRole.assistant,
        type: MessageContentType.designOptions,
        content: intro,
        designs: MockSeedData.designs,
        suggestions: MockSeedData.designFollowUpChips,
        createdAt: now,
        isMockSimulated: true,
      );
    }

    if (lower.contains('plan my new home') || lower.contains('new home')) {
      return ChatMessage(
        id: 'msg-${_uuid.v4()}',
        role: MessageRole.assistant,
        content:
            "Let's plan your home step by step! Tell me:\n"
            "• Home size (e.g., 2 BHK / 3 BHK) and city\n"
            "• Priority rooms to start with\n"
            "• Approximate target budget in ₹\n\n"
            "You can also tap the photo button below to upload an empty room snapshot anytime.",
        suggestions: const [
          'Design my living room',
          'Estimate renovation costs',
          'Find professionals',
        ],
        createdAt: now,
        isMockSimulated: true,
      );
    }

    return ChatMessage(
      id: 'msg-${_uuid.v4()}',
      role: MessageRole.assistant,
      content:
          "Got it! I'm keeping this in context for your home plan. To tailor the best concept, share your room size, approximate budget (e.g., ₹1.2L – ₹1.5L), or attach a room photo—or pick a quick action below.",
      suggestions: const [
        'Generate 3 design concepts',
        'Show matching furniture',
        'Estimate renovation costs',
        'Find professionals',
      ],
      createdAt: now,
      isMockSimulated: true,
    );
  }
}

class MockMarketplaceRepository implements MarketplaceRepository {
  @override
  Future<List<MarketplaceProduct>> listProducts({
    String? category,
    String? query,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return MockSeedData.products.where((p) {
      final matchesCat =
          category == null || category == 'All' || p.category == category;
      final q = query?.trim().toLowerCase() ?? '';
      final matchesQ = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.seller.name.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
      return matchesCat && matchesQ;
    }).toList();
  }

  @override
  Future<MarketplaceProduct?> getProduct(String id) async {
    try {
      return MockSeedData.products.firstWhere((p) => p.id == id);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<ProfessionalProfile>> listProfessionals({
    String? category,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    if (category == null || category == 'All') {
      return MockSeedData.professionals;
    }
    return MockSeedData.professionals
        .where((p) => p.category == category)
        .toList();
  }

  @override
  Future<List<DesignConcept>> listDesigns() async {
    await Future<void>.delayed(const Duration(milliseconds: 100));
    return MockSeedData.designs;
  }
}

class MockPluginRepository implements PluginRepository {
  final Set<String> _enabledIds = MockSeedData.plugins
      .where((p) => p.isEnabled)
      .map((p) => p.id)
      .toSet();

  @override
  Future<List<PluginCapability>> listPlugins() async {
    return MockSeedData.plugins
        .map((p) => p.copyWith(isEnabled: _enabledIds.contains(p.id)))
        .toList();
  }

  @override
  Future<List<ModelProfile>> listModelProfiles() async {
    return MockSeedData.modelProfiles;
  }

  @override
  Future<void> setPluginEnabled(String pluginId, bool enabled) async {
    if (enabled) {
      _enabledIds.add(pluginId);
    } else {
      _enabledIds.remove(pluginId);
    }
  }
}
