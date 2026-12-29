import 'dart:typed_data';

/// Core domain models matching the normalized PostgreSQL / FastAPI contract.
/// Kept clean and immutable for Riverpod state management.

enum MessageRole { user, assistant, system }

enum MessageContentType {
  text,
  designOptions,
  productCarousel,
  professionalList,
  costBreakdown,
  actionCard,
}

enum ProjectStatus { planning, design, procurement, execution, completed }

extension ProjectStatusX on ProjectStatus {
  String get label => switch (this) {
        ProjectStatus.planning => 'Planning',
        ProjectStatus.design => 'Design',
        ProjectStatus.procurement => 'Procurement',
        ProjectStatus.execution => 'Execution',
        ProjectStatus.completed => 'Completed',
      };

  int get stepIndex => switch (this) {
        ProjectStatus.planning => 0,
        ProjectStatus.design => 1,
        ProjectStatus.procurement => 2,
        ProjectStatus.execution => 3,
        ProjectStatus.completed => 4,
      };
}

/// Logical model capability profile. Actual AI provider/model IDs live
/// exclusively on the FastAPI backend (`billing.MODEL_TAXONOMY`).
class ModelProfile {
  const ModelProfile({
    required this.id,
    required this.key,
    required this.name,
    required this.description,
    required this.badge,
    this.tierLabel = 'Starter',
    this.creditsPerMessage = 1,
    this.freeCreditEligible = true,
    this.requiresPaidCredits = false,
    this.performanceScore = 2,
    this.speedLabel = 'Instant',
    this.reasoningLabel = 'Good',
    this.visionLabel = 'Standard',
    this.minPackInr = 100,
    this.isDefault = false,
  });

  final String id;
  final String key; // standard (Core) | pro (Pro) | apex (Max)
  final String name;
  final String tierLabel;
  final String description;
  final String badge;
  final int creditsPerMessage;
  final bool freeCreditEligible;
  final bool requiresPaidCredits;
  final int performanceScore; // 1..5
  final String speedLabel;
  final String reasoningLabel;
  final String visionLabel;
  final int minPackInr;
  final bool isDefault;
}

/// Selectable AI plugin capability shown inside the expandable composer.
class PluginCapability {
  const PluginCapability({
    required this.id,
    required this.key,
    required this.name,
    required this.description,
    required this.iconName,
    this.isEnabled = false,
  });

  final String id;
  final String key;
  final String name;
  final String description;
  final String iconName;
  final bool isEnabled;

  PluginCapability copyWith({bool? isEnabled}) {
    return PluginCapability(
      id: id,
      key: key,
      name: name,
      description: description,
      iconName: iconName,
      isEnabled: isEnabled ?? this.isEnabled,
    );
  }
}

/// Actionable AI tool accessible via the expandable composer sheet.
class AiToolOption {
  const AiToolOption({
    required this.id,
    required this.label,
    required this.subtitle,
    required this.promptTemplate,
    required this.iconName,
  });

  final String id;
  final String label;
  final String subtitle;
  final String promptTemplate;
  final String iconName;
}

class MessageAttachment {
  const MessageAttachment({
    required this.id,
    required this.label,
    this.assetPath,
    this.localFilePath,
    this.previewBytes,
    this.storageKey,
    this.imageUrl,
    this.mimeType = 'image/jpeg',
  });

  final String id;
  final String label;
  final String? assetPath;
  final String? localFilePath;
  final Uint8List? previewBytes;
  final String? storageKey;
  final String? imageUrl;
  final String mimeType;
}

class CostLineItem {
  const CostLineItem({
    required this.category,
    required this.description,
    required this.amountMin,
    required this.amountMax,
  });

  final String category;
  final String description;
  final num amountMin;
  final num amountMax;
}

class CostBreakdown {
  const CostBreakdown({
    required this.title,
    required this.totalMin,
    required this.totalMax,
    required this.items,
    required this.disclaimer,
  });

  final String title;
  final num totalMin;
  final num totalMax;
  final List<CostLineItem> items;
  final String disclaimer;
}

class DesignConcept {
  const DesignConcept({
    required this.id,
    required this.title,
    required this.styleTag,
    required this.shortDescription,
    required this.imageAsset,
    this.imageUrl,
    this.sourceImageUrl,
    required this.budgetMin,
    required this.budgetMax,
    required this.rating,
    required this.reviewCount,
    required this.roomType,
    required this.whatsIncluded,
    required this.materialPalette,
    required this.productIds,
    required this.professionalIds,
    this.version = 1,
    this.isSaved = false,
    this.isSelected = false,
    this.isMockEstimate = true,
  });

