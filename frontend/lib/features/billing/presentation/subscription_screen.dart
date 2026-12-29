import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../providers/app_providers.dart';
import '../../../providers/billing_providers.dart';
import '../../../shared/widgets/common_widgets.dart';

/// Model-wise subscriptions & credit wallets (Core / Pro / Max).
/// Every model has its own balance — zero real vendor model names exposed.
class SubscriptionScreen extends ConsumerStatefulWidget {
  const SubscriptionScreen({super.key, this.initialModelKey});
  final String? initialModelKey;

  @override
  ConsumerState<SubscriptionScreen> createState() => _SubscriptionScreenState();
}

class _SubscriptionScreenState extends ConsumerState<SubscriptionScreen> {
  late String _activeModelKey;
  late int _customAmount;
  String? _busyPlanKey;

  @override
  void initState() {
    super.initState();
    _activeModelKey = _normalizeKey(widget.initialModelKey);
    _customAmount = _minFor(_activeModelKey);
  }

  String _normalizeKey(String? raw) => switch (raw?.toLowerCase()) {
        'pro' || 'advanced' => 'pro',
        'apex' || 'max' || 'creative' => 'apex',
        _ => 'standard',
      };

  int _minFor(String key) => switch (key) {
        'pro' => 200,
        'apex' => 500,
        _ => 100,
      };

