import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/mock/mock_seed_data.dart';
import '../../../data/repositories/api_repositories.dart';
import '../../../providers/app_providers.dart';
import '../../../shared/models/domain_models.dart';
import '../../../shared/widgets/common_widgets.dart';

final _liveSavedDesignsProvider =
    FutureProvider.autoDispose<List<DesignConcept>>((ref) async {
  if (AppConfig.useMockData) return const [];
  final dio = ref.watch(dioProvider);
  final res = await dio.get<List<dynamic>>('/designs', queryParameters: {'saved_only': true});
  return (res.data ?? [])
      .whereType<Map<String, dynamic>>()
      .map(parseDesignJson)
      .toList();
});

final _liveQuotationsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (AppConfig.useMockData) return const [];
  final dio = ref.watch(dioProvider);
  final res = await dio.get<List<dynamic>>('/quotations');
  return (res.data ?? []).whereType<Map<String, dynamic>>().toList();
});

final _liveOrdersProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (AppConfig.useMockData) return const [];
  final dio = ref.watch(dioProvider);
  final res = await dio.get<List<dynamic>>('/orders');
  return (res.data ?? []).whereType<Map<String, dynamic>>().toList();
});

final _liveSwatchBookingsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  if (AppConfig.useMockData) return const [];
  final dio = ref.watch(dioProvider);
  final res = await dio.get<List<dynamic>>('/trust/swatch-bookings');
  return (res.data ?? []).whereType<Map<String, dynamic>>().toList();
});