  final String id;
  final String title;
  final String styleTag;
  final String shortDescription;
  final String imageAsset;
  final String? imageUrl;
  final String? sourceImageUrl;
  final num budgetMin;
  final num budgetMax;
  final double rating;
  final int reviewCount;
  final String roomType;
  final List<String> whatsIncluded;
  final List<String> materialPalette;
  final List<String> productIds;
  final List<String> professionalIds;
  final int version;
  final bool isSaved;
  final bool isSelected;
  final bool isMockEstimate;

  DesignConcept copyWith({
    String? title,
    String? shortDescription,
    num? budgetMin,
    num? budgetMax,
    int? version,
    bool? isSaved,
    bool? isSelected,
  }) {
    return DesignConcept(
      id: id,
      title: title ?? this.title,
      styleTag: styleTag,
      shortDescription: shortDescription ?? this.shortDescription,
      imageAsset: imageAsset,
      imageUrl: imageUrl,
      sourceImageUrl: sourceImageUrl,
      budgetMin: budgetMin ?? this.budgetMin,
      budgetMax: budgetMax ?? this.budgetMax,
      rating: rating,
      reviewCount: reviewCount,
      roomType: roomType,
      whatsIncluded: whatsIncluded,
      materialPalette: materialPalette,
      productIds: productIds,
      professionalIds: professionalIds,
      version: version ?? this.version,
      isSaved: isSaved ?? this.isSaved,
      isSelected: isSelected ?? this.isSelected,
      isMockEstimate: isMockEstimate,
    );
  }
}

class SellerInfo {
  const SellerInfo({
    required this.id,
    required this.name,
    required this.city,
    required this.rating,
    required this.isVerified,
    this.providerType = 'Furniture',
    this.onboardingStatus = 'pending_review',
  });

  final String id;
  final String name;
  final String city;
  final double rating;
  final bool isVerified;
  final String providerType;
  final String onboardingStatus;
}

class MarketplaceProduct {
  const MarketplaceProduct({
    required this.id,
    required this.name,
    required this.category,
    required this.price,
    required this.imageAsset,
    this.imageUrl,
    required this.seller,
    required this.availability,
    required this.deliveryEstimate,
    required this.description,
    required this.dimensions,
    required this.material,
    required this.specs,
    required this.rating,
    required this.reviewCount,
    this.requiresQuote = false,
    this.brand,
    this.unitLabel = 'piece',
    this.widthCm,
    this.depthCm,
    this.heightCm,
    this.coverageSqft,
    this.colorFinish,
    this.hexCode,
    this.stockQty,
    this.warrantyMonths,
    this.moq = 1,
    this.fitStatus,
    this.fitNote,
  });

  final String id;
  final String name;
  final String category; // Furniture | Carpets | Paints | Lighting | Décor | Materials
  final num price;
  final String imageAsset;
  final String? imageUrl;
  final SellerInfo seller;
  final String availability;
  final String deliveryEstimate;
  final String description;
  final String dimensions;
  final String material;
  final Map<String, String> specs;
  final double rating;
  final int reviewCount;
  final bool requiresQuote;
  final String? brand;
  final String unitLabel;
  final double? widthCm;
  final double? depthCm;
  final double? heightCm;
  final double? coverageSqft;
  final String? colorFinish;
  final String? hexCode;
  final int? stockQty;
  final int? warrantyMonths;
  final int moq;
  final String? fitStatus;
  final String? fitNote;
}

class ProfessionalProfile {
  const ProfessionalProfile({
    required this.id,
    required this.name,
    required this.category,
    required this.specialization,
    required this.isVerified,
    required this.rating,
    required this.reviewCount,
    required this.experienceYears,
    required this.location,
    required this.consultationCharge,
    required this.chargeUnit,
    required this.bio,
    required this.avatarAsset,
    required this.completedProjects,
  });

  final String id;
  final String name;
  final String category; // Interior Designers | Carpenters | Electricians | ...
  final String specialization;
  final bool isVerified;
  final double rating;
  final int reviewCount;
  final int experienceYears;
  final String location;
  final num consultationCharge;
  final String chargeUnit;
  final String bio;
  final String avatarAsset;
  final int completedProjects;
}

class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.type = MessageContentType.text,
    this.attachments = const [],
    this.designs = const [],
    this.products = const [],
    this.professionals = const [],
    this.costBreakdown,
    this.suggestions = const [],
    this.roomContext,
    this.roomOverviewUrl,
    this.roomOverviewMode,
    this.roomOverviewNote,
    this.isMockSimulated = false,
  });

  final String id;
  final MessageRole role;
  final String content;
  final DateTime createdAt;
  final MessageContentType type;
  final List<MessageAttachment> attachments;
  final List<DesignConcept> designs;
  final List<MarketplaceProduct> products;
  final List<ProfessionalProfile> professionals;
  final CostBreakdown? costBreakdown;
  final List<String> suggestions;
  final Map<String, dynamic>? roomContext;
  final String? roomOverviewUrl;
  final String? roomOverviewMode; // panorama | multiview_sheet
  final String? roomOverviewNote;
  final bool isMockSimulated;
}

