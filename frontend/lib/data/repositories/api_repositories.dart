import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../../core/config/app_config.dart';
import '../../core/constants/app_assets.dart';
import '../../shared/models/domain_models.dart';
import 'contracts.dart';

/// Resolves relative backend `/api/v1/uploads/...` paths into absolute URLs.
String resolveBackendUrl(String? rawUrl) {
  if (rawUrl == null || rawUrl.isEmpty) return '';
  if (rawUrl.startsWith('http://') || rawUrl.startsWith('https://')) {
    return rawUrl;
  }
  final uri = Uri.parse(AppConfig.apiBaseUrl);
  final origin = '${uri.scheme}://${uri.authority}';
  return '$origin$rawUrl';
}

String _productAssetFor(String name, String category) {
  final lower = name.toLowerCase();
  if (lower.contains('sofa')) return AppAssets.productSofa;
  if (lower.contains('table')) return AppAssets.productCoffeeTable;
  if (lower.contains('pendant') || category == 'Lighting') {
    return AppAssets.productPendant;
  }
  if (lower.contains('rug') || category == 'Décor') return AppAssets.productRug;
  if (lower.contains('chair')) return AppAssets.productArmchair;
  return AppAssets.productSofa;
}

String _avatarAssetFor(String name) {
  final lower = name.toLowerCase();
  if (lower.contains('riya') ||
      lower.contains('neha') ||
      lower.contains('priya') ||
      lower.contains('ananya')) {
    return AppAssets.avatarDesignerF;
  }
  return AppAssets.avatarUserM;
}

MarketplaceProduct parseProductJson(Map<String, dynamic> json) {
  final seller = json['seller'] as Map<String, dynamic>? ?? {};
  final rawSpecs = json['specs_json'] as Map<String, dynamic>? ?? {};
  final fitCheck = json['fit_check'] as Map<String, dynamic>?;
  final name = json['name']?.toString() ?? '';
  final category = json['category']?.toString() ?? 'Furniture';
  final rawImgUrl = json['image_url']?.toString();
  final resolvedImgUrl =
      rawImgUrl != null && rawImgUrl.isNotEmpty ? resolveBackendUrl(rawImgUrl) : null;
  final coverage = (json['coverage_sqft'] as num?)?.toDouble();
  final widthCm = (json['width_cm'] as num?)?.toDouble();
  final depthCm = (json['depth_cm'] as num?)?.toDouble();
  final heightCm = (json['height_cm'] as num?)?.toDouble();
  String dims = json['dimensions']?.toString() ?? '';
  if (dims.isEmpty && widthCm != null && depthCm != null) {
    dims =
        '${widthCm.round()} × ${depthCm.round()}${heightCm != null ? " × ${heightCm.round()}" : ""} cm';
  } else if (dims.isEmpty && coverage != null) {
    dims = 'Covers ~${coverage.round()} sqft/coat';
  }

  return MarketplaceProduct(
    id: json['id'].toString(),
    name: name,
    category: category,
    brand: json['brand']?.toString(),
    unitLabel: json['unit_label']?.toString() ?? 'piece',
    price: num.tryParse(json['price']?.toString() ?? '0') ?? 0,
    imageAsset: _productAssetFor(name, category),
    imageUrl: resolvedImgUrl,
    seller: SellerInfo(
      id: seller['id']?.toString() ?? '',
      name: seller['business_name']?.toString() ?? 'Listed Seller',
      city: seller['city']?.toString() ?? 'India',
      rating: (seller['rating'] as num?)?.toDouble() ?? 0.0,
      isVerified: seller['is_verified'] == true,
      providerType: seller['provider_type']?.toString() ?? category,
      onboardingStatus: seller['onboarding_status']?.toString() ?? 'pending_review',
    ),
    availability: json['availability']?.toString() ?? 'In Stock',
    deliveryEstimate: json['delivery_estimate']?.toString() ?? '3–7 days',
    description: json['description']?.toString() ?? '',
    dimensions: dims,
    widthCm: widthCm,
    depthCm: depthCm,
    heightCm: heightCm,
    coverageSqft: coverage,
    colorFinish: json['color_finish']?.toString(),
    hexCode: json['hex_code']?.toString(),
    stockQty: (json['stock_qty'] as num?)?.toInt(),
    warrantyMonths: (json['warranty_months'] as num?)?.toInt(),
    moq: (json['moq'] as num?)?.toInt() ?? 1,
    material: json['material']?.toString() ?? '',
    specs: rawSpecs.map((k, v) => MapEntry(k, v.toString())),
    rating: 0.0,
    reviewCount: 0,
    requiresQuote: json['requires_quote'] == true,
    fitStatus: fitCheck?['status']?.toString(),
    fitNote: fitCheck?['note']?.toString(),
  );
}

