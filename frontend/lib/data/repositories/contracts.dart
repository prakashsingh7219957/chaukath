import '../../shared/models/domain_models.dart';

/// Repository contracts separating Flutter UI from mock vs. FastAPI services.

abstract interface class ConversationRepository {
  Future<List<ConversationThread>> listConversations();
  Future<ConversationThread> createConversation({String? projectId, String? title});
  Future<ChatMessage> sendMessage({
    required String conversationId,
    required String text,
    required List<MessageAttachment> attachments,
    required String modelKey,
    required List<String> enabledPluginKeys,
    DesignConcept? selectedDesign,
  });
}

abstract interface class MarketplaceRepository {
  Future<List<MarketplaceProduct>> listProducts({String? category, String? query});
  Future<MarketplaceProduct?> getProduct(String id);
  Future<List<ProfessionalProfile>> listProfessionals({String? category});
  Future<List<DesignConcept>> listDesigns();
}

abstract interface class PluginRepository {
  Future<List<PluginCapability>> listPlugins();
  Future<List<ModelProfile>> listModelProfiles();
  Future<void> setPluginEnabled(String pluginId, bool enabled);
}
