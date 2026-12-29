import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/config/app_config.dart';
import '../core/network/dio_client.dart';
import '../data/mock/mock_seed_data.dart';
import '../shared/models/domain_models.dart';
import 'auth_providers.dart';

class ModelWallet {
  const ModelWallet({
    required this.modelTierKey,
    required this.name,
    required this.tierLabel,
    required this.badge,
    required this.freeCredits,
    required this.paidCredits,
    required this.totalCredits,
    required this.creditsPerMessage,
    required this.minPackInr,
    required this.freeCreditEligible,
  });

  final String modelTierKey; // standard | pro | apex
  final String name;
  final String tierLabel;
  final String badge;
  final int freeCredits;
  final int paidCredits;
  final int totalCredits;
  final int creditsPerMessage;
  final int minPackInr;
  final bool freeCreditEligible;

  bool get hasCredits => totalCredits >= creditsPerMessage;

  factory ModelWallet.fromJson(Map<String, dynamic> json) => ModelWallet(
        modelTierKey: json['model_tier_key']?.toString() ?? 'standard',
        name: json['name']?.toString() ?? 'Core',
        tierLabel: json['tier_label']?.toString() ?? 'Good Output',
        badge: json['badge']?.toString() ?? 'Fast',
        freeCredits: (json['free_credits'] as num?)?.toInt() ?? 0,
        paidCredits: (json['paid_credits'] as num?)?.toInt() ?? 0,
        totalCredits: (json['total_credits'] as num?)?.toInt() ?? 0,
        creditsPerMessage: (json['credits_per_message'] as num?)?.toInt() ?? 1,
        minPackInr: (json['min_pack_inr'] as num?)?.toInt() ?? 100,
        freeCreditEligible: json['free_credit_eligible'] == true,
      );

  static const List<ModelWallet> defaults = [
    ModelWallet(
      modelTierKey: 'standard',
      name: 'Core',
      tierLabel: 'Good Output',
      badge: 'Fast · Free Trial',
      freeCredits: 500,
      paidCredits: 0,
      totalCredits: 500,
      creditsPerMessage: 1,
      minPackInr: 100,
      freeCreditEligible: true,
    ),
    ModelWallet(
      modelTierKey: 'pro',
      name: 'Pro',
      tierLabel: 'Better Output',
      badge: 'High Accuracy',
      freeCredits: 0,
      paidCredits: 0,
      totalCredits: 0,
      creditsPerMessage: 5,
      minPackInr: 200,
      freeCreditEligible: false,
    ),
    ModelWallet(
      modelTierKey: 'apex',
      name: 'Max',
      tierLabel: 'Best Output',
      badge: 'Peak Quality',
      freeCredits: 0,
      paidCredits: 0,
      totalCredits: 0,
      creditsPerMessage: 12,
      minPackInr: 500,
      freeCreditEligible: false,
    ),
  ];
}

class BillingSummary {
  const BillingSummary({
    required this.freeCreditsBalance,
    required this.paidCreditsBalance,
    required this.totalCreditsBalance,
    required this.wallets,
    required this.subscriptionTier,
    required this.subscriptionStatus,
    required this.inrPerCredit,
    required this.imageRenderCredits,
    required this.paintPreviewCredits,
    required this.paymentMode,
  });

  final int freeCreditsBalance;
  final int paidCreditsBalance;
  final int totalCreditsBalance;
  final List<ModelWallet> wallets;
  final String subscriptionTier;
  final String subscriptionStatus;
  final double inrPerCredit;
  final int imageRenderCredits;
  final int paintPreviewCredits;
  final String paymentMode;

  bool get hasPaidCredits => paidCreditsBalance > 0;

  ModelWallet walletFor(String key) {
    final norm = switch (key) {
      'advanced' => 'pro',
      'creative' => 'apex',
      _ => key,
    };
    return wallets.firstWhere(
      (w) => w.modelTierKey == norm,
      orElse: () => wallets.isNotEmpty ? wallets.first : ModelWallet.defaults.first,
    );
  }