ProfessionalProfile parseProJson(Map<String, dynamic> json) {
  final name = json['full_name']?.toString() ?? '';
  return ProfessionalProfile(
    id: json['id'].toString(),
    name: name,
    category: json['category']?.toString() ?? 'Interior Designers',
    specialization: json['specialization']?.toString() ?? '',
    isVerified: json['is_verified'] == true,
    rating: (json['rating'] as num?)?.toDouble() ?? 0.0,
    reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
    experienceYears: (json['experience_years'] as num?)?.toInt() ?? 1,
    location: json['service_location']?.toString() ?? 'India',
    consultationCharge:
        num.tryParse(json['consultation_charge']?.toString() ?? '0') ?? 0,
    chargeUnit: json['charge_unit']?.toString() ?? 'visit',
    bio: json['bio']?.toString() ?? '',
    avatarAsset: _avatarAssetFor(name),
    completedProjects: 0,
  );
}

DesignConcept parseDesignJson(Map<String, dynamic> json) {
  final rawUrl = json['image_url']?.toString();
  final resolved = rawUrl != null && rawUrl.isNotEmpty
      ? resolveBackendUrl(rawUrl)
      : null;
  final rawSrcUrl = json['source_image_url']?.toString();
  final resolvedSrc = rawSrcUrl != null && rawSrcUrl.isNotEmpty
      ? resolveBackendUrl(rawSrcUrl)
      : null;
  final roomType = json['room_type']?.toString() ?? 'Room';
  return DesignConcept(
    id: json['id'].toString(),
    title: json['title']?.toString() ?? '$roomType Concept',
    styleTag: json['style_tag']?.toString() ?? 'Custom',
    shortDescription: json['short_description']?.toString() ?? '',
    imageAsset: AppAssets.livingContemporaryLuxe,
    imageUrl: resolved,
    sourceImageUrl: resolvedSrc,
    budgetMin: num.tryParse(json['budget_min']?.toString() ?? '0') ?? 0,
    budgetMax: num.tryParse(json['budget_max']?.toString() ?? '0') ?? 0,
    rating: 0.0,
    reviewCount: 0,
    roomType: roomType,
    whatsIncluded: const [
      'AI-rendered concept grounded in your uploaded photo',
      'Dimensions & materials matched where catalog items fit',
      'Indicative INR estimate — confirm final quotes before ordering',
    ],
    materialPalette: const [],
    productIds: const [],
    professionalIds: const [],
    isSaved: json['is_saved'] == true,
    isMockEstimate: json['is_ai_mock'] == true,
  );
}

