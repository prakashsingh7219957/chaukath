import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/mock/mock_seed_data.dart';
import '../../../providers/app_providers.dart';
import '../../../shared/models/domain_models.dart';

/// Explore & multi-seller marketplace discovery screen.
class ExploreScreen extends ConsumerStatefulWidget {
  const ExploreScreen({super.key});

  @override
  ConsumerState<ExploreScreen> createState() => _ExploreScreenState();
}

class _ExploreScreenState extends ConsumerState<ExploreScreen> {
  String _selectedCategory = 'All';
  String _searchQuery = '';
  String _cityFilter = 'All';
  final List<String> _filters = const [
    'All',
    'Furniture',
    'Carpets',
    'Paints',
    'Lighting',
    'Décor',
    'Materials',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cartMap = ref.watch(cartProvider);
    final cartNotifier = ref.read(cartProvider.notifier);
    final totalCartItems = cartNotifier.totalItems;
    final totalCartAmount = cartNotifier.totalAmount;

    final allProducts = ref.watch(liveProductsProvider).valueOrNull ??
        (AppConfig.useMockData ? MockSeedData.products : const []);
    final userCity = ref.watch(currentUserProvider).city.trim();
    final filteredProducts = allProducts.where((p) {
      final matchCat =
          _selectedCategory == 'All' || p.category == _selectedCategory;
      final q = _searchQuery.trim().toLowerCase();
      final matchQ = q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.seller.name.toLowerCase().contains(q);
      final matchCity = _cityFilter == 'All' ||
          p.seller.city.toLowerCase().contains(_cityFilter.toLowerCase());
      return matchCat && matchQ && matchCity;
    }).toList();

    return Scaffold(
      backgroundColor: AppColors.primaryBg,
      appBar: AppBar(
        title: const Text('Explore'),
        centerTitle: false,
        actions: [
          IconButton(
            tooltip: 'Find Professionals',
            onPressed: () => context.push('/professionals'),
            icon: const Icon(Icons.engineering_outlined),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Badge(
              isLabelVisible: totalCartItems > 0,
              label: Text('$totalCartItems'),
              backgroundColor: AppColors.primaryAccent,
              child: IconButton(
                onPressed: () => _showCartSheet(context),
                icon: const Icon(Icons.shopping_cart_outlined),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          RefreshIndicator(
            color: AppColors.primaryAccent,
            onRefresh: () async {
              ref.invalidate(liveProductsProvider);
              await Future<void>.delayed(const Duration(milliseconds: 250));
            },
            child: CustomScrollView(
            slivers: [
              // Search Bar
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  child: TextField(
                    onChanged: (v) => setState(() => _searchQuery = v),
                    decoration: InputDecoration(
                      hintText: 'Search furniture, lighting, or sellers...',
                      prefixIcon: const Icon(
                        Icons.search_rounded,
                        color: AppColors.textSecondary,
                      ),
                      filled: true,
                      fillColor: AppColors.cardBg,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(999),
                        borderSide:
                            const BorderSide(color: AppColors.borderSubtle),
                      ),
                    ),
                  ),
                ),
              ),

              // Curated room & category strip
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Curated Spaces & Categories',
                            style: theme.textTheme.titleMedium,
                          ),
                          TextButton(
                            onPressed: () => context.push('/professionals'),
                            child: const Text('Find Pros'),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      height: 146,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                        scrollDirection: Axis.horizontal,
                        itemCount: MockSeedData.exploreCategories.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, index) {
                          final cat = MockSeedData.exploreCategories[index];
                          return InkWell(
                            borderRadius:
                                BorderRadius.circular(AppTokens.radiusMd),
                            onTap: () {
                              setState(() {
                                _selectedCategory =
                                    _filters.contains(cat.filterKey)
                                        ? cat.filterKey
                                        : 'All';
                              });
                            },
                            child: Container(
                              width: 146,
                              decoration: BoxDecoration(
                                borderRadius:
                                    BorderRadius.circular(AppTokens.radiusMd),
                                boxShadow: AppTokens.cardShadow,
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  Image.asset(cat.imageAsset, fit: BoxFit.cover),
                                  const DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topCenter,
                                        end: Alignment.bottomCenter,
                                        colors: [
                                          Color(0x05000000),
                                          Color(0xB31B1814),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 10,
                                    right: 10,
                                    bottom: 10,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          cat.title,
                                          style: theme.textTheme.titleSmall
                                              ?.copyWith(color: Colors.white),
                                        ),
                                        Text(
                                          cat.subtitle,
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                            color: Colors.white
                                                .withValues(alpha: 0.85),
                                            fontSize: 10,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),

              // Marketplace filter chips
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Verified Multi-Seller Marketplace',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ..._filters.map((filter) {
                              final selected = _selectedCategory == filter;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(filter),
                                  selected: selected,
                                  showCheckmark: false,
                                  onSelected: (_) =>
                                      setState(() => _selectedCategory = filter),
                                ),
                              );
                            }),
                            if (userCity.isNotEmpty)
                              FilterChip(
                                label: Text(_cityFilter == 'All'
                                    ? 'City: All'
                                    : 'City: $_cityFilter'),
                                selected: _cityFilter != 'All',
                                showCheckmark: false,
                                onSelected: (_) => setState(() {
                                  _cityFilter =
                                      _cityFilter == 'All' ? userCity : 'All';
                                }),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Product Grid
              if (filteredProducts.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.all(36),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.storefront_outlined,
                          size: 38,
                          color: AppColors.textTertiary,
                        ),
                        const SizedBox(height: 10),
                        const Text('No products listed in this category yet.'),
                        if (AppConfig.enablePartnerOnboarding) ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () =>
                                context.push('/provider-onboarding'),
                            icon: const Icon(Icons.add_business_outlined,
                                size: 17),
                            label: const Text('List your store / products'),
                          ),
                        ] else ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () => context.go('/home'),
                            icon: const Icon(Icons.auto_awesome_outlined,
                                size: 17),
                            label: const Text('Ask AI for Suggestions'),
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    6,
                    16,
                    cartMap.isNotEmpty ? 96 : 24,
                  ),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 2,
                      crossAxisSpacing: 12,
                      mainAxisSpacing: 12,
                      childAspectRatio: 0.72,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, index) =>
                          _MarketplaceGridCard(product: filteredProducts[index]),
                      childCount: filteredProducts.length,
                    ),
                  ),
                ),
            ],
          ),
          ),

          // Sticky dark forest green cart summary bar (matching screenshot)
          if (totalCartItems > 0)
            Positioned(
              left: 16,
              right: 16,
              bottom: 14,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryAccent,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                onPressed: () => _showCartSheet(context),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('View Cart ($totalCartItems)'),
                    Text(CurrencyFormatter.format(totalCartAmount)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  void _showCartSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final cart = ref.watch(cartProvider);
          final notifier = ref.read(cartProvider.notifier);
          final theme = Theme.of(context);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Your Cart', style: theme.textTheme.headlineSmall),
                  const SizedBox(height: 12),
                  if (cart.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: Text('Your cart is empty.')),
                    )
                  else ...[
                    ...cart.entries.map((entry) {
                      final pool = ref.watch(liveProductsProvider).valueOrNull ??
                          (AppConfig.useMockData
                              ? MockSeedData.products
                              : const []);
                      final match = pool.where((p) => p.id == entry.key);
                      if (match.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      final product = match.first;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: Image.asset(
                                product.imageAsset,
                                width: 52,
                                height: 52,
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
                                  Text(
                                    '${product.seller.name} · ${CurrencyFormatter.format(product.price)}',
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () =>
                                      notifier.decrement(product.id),
                                  icon: const Icon(
                                    Icons.remove_circle_outline,
                                    size: 20,
                                  ),
                                ),
                                Text('${entry.value}'),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  onPressed: () => notifier.add(product.id),
                                  icon: const Icon(
                                    Icons.add_circle_outline,
                                    size: 20,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    }),
                    const Divider(),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Subtotal', style: theme.textTheme.titleMedium),
                        Text(
                          CurrencyFormatter.format(notifier.totalAmount),
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: AppColors.primaryAccent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () async {
                          if (AppConfig.useMockData) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Preview mode: switch to live backend to submit real orders.',
                                ),
                              ),
                            );
                            return;
                          }
                          try {
                            final dio = ref.read(dioProvider);
                            final orderItems = cart.entries
                                .where((e) => RegExp(r'^[0-9a-fA-F\-]{36}$')
                                    .hasMatch(e.key))
                                .map((e) => {
                                      'product_id': e.key,
                                      'quantity': e.value,
                                    })
                                .toList();
                            if (orderItems.isEmpty) {
                              Navigator.pop(context);
                              return;
                            }
                            await dio.post<Map<String, dynamic>>(
                              '/orders',
                              data: {'items': orderItems},
                            );
                            notifier.clear();
                            if (context.mounted) {
                              Navigator.pop(context);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Order saved to PostgreSQL (pending confirmation).',
                                  ),
                                ),
                              );
                            }
                          } catch (_) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Could not place order. Please sign in and retry.',
                                  ),
                                ),
                              );
                            }
                          }
                        },
                        child: const Text('Request Order Confirmation'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _MarketplaceGridCard extends ConsumerWidget {
  const _MarketplaceGridCard({required this.product});
  final MarketplaceProduct product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isWishlisted = ref.watch(wishlistProvider).contains(product.id);
    final theme = Theme.of(context);

    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      onTap: () => context.push('/products/${product.id}'),
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          boxShadow: AppTokens.cardShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  (product.imageUrl != null && product.imageUrl!.isNotEmpty)
                      ? Image.network(
                          product.imageUrl!,
                          headers: const {'ngrok-skip-browser-warning': 'true'},
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) =>
                              Image.asset(product.imageAsset, fit: BoxFit.cover),
                        )
                      : Image.asset(product.imageAsset, fit: BoxFit.cover),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: InkWell(
                      onTap: () => ref
                          .read(wishlistProvider.notifier)
                          .toggle(product.id),
                      child: Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          isWishlisted
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          size: 16,
                          color: isWishlisted
                              ? AppColors.secondaryAccent
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: theme.textTheme.titleSmall?.copyWith(fontSize: 12.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    product.dimensions.isNotEmpty
                        ? product.dimensions
                        : product.seller.name,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 5),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        CurrencyFormatter.format(product.price),
                        style: theme.textTheme.titleSmall?.copyWith(
                          color: AppColors.primaryAccent,
                        ),
                      ),
                      Text(
                        product.deliveryEstimate,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