class ProjectMilestone {
  const ProjectMilestone({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.isCompleted,
    this.isCurrent = false,
  });

  final String id;
  final String title;
  final String subtitle;
  final bool isCompleted;
  final bool isCurrent;
}

class QuotationRecord {
  const QuotationRecord({
    required this.id,
    required this.projectId,
    required this.providerName,
    required this.scope,
    required this.estimatedAmount,
    required this.status, // Requested | Pending Review | Received | Accepted
    required this.createdAt,
  });

  final String id;
  final String projectId;
  final String providerName;
  final String scope;
  final num estimatedAmount;
  final String status;
  final DateTime createdAt;
}

class OrderRecord {
  const OrderRecord({
    required this.id,
    required this.itemName,
    required this.sellerName,
    required this.amount,
    required this.status,
    required this.eta,
    required this.imageAsset,
  });

  final String id;
  final String itemName;
  final String sellerName;
  final num amount;
  final String status;
  final String eta;
  final String imageAsset;
}

class HomeProject {
  const HomeProject({
    required this.id,
    required this.name,
    required this.propertyType,
    required this.roomName,
    required this.location,
    required this.status,
    required this.budgetTarget,
    required this.spentOrCommitted,
    required this.heroImageAsset,
    required this.createdAt,
    required this.conversationId,
    this.selectedDesignId,
    this.nextStepTitle,
    this.nextStepSubtitle,
    this.productIds = const [],
    this.professionalIds = const [],
    this.milestones = const [],
  });

  final String id;
  final String name;
  final String propertyType;
  final String roomName;
  final String location;
  final ProjectStatus status;
  final num budgetTarget;
  final num spentOrCommitted;
  final String heroImageAsset;
  final DateTime createdAt;
  final String conversationId;
  final String? selectedDesignId;
  final String? nextStepTitle;
  final String? nextStepSubtitle;
  final List<String> productIds;
  final List<String> professionalIds;
  final List<ProjectMilestone> milestones;

  HomeProject copyWith({
    String? name,
    ProjectStatus? status,
    String? selectedDesignId,
    String? heroImageAsset,
    List<String>? productIds,
    List<String>? professionalIds,
    num? spentOrCommitted,
  }) {
    return HomeProject(
      id: id,
      name: name ?? this.name,
      propertyType: propertyType,
      roomName: roomName,
      location: location,
      status: status ?? this.status,
      budgetTarget: budgetTarget,
      spentOrCommitted: spentOrCommitted ?? this.spentOrCommitted,
      heroImageAsset: heroImageAsset ?? this.heroImageAsset,
      createdAt: createdAt,
      conversationId: conversationId,
      selectedDesignId: selectedDesignId ?? this.selectedDesignId,
      nextStepTitle: nextStepTitle,
      nextStepSubtitle: nextStepSubtitle,
      productIds: productIds ?? this.productIds,
      professionalIds: professionalIds ?? this.professionalIds,
      milestones: milestones,
    );
  }
}

class ConversationThread {
  const ConversationThread({
    required this.id,
    required this.title,
    required this.updatedAt,
    required this.messages,
    this.projectId,
    this.activeRoomType,
    this.activeDesignId,
  });

  final String id;
  final String title;
  final DateTime updatedAt;
  final List<ChatMessage> messages;
  final String? projectId;
  final String? activeRoomType;
  final String? activeDesignId;

  ConversationThread copyWith({
    String? title,
    DateTime? updatedAt,
    List<ChatMessage>? messages,
    String? projectId,
    String? activeRoomType,
    String? activeDesignId,
  }) {
    return ConversationThread(
      id: id,
      title: title ?? this.title,
      updatedAt: updatedAt ?? this.updatedAt,
      messages: messages ?? this.messages,
      projectId: projectId ?? this.projectId,
      activeRoomType: activeRoomType ?? this.activeRoomType,
      activeDesignId: activeDesignId ?? this.activeDesignId,
    );
  }
}

class UserProfile {
  const UserProfile({
    required this.id,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.city,
    required this.avatarAsset,
  });

  final String id;
  final String fullName;
  final String email;
  final String phone;
  final String city;
  final String avatarAsset;
}

class ExploreCategory {
  const ExploreCategory({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.imageAsset,
    required this.filterKey,
  });

  final String id;
  final String title;
  final String subtitle;
  final String imageAsset;
  final String filterKey;
}