  Future<void> _activate({
    required String modelTierKey,
    String? planKey,
    int? customAmountInr,
  }) async {
    final busyKey = planKey ?? 'custom_${modelTierKey}_$customAmountInr';
    setState(() => _busyPlanKey = busyKey);
    if (AppConfig.useMockData) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      if (!mounted) return;
      setState(() => _busyPlanKey = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Preview mode: connect live backend to buy ${planKey ?? "₹$customAmountInr"} credits.',
          ),
        ),
      );
      return;
    }
    try {
      final dio = ref.read(dioProvider);
      final res = await dio.post<Map<String, dynamic>>(
        '/billing/subscribe',
        data: {
          'model_tier_key': modelTierKey,
          if (planKey != null) 'plan_key': planKey,
          if (customAmountInr != null) 'custom_amount_inr': customAmountInr,
        },
      );
      ref.invalidate(billingSummaryProvider);
      ref.invalidate(billingLedgerProvider);
      if (!mounted) return;
      final msg = res.data?['message']?.toString() ?? 'Credits added!';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not activate pack right now. Please retry.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _busyPlanKey = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = ref.watch(billingSummaryProvider).valueOrNull ??
        BillingSummary.mockDefault;
    final plansByModel = ref.watch(billingPlansByModelProvider).valueOrNull ??
        SubscriptionPlan.defaultsByModel;
    final models = ref.watch(modelProfilesProvider);
    final ledger = ref.watch(billingLedgerProvider).valueOrNull ?? const [];

    final activeModel = models.firstWhere(
      (m) => m.key == _activeModelKey,
      orElse: () => models.first,
    );
    final activeWallet = summary.walletFor(_activeModelKey);
    final activePlans = plansByModel[_activeModelKey] ??
        SubscriptionPlan.defaultsByModel[_activeModelKey] ??
        const [];
    final minAmount = _minFor(_activeModelKey);
    final sliderAmount = _customAmount < minAmount ? minAmount : _customAmount;

    return Scaffold(
      backgroundColor: AppColors.primaryBg,
      appBar: AppBar(
        title: const Text('Model Credits & Plans'),
      ),
      body: RefreshIndicator(
        color: AppColors.primaryAccent,
        onRefresh: () async {
          ref.invalidate(billingSummaryProvider);
          ref.invalidate(billingLedgerProvider);
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 36),
          children: [
            // All 3 per-model wallet cards side-by-side
            Text('Your Model Wallets', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Each intelligence tier has its own credit balance. Higher tiers use more credits per task for sharper, better output.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: summary.wallets.map((w) {
                final selected = w.modelTierKey == _activeModelKey;
                return Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: w.modelTierKey == 'apex' ? 0 : 8,
                    ),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      onTap: () {
                        setState(() {
                          _activeModelKey = w.modelTierKey;
                          _customAmount = _minFor(w.modelTierKey);
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: selected
                              ? AppColors.primaryAccent
                              : AppColors.cardBg,
                          borderRadius:
                              BorderRadius.circular(AppTokens.radiusMd),
                          border: Border.all(
                            color: selected
                                ? AppColors.primaryAccent
                                : AppColors.borderSubtle,
                          ),
                          boxShadow: AppTokens.cardShadow,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              w.name,
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: selected
                                    ? Colors.white
                                    : AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              w.tierLabel,
                              style: TextStyle(
                                fontSize: 10,
                                color: selected
                                    ? Colors.white70
                                    : AppColors.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${w.totalCredits}',
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                                color: selected
                                    ? Colors.white
                                    : AppColors.primaryAccent,
                              ),
                            ),
                            Text(
                              'credits',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: selected
                                    ? Colors.white70
                                    : AppColors.textTertiary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // Selected Model Details Banner
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.sageTint,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        '${activeModel.name} — ${activeModel.tierLabel}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryAccent,
                        ),
                      ),
                      const Spacer(),
                      StatusPill(
                        label: '${activeModel.creditsPerMessage}+ cr / task',
                        backgroundColor: AppColors.cardBg,
                        foregroundColor: AppColors.primaryAccent,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      ...List.generate(
                        5,
                        (idx) => Container(
                          width: 20,
                          height: 4.5,
                          margin: const EdgeInsets.only(right: 4),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(2),
                            color: idx < activeModel.performanceScore
                                ? AppColors.primaryAccent
                                : AppColors.divider,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${activeModel.speedLabel} · ${activeModel.reasoningLabel} · ${activeModel.visionLabel}',
                        style:
                            theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    activeModel.description,
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    activeWallet.freeCreditEligible
                        ? 'Balance: ${activeWallet.freeCredits} free + ${activeWallet.paidCredits} paid credits'
                        : 'Balance: ${activeWallet.paidCredits} paid credits (free Core credits apply only to Core)',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.primaryAccent,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Model-specific Packs
            Text(
              'Buy ${activeModel.name} Credits',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Starts at ${CurrencyFormatter.format(minAmount)} (${minAmount} credits · ₹1/credit). Adds directly to your ${activeModel.name} wallet.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 10),
            ...activePlans.map(
              (plan) => _PlanCard(
                plan: plan,
                isBusy: _busyPlanKey == plan.planKey,
                onTap: () => _activate(
                  modelTierKey: plan.modelTierKey,
                  planKey: plan.planKey,
                ),
              ),
            ),
            const SizedBox(height: 10),

            // Custom Top-Up for the active model
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.cardBg,
                borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                boxShadow: AppTokens.cardShadow,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Custom ${activeModel.name} Top-Up',
                          style: theme.textTheme.titleSmall),
                      Text(
                        '${CurrencyFormatter.format(sliderAmount)} = $sliderAmount cr',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.primaryAccent,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: sliderAmount.toDouble(),
                    min: minAmount.toDouble(),
                    max: 5000,
                    divisions: ((5000 - minAmount) / 100).round(),
                    activeColor: AppColors.primaryAccent,
                    onChanged: (v) =>
                        setState(() => _customAmount = (v / 100).round() * 100),
                  ),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      onPressed: _busyPlanKey != null
                          ? null
                          : () => _activate(
                                modelTierKey: _activeModelKey,
                                customAmountInr: sliderAmount,
                              ),
                      child: _busyPlanKey ==
                              'custom_${_activeModelKey}_$sliderAmount'
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              'Add $sliderAmount ${activeModel.name} Credits (${CurrencyFormatter.format(sliderAmount)})',
                            ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Honest notes
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.secondaryBg,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              ),
              child: Text(
                'Visual concept renders: ${summary.imageRenderCredits} paid credits per render · Exact Wall Paint Preview: Free (0 credits).\n'
                '${summary.paymentMode == "pilot" ? "Pilot mode: online payment gateway connects once Razorpay / Cashfree KYC goes live." : ""}',
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
            ),

            if (ledger.isNotEmpty) ...[
              const SizedBox(height: 22),
              Text('Recent Credit Activity',
                  style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              Container(
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                  boxShadow: AppTokens.cardShadow,
                ),
                child: Column(
                  children: List.generate(ledger.length, (i) {
                    final tx = ledger[i];
                    final isGain = tx.creditsDelta >= 0;
                    return Column(
                      children: [
                        ListTile(
                          dense: true,
                          leading: Icon(
                            isGain
                                ? Icons.add_circle_outline
                                : Icons.remove_circle_outline,
                            size: 19,
                            color: isGain
                                ? AppColors.success
                                : AppColors.textSecondary,
                          ),
                          title: Text(
                            tx.note.isNotEmpty
                                ? tx.note
                                : (tx.assistantTierName ?? tx.txType),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          trailing: Text(
                            isGain
                                ? '+${tx.creditsDelta}'
                                : '${tx.creditsDelta}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: isGain
                                  ? AppColors.success
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (i < ledger.length - 1) const Divider(height: 1),
                      ],
                    );
                  }),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlanCard extends StatelessWidget {
  const _PlanCard({
    required this.plan,
    required this.isBusy,
    required this.onTap,
  });

  final SubscriptionPlan plan;
  final bool isBusy;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: plan.isPopular ? AppColors.sageTint : AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        border: Border.all(
          color: plan.isPopular
              ? AppColors.primaryAccent
              : AppColors.borderSubtle,
          width: plan.isPopular ? 1.4 : 0.8,
        ),
        boxShadow: AppTokens.cardShadow,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(plan.name, style: theme.textTheme.titleMedium),
                    const SizedBox(width: 8),
                    StatusPill(
                      label: plan.badge,
                      backgroundColor: plan.isPopular
                          ? AppColors.primaryAccent
                          : AppColors.secondaryBg,
                      foregroundColor: plan.isPopular
                          ? Colors.white
                          : AppColors.textSecondary,
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${plan.credits} credits · ${plan.tagline}',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              minimumSize: const Size(0, 38),
            ),
            onPressed: isBusy ? null : onTap,
            child: isBusy
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Text(CurrencyFormatter.format(plan.amountInr)),
          ),
        ],
      ),
    );
  }
}