/// Projects hub: Active Projects, Saved Designs, Quotations, and Orders.
class ProjectsScreen extends ConsumerWidget {
  const ProjectsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider);
    final savedDesignIds = ref.watch(savedDesignsProvider);
    final quotations = ref.watch(quotationsProvider);
    final liveSaved = ref.watch(_liveSavedDesignsProvider).valueOrNull ?? const [];
    final liveQuotes = ref.watch(_liveQuotationsProvider).valueOrNull ?? const [];
    final liveOrders = ref.watch(_liveOrdersProvider).valueOrNull ?? const [];
    final liveSwatches =
        ref.watch(_liveSwatchBookingsProvider).valueOrNull ?? const [];
    final savedDesigns = AppConfig.useMockData
        ? MockSeedData.designs
            .where((d) => savedDesignIds.contains(d.id))
            .toList()
        : liveSaved;
    final theme = Theme.of(context);

    return DefaultTabController(
      length: 4,
      child: Scaffold(
        backgroundColor: AppColors.primaryBg,
        appBar: AppBar(
          title: const Text('Projects'),
          centerTitle: false,
          actions: [
            TextButton.icon(
              onPressed: () {
                ref
                    .read(chatControllerProvider.notifier)
                    .startNewConversation(title: 'New Room Plan');
                context.go('/home');
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New Plan'),
            ),
            const SizedBox(width: 6),
          ],
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: AppColors.primaryAccent,
            unselectedLabelColor: AppColors.textSecondary,
            indicatorColor: AppColors.primaryAccent,
            labelStyle: theme.textTheme.titleSmall,
            tabs: const [
              Tab(text: 'Active'),
              Tab(text: 'Saved Designs'),
              Tab(text: 'Quotations'),
              Tab(text: 'Orders'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            // Active Projects
            projects.isEmpty
                ? _EmptyTabState(
                    icon: Icons.home_work_outlined,
                    title: 'No active projects yet',
                    subtitle: 'Start designing a room in chat to track milestones here.',
                    ctaLabel: 'Open AI Chat',
                    onTap: () => context.go('/home'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: projects.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 14),
                    itemBuilder: (context, index) =>
                        _ProjectSummaryCard(project: projects[index]),
                  ),

            // Saved Designs
            savedDesigns.isEmpty
                ? _EmptyTabState(
                    icon: Icons.auto_awesome_outlined,
                    title: 'No saved designs yet',
                    subtitle: 'Generate a concept or wall paint preview and tap save.',
                    ctaLabel: 'Try Paint / Erase',
                    onTap: () => context.push('/paint-preview'),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: savedDesigns.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final design = savedDesigns[index];
                      return InkWell(
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                        onTap: () => context.push('/designs/${design.id}'),
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius:
                                BorderRadius.circular(AppTokens.radiusMd),
                            boxShadow: AppTokens.cardShadow,
                          ),
                          child: Row(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: (design.imageUrl != null &&
                                        design.imageUrl!.isNotEmpty)
                                    ? Image.network(
                                        design.imageUrl!,
                                        width: 82,
                                        height: 82,
                                        fit: BoxFit.cover,
                                        headers: const {
                                          'ngrok-skip-browser-warning': 'true',
                                        },
                                        errorBuilder: (_, __, ___) =>
                                            Image.asset(
                                          design.imageAsset,
                                          width: 82,
                                          height: 82,
                                          fit: BoxFit.cover,
                                        ),
                                      )
                                    : Image.asset(
                                        design.imageAsset,
                                        width: 82,
                                        height: 82,
                                        fit: BoxFit.cover,
                                      ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(design.title,
                                        style: theme.textTheme.titleMedium),
                                    Text(design.roomType,
                                        style: theme.textTheme.bodySmall),
                                    const SizedBox(height: 6),
                                    Text(
                                      CurrencyFormatter.formatCompactRange(
                                        design.budgetMin,
                                        design.budgetMax,
                                      ),
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                        color: AppColors.secondaryAccent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const Icon(Icons.chevron_right_rounded,
                                  color: AppColors.textTertiary),
                            ],
                          ),
                        ),
                      );
                    },
                  ),

            // Quotations
            (!AppConfig.useMockData ? liveQuotes.isEmpty : quotations.isEmpty)
                ? _EmptyTabState(
                    icon: Icons.request_quote_outlined,
                    title: 'No quotations yet',
                    subtitle: 'Compare quotes side-by-side once you request them from pros or sellers.',
                    ctaLabel: 'Find Professionals',
                    onTap: () => context.push('/professionals'),
                  )
                : !AppConfig.useMockData
                    ? Column(
                        children: [
                          if (liveQuotes.length >= 2)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                              child: OutlinedButton.icon(
                                onPressed: () => _showCompareQuotesSheet(
                                  context,
                                  ref,
                                  liveQuotes.first['project_id']?.toString() ?? '',
                                ),
                                icon: const Icon(Icons.compare_arrows_rounded, size: 18),
                                label: const Text('Compare Quotes Side-by-Side'),
                              ),
                            ),
                          Expanded(
                            child: ListView.separated(
                              padding: const EdgeInsets.all(16),
                              itemCount: liveQuotes.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final q = liveQuotes[index];
                                return Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: AppColors.cardBg,
                                    borderRadius:
                                        BorderRadius.circular(AppTokens.radiusMd),
                                    boxShadow: AppTokens.cardShadow,
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              q['provider_name']?.toString() ??
                                                  'Quotation Request',
                                              style: theme.textTheme.titleSmall,
                                            ),
                                          ),
                                          StatusPill(
                                            label:
                                                q['status']?.toString() ?? 'requested',
                                            backgroundColor: AppColors.warningBg,
                                            foregroundColor: AppColors.warning,
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Text(q['scope']?.toString() ?? '',
                                          style: theme.textTheme.bodySmall),
                                      const SizedBox(height: 8),
                                      Text(
                                        CurrencyFormatter.format(
                                            num.tryParse(q['estimated_amount']
                                                        ?.toString() ??
                                                    '0') ??
                                                0),
                                        style: theme.textTheme.titleMedium?.copyWith(
                                          color: AppColors.primaryAccent,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: quotations.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final q = quotations[index];
                return Container(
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
                          Expanded(
                            child: Text(
                              q.providerName,
                              style: theme.textTheme.titleSmall,
                            ),
                          ),
                          StatusPill(
                            label: q.status,
                            backgroundColor: q.status == 'Received'
                                ? AppColors.successBg
                                : AppColors.warningBg,
                            foregroundColor: q.status == 'Received'
                                ? AppColors.success
                                : AppColors.warning,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(q.scope, style: theme.textTheme.bodySmall),
                      const SizedBox(height: 8),
                      Text(
                        CurrencyFormatter.format(q.estimatedAmount),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.primaryAccent,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

            // Orders & Swatch Visits
            (AppConfig.useMockData
                    ? MockSeedData.orders.isEmpty
                    : (liveOrders.isEmpty && liveSwatches.isEmpty))
                ? _EmptyTabState(
                    icon: Icons.shopping_bag_outlined,
                    title: 'No orders or visits yet',
                    subtitle: 'Book a ₹499 refundable swatch box/visit or browse verified furniture & paints.',
                    ctaLabel: 'Explore Marketplace',
                    onTap: () => context.go('/explore'),
                  )
                : !AppConfig.useMockData
                    ? RefreshIndicator(
                        color: AppColors.primaryAccent,
                        onRefresh: () async {
                          ref.invalidate(_liveOrdersProvider);
                          ref.invalidate(_liveSwatchBookingsProvider);
                        },
                        child: ListView(
                          padding: const EdgeInsets.all(16),
                          children: [
                            if (liveSwatches.isNotEmpty) ...[
                              Text(
                                'Swatch Boxes & Showroom Visits',
                                style: theme.textTheme.titleMedium,
                              ),
                              const SizedBox(height: 10),
                              ...liveSwatches.map(
                                (b) => Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: _SwatchBookingCard(
                                    booking: b,
                                    onCheckedIn: () => ref
                                        .invalidate(_liveSwatchBookingsProvider),
                                  ),
                                ),
                              ),
                              if (liveOrders.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                Text(
                                  'Orders · 70/30 Escrow Protection',
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 10),
                              ],
                            ],
                            ...liveOrders.map(
                              (order) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _LiveOrderTrustCard(
                                  order: order,
                                  onChanged: () =>
                                      ref.invalidate(_liveOrdersProvider),
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: MockSeedData.orders.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final order = MockSeedData.orders[index];
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.cardBg,
                          borderRadius:
                              BorderRadius.circular(AppTokens.radiusMd),
                          boxShadow: AppTokens.cardShadow,
                        ),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.asset(
                                order.imageAsset,
                                width: 68,
                                height: 68,
                                fit: BoxFit.cover,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(order.itemName,
                                      style: theme.textTheme.titleSmall),
                                  Text(
                                    '${order.sellerName} · ${order.id}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        order.eta,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                          color: AppColors.success,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      Text(
                                        CurrencyFormatter.format(order.amount),
                                        style: theme.textTheme.titleSmall,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ],
        ),
      ),
    );
  }
}

class _EmptyTabState extends StatelessWidget {
  const _EmptyTabState({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.ctaLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String ctaLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 42, color: AppColors.textTertiary),
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(subtitle,
                style: theme.textTheme.bodySmall, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: onTap, child: Text(ctaLabel)),
          ],
        ),
      ),
    );
  }
}

Future<void> _showCompareQuotesSheet(
  BuildContext context,
  WidgetRef ref,
  String projectId,
) async {
  if (projectId.isEmpty) return;
  try {
    final res = await ref.read(dioProvider).get<Map<String, dynamic>>(
          '/quotations/compare',
          queryParameters: {'project_id': projectId},
        );
    final data = res.data ?? {};
    final quotes = (data['quotes'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final lowestId = data['lowest_quote_id']?.toString();
    final spread = num.tryParse(data['spread_amount']?.toString() ?? '0') ?? 0;
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Quote Comparison', style: Theme.of(ctx).textTheme.headlineSmall),
              Text(
                'Price spread: ${CurrencyFormatter.format(spread)}',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
              const SizedBox(height: 12),
              ...quotes.map((q) {
                final isLowest = q['id']?.toString() == lowestId;
                return ListTile(
                  tileColor: isLowest ? AppColors.sageTint : AppColors.cardBg,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                  ),
                  title: Text(q['provider_name']?.toString() ?? 'Provider'),
                  subtitle: Text(
                    '${q['scope'] ?? ''}${q['is_verified'] == true ? " · Verified" : ""}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        CurrencyFormatter.format(
                            num.tryParse(q['estimated_amount']?.toString() ?? '0') ?? 0),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (isLowest)
                        const Text(
                          'Lowest',
                          style: TextStyle(
                            fontSize: 10,
                            color: AppColors.primaryAccent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load quote comparison.')),
      );
    }
  }
}

class _ProjectSummaryCard extends StatelessWidget {
  const _ProjectSummaryCard({required this.project});
  final HomeProject project;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusLg),
      onTap: () => context.push('/projects/${project.id}'),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(AppTokens.radiusLg),
          boxShadow: AppTokens.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: Image.asset(
                    project.heroImageAsset,
                    width: 78,
                    height: 78,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        project.name,
                        style: theme.textTheme.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      StatusPill(label: project.status.label),
                      const SizedBox(height: 6),
                      Text(
                        '${project.roomName} · ${project.location}',
                        style: theme.textTheme.bodySmall,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ProjectProgressStepper(activeStep: project.status.stepIndex),
            if (project.nextStepTitle != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.sageTint,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_available_outlined,
                      size: 18,
                      color: AppColors.primaryAccent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            project.nextStepTitle!,
                            style: theme.textTheme.titleSmall?.copyWith(
                              color: AppColors.primaryAccent,
                              fontSize: 12.5,
                            ),
                          ),
                          if (project.nextStepSubtitle != null)
                            Text(
                              project.nextStepSubtitle!,
                              style: theme.textTheme.bodySmall
                                  ?.copyWith(fontSize: 11.5),
                            ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.primaryAccent,
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Reusable horizontal project stage stepper matching the reference screenshot.
class ProjectProgressStepper extends StatelessWidget {
  const ProjectProgressStepper({super.key, required this.activeStep});
  final int activeStep;

  static const List<String> _labels = [
    'Planning',
    'Design',
    'Products',
    'Execution',
    'Done',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: List.generate(_labels.length, (i) {
        final isDone = i < activeStep;
        final isCurrent = i == activeStep;
        return Expanded(
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Container(
                      height: 2.5,
                      color: i == 0
                          ? Colors.transparent
                          : (i <= activeStep
                              ? AppColors.primaryAccent
                              : AppColors.divider),
                    ),
                  ),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: (isDone || isCurrent)
                          ? AppColors.primaryAccent
                          : Colors.white,
                      border: Border.all(
                        color: (isDone || isCurrent)
                            ? AppColors.primaryAccent
                            : AppColors.borderSubtle,
                        width: 1.5,
                      ),
                    ),
                    child: isDone
                        ? const Icon(Icons.check_rounded,
                            size: 13, color: Colors.white)
                        : isCurrent
                            ? const Center(
                                child: CircleAvatar(
                                  radius: 3.5,
                                  backgroundColor: Colors.white,
                                ),
                              )
                            : null,
                  ),
                  Expanded(
                    child: Container(
                      height: 2.5,
                      color: i == _labels.length - 1
                          ? Colors.transparent
                          : (i < activeStep
                              ? AppColors.primaryAccent
                              : AppColors.divider),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              Text(
                _labels[i],
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight:
                      isCurrent ? FontWeight.w700 : FontWeight.w500,
                  color: (isDone || isCurrent)
                      ? AppColors.primaryAccent
                      : AppColors.textTertiary,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}

class _SwatchBookingCard extends ConsumerWidget {
  const _SwatchBookingCard({
    required this.booking,
    required this.onCheckedIn,
  });

  final Map<String, dynamic> booking;
  final VoidCallback onCheckedIn;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isBox = booking['booking_type']?.toString() == 'swatch_box';
    final status = booking['status']?.toString() ?? 'requested';
    final code = booking['qr_checkin_code']?.toString() ?? '';
    final isCheckedIn = status == 'checked_in' || status == 'credited';

    return Container(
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
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: AppColors.sageTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  isBox ? Icons.inventory_2_outlined : Icons.store_outlined,
                  color: AppColors.primaryAccent,
                  size: 19,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      booking['product_name']?.toString() ??
                          (isBox ? 'Swatch Box Request' : 'Showroom Visit'),
                      style: theme.textTheme.titleSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      '${isBox ? "Swatch Box" : "Showroom Visit"} · ${booking['seller_name'] ?? "Partner"}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              StatusPill(
                label: isCheckedIn ? 'Checked In' : status.replaceAll('_', ' '),
                backgroundColor:
                    isCheckedIn ? AppColors.successBg : AppColors.warningBg,
                foregroundColor:
                    isCheckedIn ? AppColors.success : AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.secondaryBg,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Row(
              children: [
                const Icon(Icons.qr_code_2_rounded,
                    size: 18, color: AppColors.primaryAccent),
                const SizedBox(width: 8),
                SelectableText(
                  code,
                  style: theme.textTheme.titleSmall?.copyWith(
                    letterSpacing: 1.4,
                    color: AppColors.primaryAccent,
                  ),
                ),
                const Spacer(),
                Text(
                  '₹499 refundable',
                  style: theme.textTheme.labelSmall,
                ),
              ],
            ),
          ),
          if (!isCheckedIn) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () async {
                  try {
                    await ref.read(dioProvider).post<Map<String, dynamic>>(
                          '/trust/swatch-bookings/${booking['id']}/checkin',
                        );
                    onCheckedIn();
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Checked in with $code')),
                      );
                    }
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Could not check in right now.'),
                        ),
                      );
                    }
                  }
                },
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 17),
                label: const Text('Mark QR Check-In'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LiveOrderTrustCard extends ConsumerStatefulWidget {
  const _LiveOrderTrustCard({
    required this.order,
    required this.onChanged,
  });

  final Map<String, dynamic> order;
  final VoidCallback onChanged;

  @override
  ConsumerState<_LiveOrderTrustCard> createState() =>
      _LiveOrderTrustCardState();
}

class _LiveOrderTrustCardState extends ConsumerState<_LiveOrderTrustCard> {
  bool _busy = false;

  ({String label, Color bg, Color fg}) _escrowPill(String raw) {
    switch (raw) {
      case 'qc_approved_70_released':
        return (
          label: '70% Released · QC OK',
          bg: AppColors.sageTint,
          fg: AppColors.primaryAccent,
        );
      case 'snag_frozen':
        return (
          label: '30% Frozen · Snag',
          bg: const Color(0xFFFDECEC),
          fg: Colors.red.shade800,
        );
      case 'completed_released':
        return (
          label: 'Released · Complete',
          bg: AppColors.successBg,
          fg: AppColors.success,
        );
      case 'held_70_30':
        return (
          label: 'Held · 70/30 Escrow',
          bg: AppColors.warningBg,
          fg: AppColors.warning,
        );
      default:
        return (
          label: 'Pending Payment',
          bg: AppColors.secondaryBg,
          fg: AppColors.textSecondary,
        );
    }
  }

  Future<void> _confirmDelivery() async {
    setState(() => _busy = true);
    try {
      await ref
          .read(dioProvider)
          .post<Map<String, dynamic>>('/orders/${widget.order['id']}/confirm-delivery');
      widget.onChanged();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Delivery confirmed! Order marked complete.'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not confirm delivery. Please retry.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openSnagSheet() async {
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _SnagReportSheet(
        orderId: widget.order['id'].toString(),
        dio: ref.read(dioProvider),
      ),
    );
    if (submitted == true) {
      widget.onChanged();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final order = widget.order;
    final items = (order['items'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .toList();
    final summary = items.isEmpty
        ? 'Order'
        : items
            .map((i) => '${i['product_name'] ?? 'Item'} ×${i['quantity']}')
            .join(', ');
    final escrowRaw = order['escrow_status']?.toString() ?? 'pending_payment';
    final pill = _escrowPill(escrowRaw);
    final warrantyMonths = order['warranty_months'] ?? 12;
    final qcNotes = order['qc_notes']?.toString();
    final snagNote = order['snag_note']?.toString();
    final isComplete = escrowRaw == 'completed_released';

    return Container(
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
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  summary,
                  style: theme.textTheme.titleSmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              StatusPill(
                label: pill.label,
                backgroundColor: pill.bg,
                foregroundColor: pill.fg,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text(
                CurrencyFormatter.format(
                  num.tryParse(order['total_amount']?.toString() ?? '0') ?? 0,
                ),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: AppColors.primaryAccent,
                ),
              ),
              const Spacer(),
              Text(
                'Warranty: $warrantyMonths mo',
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
          if (qcNotes != null && qcNotes.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.sageTint,
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Text(
                'Pre-dispatch QC: $qcNotes',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
          if (snagNote != null && snagNote.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFFDECEC),
                borderRadius: BorderRadius.circular(AppTokens.radiusSm),
              ),
              child: Text(
                'Snag reported (30% frozen): $snagNote',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: Colors.red.shade900,
                ),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            '70% releases on pre-dispatch QC proof; 30% stays held until you confirm delivery.',
            style: theme.textTheme.labelSmall?.copyWith(fontSize: 10.5),
          ),
          if (!isComplete) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _openSnagSheet,
                    icon: const Icon(Icons.report_problem_outlined, size: 16),
                    label: const Text('Report Snag'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : _confirmDelivery,
                    icon: const Icon(Icons.check_circle_outline, size: 16),
                    label: const Text('Confirm Delivery'),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SnagReportSheet extends StatefulWidget {
  const _SnagReportSheet({required this.orderId, required this.dio});
  final String orderId;
  final Dio dio;

  @override
  State<_SnagReportSheet> createState() => _SnagReportSheetState();
}

class _SnagReportSheetState extends State<_SnagReportSheet> {
  final _noteCtrl = TextEditingController();
  String? _uploadedKey;
  bool _uploading = false;
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      final bytes = await picked.readAsBytes();
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: picked.name),
      });
      final res =
          await widget.dio.post<Map<String, dynamic>>('/uploads', data: form);
      if (!mounted) return;
      setState(() {
        _uploadedKey = res.data?['storage_key']?.toString();
        _uploading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _uploading = false;
        _error = 'Photo upload failed. You can still submit the snag note.';
      });
    }
  }

  Future<void> _submit() async {
    if (_noteCtrl.text.trim().length < 5) {
      setState(() => _error = 'Please describe the issue (at least 5 characters).');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.dio.post<Map<String, dynamic>>(
        '/orders/${widget.orderId}/snag',
        data: {
          'snag_note': _noteCtrl.text.trim(),
          'snag_photo_key': _uploadedKey,
        },
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Could not submit snag report. Please retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Report Delivery Snag', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Reporting a snag immediately freezes the final 30% seller payout until resolved.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'What arrived damaged or mismatched?',
                hintText: 'e.g. Left armrest corner scratched during transit',
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _uploading ? null : _pickPhoto,
              icon: Icon(
                _uploadedKey != null
                    ? Icons.check_circle_outline
                    : Icons.add_a_photo_outlined,
                size: 17,
              ),
              label: Text(
                _uploading
                    ? 'Uploading photo...'
                    : (_uploadedKey != null
                        ? 'Photo attached'
                        : 'Attach Photo (optional)'),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: Colors.red.shade700),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade700,
                ),
                onPressed: _submitting ? null : _submit,
                child: _submitting
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text('Freeze 30% Payout & Report Snag'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