ChatMessage parseMessageJson(Map<String, dynamic> json) {
  final roleStr = json['role']?.toString() ?? 'assistant';
  final role = roleStr == 'user'
      ? MessageRole.user
      : roleStr == 'system'
          ? MessageRole.system
          : MessageRole.assistant;
  final meta = json['metadata_json'] as Map<String, dynamic>? ?? {};

  final products = (meta['products'] as List<dynamic>? ?? [])
      .whereType<Map<String, dynamic>>()
      .map(parseProductJson)
      .toList();
  final pros = (meta['professionals'] as List<dynamic>? ?? [])
      .whereType<Map<String, dynamic>>()
      .map(parseProJson)
      .toList();
  final designs = (meta['designs'] as List<dynamic>? ?? [])
      .whereType<Map<String, dynamic>>()
      .map(parseDesignJson)
      .toList();
  final suggestions = (meta['suggestions'] as List<dynamic>? ?? [])
      .map((e) => e.toString())
      .where((s) => s.trim().isNotEmpty)
      .toList();

  CostBreakdown? costBreakdown;
  final cbRaw = meta['cost_breakdown'];
  if (cbRaw is Map<String, dynamic>) {
    final items = (cbRaw['items'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(
          (item) => CostLineItem(
            category: item['category']?.toString() ?? 'Item',
            description: item['description']?.toString() ?? '',
            amountMin: num.tryParse(item['amount_min']?.toString() ?? '0') ?? 0,
            amountMax: num.tryParse(item['amount_max']?.toString() ?? '0') ?? 0,
          ),
        )
        .toList();
    if (items.isNotEmpty) {
      costBreakdown = CostBreakdown(
        title: cbRaw['title']?.toString() ?? 'Estimated Room Budget',
        totalMin: num.tryParse(cbRaw['total_min']?.toString() ?? '0') ?? 0,
        totalMax: num.tryParse(cbRaw['total_max']?.toString() ?? '0') ?? 0,
        items: items,
        disclaimer: cbRaw['disclaimer']?.toString() ??
            'Indicative estimate in INR.',
      );
    }
  }

  final attachments = (json['attachments'] as List<dynamic>? ?? [])
      .whereType<Map<String, dynamic>>()
      .map(
        (att) => MessageAttachment(
          id: att['id'].toString(),
          label: att['original_filename']?.toString() ?? 'room.jpg',
          storageKey: att['storage_key']?.toString(),
          imageUrl: (att['url']?.toString().isNotEmpty == true)
              ? resolveBackendUrl(att['url'].toString())
              : resolveBackendUrl('/api/v1/uploads/${att['storage_key']}'),
          mimeType: att['mime_type']?.toString() ?? 'image/jpeg',
        ),
      )
      .toList();

  final roomCtxRaw = meta['room_context'];
  final roomContext =
      roomCtxRaw is Map<String, dynamic> && roomCtxRaw.isNotEmpty
          ? roomCtxRaw
          : null;

  final type = designs.isNotEmpty
      ? MessageContentType.designOptions
      : costBreakdown != null
          ? MessageContentType.costBreakdown
          : products.isNotEmpty
              ? MessageContentType.productCarousel
              : pros.isNotEmpty
                  ? MessageContentType.professionalList
                  : MessageContentType.text;

  final rawOverviewUrl = meta['room_overview_url']?.toString();
  final roomOverviewUrl =
      (rawOverviewUrl != null && rawOverviewUrl.isNotEmpty)
          ? resolveBackendUrl(rawOverviewUrl)
          : null;

  return ChatMessage(
    id: json['id']?.toString() ?? 'msg-live',
    role: role,
    content: json['content']?.toString() ?? '',
    createdAt: DateTime.tryParse(json['created_at']?.toString() ?? '') ??
        DateTime.now(),
    type: type,
    attachments: attachments,
    designs: designs,
    products: products,
    professionals: pros,
    costBreakdown: costBreakdown,
    suggestions: suggestions,
    roomContext: roomContext,
    roomOverviewUrl: roomOverviewUrl,
    roomOverviewMode: meta['room_overview_mode']?.toString(),
    roomOverviewNote: meta['room_overview_note']?.toString(),
    isMockSimulated: meta['is_mock'] == true,
  );
}

/// Production FastAPI implementations backed by [Dio] + JWT Bearer auth.
class ApiConversationRepository implements ConversationRepository {
  ApiConversationRepository(this._dio);
  final Dio _dio;

  Future<Map<String, dynamic>> uploadImageBytes({
    required Uint8List bytes,
    required String filename,
    required String mimeType,
  }) async {
    final form = FormData.fromMap({
      'file': MultipartFile.fromBytes(
        bytes,
        filename: filename,
        contentType: DioMediaType.parse(mimeType),
      ),
    });
    final res = await _dio.post<Map<String, dynamic>>('/uploads', data: form);
    return res.data ?? {};
  }

  @override
  Future<List<ConversationThread>> listConversations() async {
    final res = await _dio.get<List<dynamic>>('/conversations');
    final items = res.data ?? [];
    return items.whereType<Map<String, dynamic>>().map((json) {
      return ConversationThread(
        id: json['id'].toString(),
        title: json['title']?.toString() ?? 'Home Design Chat',
        projectId: json['project_id']?.toString(),
        activeRoomType: json['active_room_type']?.toString(),
        updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
            DateTime.now(),
        messages: const [],
      );
    }).toList();
  }

  Future<List<ChatMessage>> getConversationMessages(String conversationId) async {
    final res = await _dio.get<Map<String, dynamic>>(
      '/conversations/$conversationId',
    );
    final rawMsgs = res.data?['messages'] as List<dynamic>? ?? [];
    return rawMsgs.whereType<Map<String, dynamic>>().map(parseMessageJson).toList();
  }

  @override
  Future<ConversationThread> createConversation({
    String? projectId,
    String? title,
  }) async {
    final res = await _dio.post<Map<String, dynamic>>(
      '/conversations',
      data: {
        if (projectId != null) 'project_id': projectId,
        'title': title ?? 'New Home Design Chat',
      },
    );
    final json = res.data ?? {};
    return ConversationThread(
      id: json['id'].toString(),
      title: json['title']?.toString() ?? 'New Home Design Chat',
      projectId: json['project_id']?.toString(),
      activeRoomType: json['active_room_type']?.toString(),
      updatedAt: DateTime.tryParse(json['updated_at']?.toString() ?? '') ??
          DateTime.now(),
      messages: const [],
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
    final uploadedRefs = <Map<String, dynamic>>[];
    for (final att in attachments) {
      if (att.storageKey != null) {
        uploadedRefs.add({
          'storage_key': att.storageKey,
          'original_filename': att.label,
          'mime_type': att.mimeType,
          'size_bytes': att.previewBytes?.length ?? 0,
        });
      } else if (att.previewBytes != null && att.previewBytes!.isNotEmpty) {
        final uploaded = await uploadImageBytes(
          bytes: att.previewBytes!,
          filename: att.label.isEmpty ? 'room.jpg' : att.label,
          mimeType: att.mimeType,
        );
        uploadedRefs.add({
          'storage_key': uploaded['storage_key'],
          'original_filename': uploaded['original_filename'] ?? att.label,
          'mime_type': uploaded['mime_type'] ?? att.mimeType,
          'size_bytes': uploaded['size_bytes'] ?? att.previewBytes!.length,
        });
      }
    }

    final res = await _dio.post<Map<String, dynamic>>(
      '/conversations/$conversationId/messages',
      data: {
        'content': text,
        'model_profile_key': modelKey,
        'enabled_plugins': enabledPluginKeys,
        if (selectedDesign != null &&
            RegExp(r'^[0-9a-fA-F\-]{36}$').hasMatch(selectedDesign.id))
          'selected_design_id': selectedDesign.id,
        'attachments': uploadedRefs,
      },
    );

    return parseMessageJson(res.data ?? {});
  }
}

class ApiMarketplaceRepository implements MarketplaceRepository {
  ApiMarketplaceRepository(this._dio);
  final Dio _dio;

  @override
  Future<List<MarketplaceProduct>> listProducts({
    String? category,
    String? query,
  }) async {
    final res = await _dio.get<List<dynamic>>(
      '/products',
      queryParameters: {
        if (category != null && category != 'All') 'category': category,
        if (query != null && query.isNotEmpty) 'q': query,
      },
    );
    return (res.data ?? [])
        .whereType<Map<String, dynamic>>()
        .map(parseProductJson)
        .toList();
  }

  @override
  Future<MarketplaceProduct?> getProduct(String id) async {
    try {
      final res = await _dio.get<Map<String, dynamic>>('/products/$id');
      return res.data != null ? parseProductJson(res.data!) : null;
    } catch (_) {
      return null;
    }
  }

  @override
  Future<List<ProfessionalProfile>> listProfessionals({
    String? category,
  }) async {
    final res = await _dio.get<List<dynamic>>(
      '/professionals',
      queryParameters: {
        if (category != null && category != 'All') 'category': category,
      },
    );
    return (res.data ?? [])
        .whereType<Map<String, dynamic>>()
        .map(parseProJson)
        .toList();
  }

  @override
  Future<List<DesignConcept>> listDesigns() async {
    final res = await _dio.get<List<dynamic>>('/designs');
    return (res.data ?? [])
        .whereType<Map<String, dynamic>>()
        .map(parseDesignJson)
        .toList();
  }
}