  factory BillingSummary.fromJson(Map<String, dynamic> json) {
    final parsedWallets = (json['wallets'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(ModelWallet.fromJson)
        .toList();
    return BillingSummary(
      freeCreditsBalance: (json['free_credits_balance'] as num?)?.toInt() ?? 0,
      paidCreditsBalance: (json['paid_credits_balance'] as num?)?.toInt() ?? 0,
      totalCreditsBalance:
          (json['total_credits_balance'] as num?)?.toInt() ?? 0,
      wallets: parsedWallets.isNotEmpty ? parsedWallets : ModelWallet.defaults,
      subscriptionTier: json['subscription_tier']?.toString() ?? 'free',
      subscriptionStatus: json['subscription_status']?.toString() ?? 'active',
      inrPerCredit: (json['inr_per_credit'] as num?)?.toDouble() ?? 1.0,
      imageRenderCredits: (json['image_render_credits'] as num?)?.toInt() ?? 9,
      paintPreviewCredits:
          (json['paint_preview_credits'] as num?)?.toInt() ?? 0,
      paymentMode: json['payment_mode']?.toString() ?? 'pilot',
    );
  }

  static const BillingSummary mockDefault = BillingSummary(
    freeCreditsBalance: 500,
    paidCreditsBalance: 0,
    totalCreditsBalance: 500,
    wallets: ModelWallet.defaults,
    subscriptionTier: 'free',
    subscriptionStatus: 'active',
    inrPerCredit: 1.0,
    imageRenderCredits: 9,
    paintPreviewCredits: 0,
    paymentMode: 'pilot',
  );
}

class SubscriptionPlan {
  const SubscriptionPlan({
    required this.planKey,
    required this.modelTierKey,
    required this.name,
    required this.amountInr,
    required this.credits,
    required this.tagline,
    required this.badge,
    this.isPopular = false,
  });

  final String planKey;
  final String modelTierKey;
  final String name;
  final int amountInr;
  final int credits;
  final String tagline;
  final String badge;
  final bool isPopular;

  factory SubscriptionPlan.fromJson(Map<String, dynamic> json) =>
      SubscriptionPlan(
        planKey: json['plan_key']?.toString() ?? '',
        modelTierKey: json['model_tier_key']?.toString() ?? 'standard',
        name: json['name']?.toString() ?? '',
        amountInr: (json['amount_inr'] as num?)?.toInt() ?? 100,
        credits: (json['credits'] as num?)?.toInt() ?? 100,
        tagline: json['tagline']?.toString() ?? '',
        badge: json['badge']?.toString() ?? '',
        isPopular: json['is_popular'] == true,
      );

  static const Map<String, List<SubscriptionPlan>> defaultsByModel = {
    'standard': [
      SubscriptionPlan(
        planKey: 'core_100',
        modelTierKey: 'standard',
        name: 'Core 100',
        amountInr: 100,
        credits: 100,
        tagline: 'Quick recharge for everyday design chats',
        badge: 'Starts at ₹100',
      ),
      SubscriptionPlan(
        planKey: 'core_500',
        modelTierKey: 'standard',
        name: 'Core 500',
        amountInr: 500,
        credits: 500,
        tagline: 'Full room planning & product discovery',
        badge: 'Popular',
        isPopular: true,
      ),
      SubscriptionPlan(
        planKey: 'core_1000',
        modelTierKey: 'standard',
        name: 'Core 1,000',
        amountInr: 1000,
        credits: 1000,
        tagline: 'Entire home planning & ongoing edits',
        badge: 'Best Value',
      ),
    ],
    'pro': [
      SubscriptionPlan(
        planKey: 'pro_200',
        modelTierKey: 'pro',
        name: 'Pro 200',
        amountInr: 200,
        credits: 200,
        tagline: 'Try better accuracy on 1–2 rooms',
        badge: 'Starts at ₹200',
      ),
      SubscriptionPlan(
        planKey: 'pro_500',
        modelTierKey: 'pro',
        name: 'Pro 500',
        amountInr: 500,
        credits: 500,
        tagline: 'High-accuracy redesigns & contractor scopes',
        badge: 'Most Popular',
        isPopular: true,
      ),
      SubscriptionPlan(
        planKey: 'pro_1200',
        modelTierKey: 'pro',
        name: 'Pro 1,200',
        amountInr: 1200,
        credits: 1200,
        tagline: '2–3 BHK full planning with concept renders',
        badge: 'Homeowner',
      ),
      SubscriptionPlan(
        planKey: 'pro_2400',
        modelTierKey: 'pro',
        name: 'Pro 2,400',
        amountInr: 2400,
        credits: 2400,
        tagline: 'Heavy multi-room & repeat project usage',
        badge: 'Studio Pack',
      ),
    ],
    'apex': [
      SubscriptionPlan(
        planKey: 'max_500',
        modelTierKey: 'apex',
        name: 'Max 500',
        amountInr: 500,
        credits: 500,
        tagline: 'Peak output quality on your hero room',
        badge: 'Starts at ₹500',
      ),
      SubscriptionPlan(
        planKey: 'max_1200',
        modelTierKey: 'apex',
        name: 'Max 1,200',
        amountInr: 1200,
        credits: 1200,
        tagline: 'Full apartment layout, fit checks & styling',
        badge: 'Most Popular',
        isPopular: true,
      ),
      SubscriptionPlan(
        planKey: 'max_2400',
        modelTierKey: 'apex',
        name: 'Max 2,400',
        amountInr: 2400,
        credits: 2400,
        tagline: 'End-to-end luxury renovation intelligence',
        badge: 'Flagship Pack',
      ),
      SubscriptionPlan(
        planKey: 'max_5000',
        modelTierKey: 'apex',
        name: 'Max 5,000',
        amountInr: 5000,
        credits: 5000,
        tagline: 'Large villas, duplexes & power planners',
        badge: 'Power Users',
      ),
    ],
  };
}

class CreditLedgerEntry {
  const CreditLedgerEntry({
    required this.id,
    required this.txType,
    required this.creditsDelta,
    required this.note,
    required this.createdAt,
    this.assistantTierName,
  });

  final String id;
  final String txType;
  final int creditsDelta;
  final String note;
  final String createdAt;
  final String? assistantTierName;

  factory CreditLedgerEntry.fromJson(Map<String, dynamic> json) =>
      CreditLedgerEntry(
        id: json['id']?.toString() ?? '',
        txType: json['tx_type']?.toString() ?? '',
        creditsDelta: (json['credits_delta'] as num?)?.toInt() ?? 0,
        note: json['note']?.toString() ?? '',
        createdAt: json['created_at']?.toString() ?? '',
        assistantTierName: json['assistant_tier_name']?.toString(),
      );
}

final liveModelProfilesProvider =
    FutureProvider<List<ModelProfile>>((ref) async {
  if (AppConfig.useMockData) return MockSeedData.modelProfiles;
  try {
    final dio = ref.watch(dioProvider);
    final res = await dio.get<List<dynamic>>('/models');
    final list = (res.data ?? []).whereType<Map<String, dynamic>>().map((j) {
      return ModelProfile(
        id: 'model-${j['key']}',
        key: j['key']?.toString() ?? 'standard',
        name: j['name']?.toString() ?? 'Core',
        tierLabel: j['tier_label']?.toString() ?? 'Good Output',
        badge: j['badge']?.toString() ?? 'Fast',
        description: j['description']?.toString() ?? '',
        creditsPerMessage: (j['credits_per_message'] as num?)?.toInt() ?? 1,
        freeCreditEligible: j['free_credit_eligible'] != false,
        requiresPaidCredits: j['requires_paid_credits'] == true,
        performanceScore: (j['performance_score'] as num?)?.toInt() ?? 3,
        speedLabel: j['speed_label']?.toString() ?? 'Fastest',
        reasoningLabel: j['reasoning_label']?.toString() ?? 'Good',
        visionLabel: j['vision_label']?.toString() ?? 'Standard',
        minPackInr: (j['min_pack_inr'] as num?)?.toInt() ?? 100,
        isDefault: j['is_default'] == true,
      );
    }).toList();
    return list.isNotEmpty ? list : MockSeedData.modelProfiles;
  } catch (_) {
    return MockSeedData.modelProfiles;
  }
});

final billingSummaryProvider = FutureProvider<BillingSummary>((ref) async {
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  if (AppConfig.useMockData || userId == null) {
    return BillingSummary.mockDefault;
  }
  try {
    final dio = ref.watch(dioProvider);
    final res = await dio.get<Map<String, dynamic>>('/billing/summary');
    if (res.data == null) return BillingSummary.mockDefault;
    return BillingSummary.fromJson(res.data!);
  } catch (_) {
    return BillingSummary.mockDefault;
  }
});

final billingPlansByModelProvider =
    FutureProvider<Map<String, List<SubscriptionPlan>>>((ref) async {
  if (AppConfig.useMockData) return SubscriptionPlan.defaultsByModel;
  try {
    final dio = ref.watch(dioProvider);
    final res = await dio.get<Map<String, dynamic>>('/billing/plans');
    final rawMap = res.data?['plans_by_model'];
    if (rawMap is Map<String, dynamic> && rawMap.isNotEmpty) {
      final out = <String, List<SubscriptionPlan>>{};
      rawMap.forEach((k, v) {
        if (v is List) {
          out[k] = v
              .whereType<Map<String, dynamic>>()
              .map(SubscriptionPlan.fromJson)
              .toList();
        }
      });
      if (out.isNotEmpty) return out;
    }
    return SubscriptionPlan.defaultsByModel;
  } catch (_) {
    return SubscriptionPlan.defaultsByModel;
  }
});

final billingLedgerProvider =
    FutureProvider.autoDispose<List<CreditLedgerEntry>>((ref) async {
  final userId = ref.watch(authProvider.select((s) => s.user?.id));
  if (AppConfig.useMockData || userId == null) return const [];
  try {
    final dio = ref.watch(dioProvider);
    final res = await dio.get<List<dynamic>>('/billing/ledger');
    return (res.data ?? [])
        .whereType<Map<String, dynamic>>()
        .map(CreditLedgerEntry.fromJson)
        .toList();
  } catch (_) {
    return const [];
  }
});
