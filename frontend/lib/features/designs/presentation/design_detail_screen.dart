import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/mock/mock_seed_data.dart';
import '../../../data/repositories/api_repositories.dart';
import '../../../providers/app_providers.dart';
import '../../../shared/models/domain_models.dart';
import '../../../shared/widgets/before_after_slider.dart';
import '../../../shared/widgets/common_widgets.dart';
import '../../../shared/widgets/full_screen_image_viewer.dart';

/// Design Details screen with hero image, rating, INR budget, and 3 tabs:
/// Design Plan | Products | Services — closely matching the visual reference.
class DesignDetailScreen extends ConsumerStatefulWidget {
  const DesignDetailScreen({super.key, required this.designId});
  final String designId;

  @override
  ConsumerState<DesignDetailScreen> createState() => _DesignDetailScreenState();
}

class _DesignDetailScreenState extends ConsumerState<DesignDetailScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  DesignConcept? _liveFetched;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    if (!AppConfig.useMockData &&
        RegExp(r'^[0-9a-fA-F\-]{36}$').hasMatch(widget.designId)) {
      Future.microtask(_loadLiveDesign);
    }
  }

  Future<void> _loadLiveDesign() async {
    try {
      final res = await ref
          .read(dioProvider)
          .get<Map<String, dynamic>>('/designs/${widget.designId}');
      if (res.data != null && mounted) {
        setState(() => _liveFetched = parseDesignJson(res.data!));
      }
    } catch (_) {
      // Keep chat-resolved design if offline
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  DesignConcept? _resolveDesign() {
    if (_liveFetched != null) return _liveFetched;
    // Check current chat messages first for real Bedrock renders
    for (final msg in ref.read(chatControllerProvider).messages) {
      for (final d in msg.designs) {
        if (d.id == widget.designId) return d;
      }
    }
    if (AppConfig.useMockData) {
      return MockSeedData.designs.firstWhere(
        (d) => d.id == widget.designId,
        orElse: () => MockSeedData.designs[1],
      );
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final design = _resolveDesign();
    if (design == null) {
      return Scaffold(
        backgroundColor: AppColors.primaryBg,
        appBar: AppBar(title: const Text('Design Details')),
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.primaryAccent),
        ),
      );
    }
    final isSaved = ref.watch(savedDesignsProvider).contains(design.id);
    final theme = Theme.of(context);
    final productPool = ref.watch(liveProductsProvider).valueOrNull ??
        (AppConfig.useMockData ? MockSeedData.products : const []);
    final proPool = ref.watch(liveProfessionalsProvider).valueOrNull ??
        (AppConfig.useMockData ? MockSeedData.professionals : const []);
    final matchingProducts = design.productIds.isEmpty
        ? productPool
        : productPool.where((p) => design.productIds.contains(p.id)).toList();
    final matchingPros = design.professionalIds.isEmpty
        ? proPool
        : proPool.where((p) => design.professionalIds.contains(p.id)).toList();

    return Scaffold(
      backgroundColor: AppColors.primaryBg,
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverAppBar(
            expandedHeight: 270,
            pinned: true,
            backgroundColor: AppColors.primaryBg,
            leading: Padding(
              padding: const EdgeInsets.all(8),
              child: CircleAvatar(
                backgroundColor: Colors.white.withValues(alpha: 0.9),
                child: IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, size: 20),
                  color: AppColors.textPrimary,
                  onPressed: () => context.pop(),
                ),
              ),
            ),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: CircleAvatar(
                  backgroundColor: Colors.white.withValues(alpha: 0.9),
                  child: IconButton(
                    tooltip: 'Expand & Download',
                    icon: const Icon(Icons.download_rounded, size: 19),
                    color: AppColors.textPrimary,
                    onPressed: () => FullScreenImageViewer.open(
                      context,
                      title: design.title,
                      imageUrl: design.imageUrl,
                      assetPath: design.imageAsset,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: CircleAvatar(
                  backgroundColor: Colors.white.withValues(alpha: 0.9),
                  child: IconButton(
                    icon: const Icon(Icons.share_outlined, size: 19),
                    color: AppColors.textPrimary,
                    onPressed: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Share link copied for ${design.title}'),
                        ),
                      );
                    },
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 12),
                child: CircleAvatar(
                  backgroundColor: Colors.white.withValues(alpha: 0.9),
                  child: IconButton(
                    icon: Icon(
                      isSaved
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 19,
                    ),
                    color: isSaved
                        ? AppColors.secondaryAccent
                        : AppColors.textPrimary,
                    onPressed: () => ref
                        .read(savedDesignsProvider.notifier)
                        .toggle(design.id),
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: (design.sourceImageUrl != null &&
                      design.sourceImageUrl!.isNotEmpty &&
                      design.imageUrl != null &&
                      design.imageUrl!.isNotEmpty)
                  ? BeforeAfterSlider(
                      beforeUrl: design.sourceImageUrl!,
                      afterUrl: design.imageUrl!,
                      fallbackAsset: design.imageAsset,
                      height: 300,
                    )
                  : (design.imageUrl != null && design.imageUrl!.isNotEmpty)
                      ? Image.network(
                          design.imageUrl!,
                          headers: const {'ngrok-skip-browser-warning': 'true'},
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Image.asset(design.imageAsset, fit: BoxFit.cover),
                        )
                      : Image.asset(design.imageAsset, fit: BoxFit.cover),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(design.title, style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 4),
                  Text(
                    design.shortDescription,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (design.reviewCount > 0) ...[
                        const Icon(
                          Icons.star_rounded,
                          size: 17,
                          color: Color(0xFFD69A2D),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${design.rating} (${design.reviewCount} reviews)',
                          style: theme.textTheme.labelMedium,
                        ),
                        const SizedBox(width: 14),
                      ],
                      if (design.budgetMax > 0) ...[
                        const Icon(
                          Icons.account_balance_wallet_outlined,
                          size: 15,
                          color: AppColors.secondaryAccent,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          CurrencyFormatter.formatCompactRange(
                            design.budgetMin,
                            design.budgetMax,
                          ),
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: AppColors.secondaryAccent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (design.sourceImageUrl != null &&
                      design.sourceImageUrl!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Drag the image slider above to compare Before & After.',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: AppColors.primaryAccent,
                        fontSize: 11,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  if (design.isMockEstimate)
                    const MockPreviewBanner(
                      label: 'Illustrative design & budget estimate',
                    ),
                ],
              ),
            ),
          ),
          SliverPersistentHeader(
            pinned: true,
            delegate: _StickyTabBarDelegate(
              TabBar(
                controller: _tabController,
                labelColor: AppColors.primaryAccent,
                unselectedLabelColor: AppColors.textSecondary,
                indicatorColor: AppColors.primaryAccent,
                indicatorWeight: 2.5,
                labelStyle: theme.textTheme.titleSmall,
                tabs: const [
                  Tab(text: 'Design Plan'),
                  Tab(text: 'Products'),
                  Tab(text: 'Services'),
                ],
              ),
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            // Tab 1: Design Plan
            ListView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
              children: [
                Text("What's included?", style: theme.textTheme.titleMedium),
                const SizedBox(height: 12),
                ...design.whatsIncluded.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 11),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          decoration: BoxDecoration(
                            color: AppColors.secondaryBg,
                            borderRadius: BorderRadius.circular(9),
                          ),
                          child: const Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: AppColors.primaryAccent,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(item, style: theme.textTheme.bodyMedium),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text('Material Palette', style: theme.textTheme.titleMedium),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: design.materialPalette
                      .map(
                        (mat) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.cardBg,
                            borderRadius: BorderRadius.circular(999),
                            boxShadow: AppTokens.cardShadow,
                          ),
                          child: Text(mat, style: theme.textTheme.labelMedium),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 20),
                // Soft sage callout card inspired by screenshot
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.sageTint,
                    borderRadius: BorderRadius.circular(AppTokens.radiusLg),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        color: AppColors.primaryAccent,
                        size: 22,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Ready to turn this into reality?',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: AppColors.primaryAccent,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              'Add products from verified sellers, book professionals, or request a custom quotation.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.textPrimary.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    ref
                        .read(chatControllerProvider.notifier)
                        .selectDesign(design.id);
                    context.go('/home');
                    ref.read(chatControllerProvider.notifier).sendMessage(
                          'Modify ${design.title}: adjust color palette and make it budget-friendly.',
                        );
                  },
                  icon: const Icon(Icons.auto_awesome_outlined, size: 17),
                  label: const Text('Modify Design in AI Chat'),
                ),
              ],
            ),

            // Tab 2: Matching Products
            ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
              itemCount: matchingProducts.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final product = matchingProducts[index];
                return InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  onTap: () => context.push('/products/${product.id}'),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      boxShadow: AppTokens.cardShadow,
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.asset(
                            product.imageAsset,
                            width: 78,
                            height: 78,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                product.name,
                                style: theme.textTheme.titleSmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${product.seller.name} · ${product.deliveryEstimate}',
                                style: theme.textTheme.bodySmall,
                              ),
                              const SizedBox(height: 6),
                              Text(
                                CurrencyFormatter.format(product.price),
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: AppColors.primaryAccent,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          style: IconButton.styleFrom(
                            backgroundColor: AppColors.sageTint,
                            foregroundColor: AppColors.primaryAccent,
                          ),
                          icon: const Icon(Icons.add_shopping_cart_rounded,
                              size: 18),
                          onPressed: () {
                            ref.read(cartProvider.notifier).add(product.id);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Added ${product.name} to cart'),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

            // Tab 3: Recommended Professionals / Services
            ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
              itemCount: matchingPros.length,
              separatorBuilder: (_, __) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final pro = matchingPros[index];
                return Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.cardBg,
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    boxShadow: AppTokens.cardShadow,
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundImage: AssetImage(pro.avatarAsset),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    pro.name,
                                    style: theme.textTheme.titleSmall,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (pro.isVerified) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.verified_rounded,
                                      size: 14, color: AppColors.success),
                                ],
                              ],
                            ),
                            Text(
                              '${pro.category} · ${pro.experienceYears} yrs exp',
                              style: theme.textTheme.bodySmall,
                            ),
                            Text(
                              '${CurrencyFormatter.format(pro.consultationCharge)} / ${pro.chargeUnit}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: AppColors.secondaryAccent,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(74, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                        ),
                        onPressed: () => context.push('/professionals'),
                        child: const Text('Book', style: TextStyle(fontSize: 12.5)),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          decoration: const BoxDecoration(
            color: AppColors.cardBg,
            border: Border(top: BorderSide(color: AppColors.divider)),
          ),
          child: ElevatedButton.icon(
            onPressed: () {
              final convId =
                  ref.read(chatControllerProvider).activeConversationId;
              final project = ref
                  .read(projectsProvider.notifier)
                  .createFromDesign(design, convId);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text('Started project: ${project.name}')),
              );
              context.push('/projects/${project.id}');
            },
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: const Text('Start Project'),
          ),
        ),
      ),
    );
  }
}

class _StickyTabBarDelegate extends SliverPersistentHeaderDelegate {
  const _StickyTabBarDelegate(this.tabBar);
  final TabBar tabBar;

  @override
  double get minExtent => tabBar.preferredSize.height;

  @override
  double get maxExtent => tabBar.preferredSize.height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.primaryBg,
        border: Border(bottom: BorderSide(color: AppColors.divider)),
      ),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(covariant _StickyTabBarDelegate oldDelegate) => false;
}
