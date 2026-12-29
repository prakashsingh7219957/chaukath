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
import '../../../shared/widgets/common_widgets.dart';

/// Product detail screen showcasing multi-seller details, specs, dimensions,
/// Add to Project, Add to Cart, and Request Quotation.
class ProductDetailScreen extends ConsumerWidget {
  const ProductDetailScreen({super.key, required this.productId});
  final String productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final allProducts = ref.watch(liveProductsProvider).valueOrNull ??
        (AppConfig.useMockData ? MockSeedData.products : const []);
    if (allProducts.isEmpty) {
      return Scaffold(
        backgroundColor: AppColors.primaryBg,
        appBar: AppBar(),
        body: const Center(child: Text('Product not found.')),
      );
    }
    final product = allProducts.firstWhere(
      (p) => p.id == productId,
      orElse: () => allProducts.first,
    );
    final isWishlisted = ref.watch(wishlistProvider).contains(product.id);
    final projects = ref.watch(projectsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.primaryBg,
      body: CustomScrollView(
        slivers: [
          SliverAppBar(
            expandedHeight: 300,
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
                padding: const EdgeInsets.only(right: 12),
                child: CircleAvatar(
                  backgroundColor: Colors.white.withValues(alpha: 0.9),
                  child: IconButton(
                    icon: Icon(
                      isWishlisted
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      size: 19,
                    ),
                    color: isWishlisted
                        ? AppColors.secondaryAccent
                        : AppColors.textPrimary,
                    onPressed: () =>
                        ref.read(wishlistProvider.notifier).toggle(product.id),
                  ),
                ),
              ),
            ],
            flexibleSpace: FlexibleSpaceBar(
              background: (product.imageUrl != null &&
                      product.imageUrl!.isNotEmpty)
                  ? Image.network(
                      product.imageUrl!,
                      headers: const {'ngrok-skip-browser-warning': 'true'},
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Image.asset(product.imageAsset, fit: BoxFit.cover),
                    )
                  : Image.asset(product.imageAsset, fit: BoxFit.cover),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 110),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StatusPill(
                        label: product.availability,
                        backgroundColor: AppColors.successBg,
                        foregroundColor: AppColors.success,
                      ),
                      const SizedBox(width: 8),
                      StatusPill(
                        label: 'Delivery: ${product.deliveryEstimate}',
                        backgroundColor: AppColors.secondaryBg,
                        foregroundColor: AppColors.textPrimary,
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(product.name, style: theme.textTheme.headlineMedium),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Text(
                        '${CurrencyFormatter.format(product.price)} / ${product.unitLabel}',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: AppColors.primaryAccent,
                        ),
                      ),
                      const Spacer(),
                      if (product.reviewCount > 0) ...[
                        const Icon(Icons.star_rounded,
                            size: 17, color: Color(0xFFD69A2D)),
                        const SizedBox(width: 3),
                        Text(
                          '${product.rating} (${product.reviewCount})',
                          style: theme.textTheme.labelMedium,
                        ),
                      ],
                    ],
                  ),
                  if (product.hexCode != null &&
                      product.hexCode!.startsWith('#') &&
                      product.hexCode!.length == 7) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: Color(
                              int.parse(
                                  'FF${product.hexCode!.substring(1)}',
                                  radix: 16),
                            ),
                            shape: BoxShape.circle,
                            border: Border.all(color: AppColors.borderSubtle),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${product.colorFinish ?? 'Swatch'} · ${product.hexCode}',
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => context.push(
                            '/paint-preview?hex=${Uri.encodeComponent(product.hexCode!)}',
                          ),
                          icon: const Icon(Icons.format_paint_outlined, size: 16),
                          label: const Text('Try on Wall'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 14),
                  // Seller info card (multi-seller intermediary model)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      boxShadow: AppTokens.cardShadow,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: AppColors.warmTint,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.storefront_outlined,
                            color: AppColors.secondaryAccent,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Text(
                                    product.seller.name,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  if (product.seller.isVerified) ...[
                                    const SizedBox(width: 4),
                                    const Icon(
                                      Icons.verified_rounded,
                                      size: 14,
                                      color: AppColors.success,
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                'Fulfilled by seller · ${product.seller.city} · ${product.seller.rating}★',
                                style: theme.textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text('Description', style: theme.textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text(product.description, style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 18),
                  Text(
                    'Dimensions & Material',
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.cardBg,
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      boxShadow: AppTokens.cardShadow,
                    ),
                    child: Column(
                      children: [
                        _SpecRow(
                            label: 'Dimensions / Coverage',
                            value: product.dimensions.isNotEmpty
                                ? product.dimensions
                                : '—'),
                        const Divider(height: 18),
                        _SpecRow(
                            label: 'Material',
                            value: product.material.isNotEmpty
                                ? product.material
                                : '—'),
                        if (product.warrantyMonths != null) ...[
                          const Divider(height: 18),
                          _SpecRow(
                            label: 'Warranty',
                            value: '${product.warrantyMonths} months',
                          ),
                        ],
                        if (product.stockQty != null) ...[
                          const Divider(height: 18),
                          _SpecRow(
                            label: 'In Stock Qty',
                            value: '${product.stockQty}',
                          ),
                        ],
                        if (product.moq > 1) ...[
                          const Divider(height: 18),
                          _SpecRow(label: 'Min Order Qty', value: '${product.moq}'),
                        ],
                        ...product.specs.entries.map(
                          (e) => Column(
                            children: [
                              const Divider(height: 18),
                              _SpecRow(label: e.key, value: e.value),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Touch & Feel trust flow: ₹499 refundable Swatch Box / Showroom Visit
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
                            const Icon(
                              Icons.verified_user_outlined,
                              color: AppColors.primaryAccent,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Touch & Feel Before You Buy',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: AppColors.primaryAccent,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Order a physical swatch box to your doorstep or book a QR-tracked showroom visit with ${product.seller.name}. ₹499 is fully adjusted against your order.',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              backgroundColor: AppColors.cardBg,
                              foregroundColor: AppColors.primaryAccent,
                              side: const BorderSide(
                                color: AppColors.primaryAccent,
                                width: 1,
                              ),
                            ),
                            onPressed: () {
                              showModalBottomSheet<void>(
                                context: context,
                                isScrollControlled: true,
                                builder: (_) => _SwatchBookingSheet(
                                  productId: product.id,
                                  productName: product.name,
                                  sellerId: product.seller.id,
                                  sellerName: product.seller.name,
                                  sellerCity: product.seller.city,
                                  dio: ref.read(dioProvider),
                                ),
                              );
                            },
                            icon: const Icon(Icons.qr_code_2_rounded, size: 18),
                            label: const Text(
                              'Book Swatch Box / Visit (₹499 Refundable)',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (projects.isNotEmpty)
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ref
                              .read(projectsProvider.notifier)
                              .addProductToProject(
                                projects.first.id,
                                product.id,
                              );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Added to "${projects.first.name}"',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.work_outline_rounded, size: 17),
                        label: Text('Add to Project: ${projects.first.roomName}'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
          decoration: const BoxDecoration(
            color: AppColors.cardBg,
            border: Border(top: BorderSide(color: AppColors.divider)),
          ),
          child: Row(
            children: [
              if (product.requiresQuote) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      if (AppConfig.useMockData) {
                        final activeProjId =
                            projects.isNotEmpty ? projects.first.id : 'proj-new';
                        ref.read(quotationsProvider.notifier).addRequest(
                              projectId: activeProjId,
                              providerName: product.seller.name,
                              scope: 'Custom quote for ${product.name}',
                              estimatedAmount: product.price,
                            );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Quote requested from ${product.seller.name}',
                            ),
                          ),
                        );
                        return;
                      }
                      try {
                        final dio = ref.read(dioProvider);
                        final projRes = await dio.get<List<dynamic>>('/projects');
                        final projList = (projRes.data ?? [])
                            .whereType<Map<String, dynamic>>()
                            .toList();
                        String projId;
                        if (projList.isNotEmpty) {
                          projId = projList.first['id'].toString();
                        } else {
                          final created = await dio.post<Map<String, dynamic>>(
                            '/projects',
                            data: {
                              'name': '${product.category} Quote',
                              'budget_target': product.price,
                            },
                          );
                          projId = created.data!['id'].toString();
                        }
                        await dio.post<Map<String, dynamic>>(
                          '/quotations',
                          data: {
                            'project_id': projId,
                            'seller_id': product.seller.id,
                            'scope': 'Quote for ${product.name} (${product.dimensions})',
                            'estimated_amount': product.price,
                          },
                        );
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                'Quote saved & sent to ${product.seller.name}',
                              ),
                            ),
                          );
                        }
                      } catch (_) {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Could not submit quote. Please retry.'),
                            ),
                          );
                        }
                      }
                    },
                    child: const Text('Request Quote'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () {
                    ref.read(cartProvider.notifier).add(product.id);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Added ${product.name} to cart'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.shopping_cart_outlined, size: 18),
                  label: const Text('Add to Cart'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpecRow extends StatelessWidget {
  const _SpecRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: theme.textTheme.bodySmall),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            value,
            style: theme.textTheme.labelMedium,
            textAlign: TextAlign.right,
          ),
        ),
      ],
    );
  }
}

class _SwatchBookingSheet extends StatefulWidget {
  const _SwatchBookingSheet({
    required this.productId,
    required this.productName,
    required this.sellerId,
    required this.sellerName,
    required this.sellerCity,
    required this.dio,
  });

  final String productId;
  final String productName;
  final String sellerId;
  final String sellerName;
  final String sellerCity;
  final dynamic dio;

  @override
  State<_SwatchBookingSheet> createState() => _SwatchBookingSheetState();
}

class _SwatchBookingSheetState extends State<_SwatchBookingSheet> {
  String _bookingType = 'swatch_box';
  final _addressCtrl = TextEditingController();
  final _dateCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _submitting = false;
  String? _error;
  Map<String, dynamic>? _confirmed;

  @override
  void dispose() {
    _addressCtrl.dispose();
    _dateCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_bookingType == 'swatch_box' && _addressCtrl.text.trim().length < 6) {
      setState(() => _error = 'Please enter a delivery address for the swatch box.');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    if (AppConfig.useMockData) {
      setState(() {
        _submitting = false;
        _confirmed = {
          'qr_checkin_code': 'CHK-DEMO1',
          'booking_type': _bookingType,
          'status': 'requested',
        };
      });
      return;
    }
    try {
      final res = await widget.dio.post<Map<String, dynamic>>(
        '/trust/swatch-bookings',
        data: {
          'product_id': widget.productId,
          'seller_id': widget.sellerId,
          'booking_type': _bookingType,
          'delivery_address': _addressCtrl.text.trim().isEmpty
              ? null
              : _addressCtrl.text.trim(),
          'scheduled_date':
              _dateCtrl.text.trim().isEmpty ? null : _dateCtrl.text.trim(),
          'notes':
              _notesCtrl.text.trim().isEmpty ? null : _notesCtrl.text.trim(),
        },
      );
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _confirmed = res.data;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Could not save booking. Please check your connection and retry.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 20 + bottom),
        child: _confirmed != null
            ? Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.check_circle_rounded,
                    color: AppColors.success,
                    size: 46,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    _bookingType == 'swatch_box'
                        ? 'Swatch Box Requested'
                        : 'Showroom Visit Booked',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Show this unique check-in code at ${widget.sellerName} or on delivery so your ₹499 credit stays tracked.',
                    style: theme.textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      vertical: 16,
                      horizontal: 20,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.sageTint,
                      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                      border: Border.all(
                        color: AppColors.primaryAccent.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.qr_code_2_rounded,
                          size: 56,
                          color: AppColors.primaryAccent,
                        ),
                        const SizedBox(height: 4),
                        SelectableText(
                          _confirmed!['qr_checkin_code']?.toString() ?? '',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            letterSpacing: 2,
                            color: AppColors.primaryAccent,
                          ),
                        ),
                        Text(
                          '₹499 refundable credit · Track under Projects → Orders',
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: const Text('Done'),
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Book Swatch Box / Visit',
                    style: theme.textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${widget.productName} · ${widget.sellerName} (${widget.sellerCity})',
                    style: theme.textTheme.bodySmall,
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Swatch Box at Home'),
                        selected: _bookingType == 'swatch_box',
                        showCheckmark: false,
                        onSelected: (_) =>
                            setState(() => _bookingType = 'swatch_box'),
                      ),
                      ChoiceChip(
                        label: const Text('Showroom Visit'),
                        selected: _bookingType == 'showroom_visit',
                        showCheckmark: false,
                        onSelected: (_) =>
                            setState(() => _bookingType = 'showroom_visit'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _addressCtrl,
                    decoration: InputDecoration(
                      labelText: _bookingType == 'swatch_box'
                          ? 'Delivery address *'
                          : 'Preferred area / note (optional)',
                      hintText: _bookingType == 'swatch_box'
                          ? 'Flat, street, city, PIN'
                          : 'e.g. Visiting Indiranagar showroom',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _dateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Preferred date (optional)',
                      hintText: 'e.g. This Saturday, 11 AM',
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _notesCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Shade / finish notes (optional)',
                      hintText: 'e.g. Include warm beige & oak veneer samples',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.secondaryBg,
                      borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                    ),
                    child: Text(
                      'Pilot notice: Online payment & escrow collection activate once Razorpay / Cashfree KYC goes live. Submitting now saves a ₹499 refundable request with your unique CHK check-in code.',
                      style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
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
                          : const Text('Confirm Request (₹499 Refundable)'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
