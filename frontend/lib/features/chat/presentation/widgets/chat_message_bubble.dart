import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../providers/app_providers.dart';
import '../../../../shared/models/domain_models.dart';
import '../../../../shared/widgets/common_widgets.dart';
import '../../../../shared/widgets/full_screen_image_viewer.dart';

/// Rich inline assistant message renderer supporting text, design concept
/// horizontal carousels, matching products, professionals, and cost breakdowns.
class ChatMessageBubble extends ConsumerWidget {
  const ChatMessageBubble({
    super.key,
    required this.message,
    required this.onSuggestionTap,
    required this.onModifyDesign,
  });

  final ChatMessage message;
  final void Function(String prompt) onSuggestionTap;
  final void Function(DesignConcept design) onModifyDesign;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isUser = message.role == MessageRole.user;
    if (isUser) {
      return _UserBubble(message: message);
    }

    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: ChaukathLogoMark(size: 26),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'Chaukath AI',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (message.isMockSimulated) ...[
                          const SizedBox(width: 8),
                          const MockPreviewBanner(label: 'Simulated'),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: const BorderRadius.only(
                          topLeft: Radius.circular(6),
                          topRight: Radius.circular(AppTokens.radiusMd),
                          bottomLeft: Radius.circular(AppTokens.radiusMd),
                          bottomRight: Radius.circular(AppTokens.radiusMd),
                        ),
                        boxShadow: AppTokens.cardShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            message.content,
                            style: theme.textTheme.bodyLarge
                                ?.copyWith(fontSize: 14.5),
                          ),
                          if (message.roomContext != null &&
                              (message.roomContext!['length_ft'] != null ||
                                  message.roomContext!['paintable_wall_sqft'] !=
                                      null)) ...[
                            const SizedBox(height: 8),
                            _RoomDimensionChip(ctx: message.roomContext!),
                          ],
                          if (message.roomOverviewUrl != null) ...[
                            const SizedBox(height: 10),
                            InkWell(
                              borderRadius:
                                  BorderRadius.circular(AppTokens.radiusSm),
                              onTap: () => FullScreenImageViewer.open(
                                context,
                                title: message.roomOverviewMode == 'panorama'
                                    ? 'Stitched Panorama'
                                    : 'Room Multi-View Sheet',
                                imageUrl: message.roomOverviewUrl,
                              ),
                              child: Stack(
                                children: [
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                        AppTokens.radiusSm),
                                    child: Image.network(
                                      message.roomOverviewUrl!,
                                      headers: const {
                                        'ngrok-skip-browser-warning': 'true',
                                      },
                                      fit: BoxFit.cover,
                                      width: double.infinity,
                                      errorBuilder: (_, __, ___) =>
                                          const SizedBox.shrink(),
                                    ),
                                  ),
                                  Positioned(
                                    right: 8,
                                    bottom: 8,
                                    child: CircleAvatar(
                                      radius: 15,
                                      backgroundColor:
                                          Colors.black.withValues(alpha: 0.62),
                                      child: const Icon(
                                        Icons.open_in_full_rounded,
                                        size: 14,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${message.roomOverviewMode == "panorama" ? "Stitched Panorama" : "Room Multi-View Sheet"}'
                              '${message.roomOverviewNote != null ? " · ${message.roomOverviewNote}" : ""}',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10.5,
                                color: AppColors.primaryAccent,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // Horizontal Design Concepts Carousel
          if (message.designs.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 332,
              child: ListView.separated(
                padding: const EdgeInsets.only(left: 36, right: 4),
                scrollDirection: Axis.horizontal,
                itemCount: message.designs.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _DesignConceptCard(
                  design: message.designs[index],
                  onModify: () => onModifyDesign(message.designs[index]),
                ),
              ),
            ),
          ],

          // Horizontal Matching Products Carousel
          if (message.products.isNotEmpty) ...[
            const SizedBox(height: 12),
            SizedBox(
              height: 274,
              child: ListView.separated(
                padding: const EdgeInsets.only(left: 36, right: 4),
                scrollDirection: Axis.horizontal,
                itemCount: message.products.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (context, index) => _InlineProductCard(
                  product: message.products[index],
                ),
              ),
            ),
          ],

          // Cost Breakdown Card
          if (message.costBreakdown != null) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 36),
              child: _CostBreakdownCard(breakdown: message.costBreakdown!),
            ),
          ],

          // Professional Recommendations
          if (message.professionals.isNotEmpty) ...[
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.only(left: 36),
              child: Column(
                children: [
                  ...message.professionals.take(3).map(
                        (pro) => _InlineProCard(pro: pro),
                      ),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => context.push('/professionals'),
                      icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                      label: const Text('View all professionals'),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Contextual follow-up chips
          if (message.suggestions.isNotEmpty) ...[
            const SizedBox(height: 10),
            Padding(
              padding: const EdgeInsets.only(left: 36),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: message.suggestions.map((prompt) {
                  return ActionChip(
                    label: Text(prompt),
                    labelStyle: theme.textTheme.labelMedium?.copyWith(
                      fontSize: 12.5,
                      color: AppColors.primaryAccent,
                    ),
                    backgroundColor: AppColors.cardBg,
                    side: const BorderSide(color: AppColors.borderSubtle),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    onPressed: () => onSuggestionTap(prompt),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _UserBubble extends StatelessWidget {
  const _UserBubble({required this.message});
  final ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, left: 52),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (message.attachments.isNotEmpty) ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              children: message.attachments.map((att) {
                return InkWell(
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  onTap: () => FullScreenImageViewer.open(
                    context,
                    title: att.label,
                    imageUrl: att.imageUrl,
                    assetPath: att.assetPath,
                    localFilePath: att.localFilePath,
                    memoryBytes: att.previewBytes,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    child: SizedBox(
                      width: 170,
                      height: 118,
                      child: att.assetPath != null
                          ? Image.asset(att.assetPath!, fit: BoxFit.cover)
                          : att.previewBytes != null
                              ? Image.memory(
                                  att.previewBytes!,
                                  fit: BoxFit.cover,
                                )
                              : (att.imageUrl != null &&
                                      att.imageUrl!.isNotEmpty)
                                  ? Image.network(
                                      att.imageUrl!,
                                      headers: const {
                                        'ngrok-skip-browser-warning': 'true',
                                      },
                                      fit: BoxFit.cover,
                                      errorBuilder: (_, __, ___) => Container(
                                        color: AppColors.secondaryBg,
                                        alignment: Alignment.center,
                                        child: const Icon(
                                          Icons.broken_image_outlined,
                                          color: AppColors.textTertiary,
                                        ),
                                      ),
                                    )
                                  : att.localFilePath != null
                                      ? Image.file(
                                          File(att.localFilePath!),
                                          fit: BoxFit.cover,
                                        )
                                      : Container(color: AppColors.secondaryBg),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 6),
          ],
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
            decoration: const BoxDecoration(
              color: AppColors.primaryAccent,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(AppTokens.radiusMd),
                topRight: Radius.circular(AppTokens.radiusMd),
                bottomLeft: Radius.circular(AppTokens.radiusMd),
                bottomRight: Radius.circular(6),
              ),
            ),
            child: Text(
              message.content,
              style: theme.textTheme.bodyLarge?.copyWith(
                fontSize: 14.5,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DesignConceptCard extends ConsumerWidget {
  const _DesignConceptCard({
    required this.design,
    required this.onModify,
  });

  final DesignConcept design;
  final VoidCallback onModify;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final savedIds = ref.watch(savedDesignsProvider);
    final isSaved = savedIds.contains(design.id);

    return Container(
      width: 268,
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        boxShadow: AppTokens.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Stack(
            children: [
              InkWell(
                onTap: () => FullScreenImageViewer.open(
                  context,
                  title: design.title,
                  imageUrl: design.imageUrl,
                  assetPath: design.imageAsset,
                ),
                child: SizedBox(
                  height: 164,
                  width: double.infinity,
                  child: (design.imageUrl != null && design.imageUrl!.isNotEmpty)
                      ? Image.network(
                          design.imageUrl!,
                          headers: const {'ngrok-skip-browser-warning': 'true'},
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Image.asset(
                            design.imageAsset,
                            fit: BoxFit.cover,
                          ),
                        )
                      : Image.asset(design.imageAsset, fit: BoxFit.cover),
                ),
              ),
              Positioned(
                left: 10,
                bottom: 10,
                child: InkWell(
                  onTap: () => FullScreenImageViewer.open(
                    context,
                    title: design.title,
                    imageUrl: design.imageUrl,
                    assetPath: design.imageAsset,
                  ),
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.62),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.open_in_full_rounded,
                            size: 12, color: Colors.white),
                        SizedBox(width: 4),
                        Text(
                          'Expand & Save',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 10,
                left: 10,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.94),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    design.styleTag,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: Material(
                  color: Colors.white.withValues(alpha: 0.92),
                  shape: const CircleBorder(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () =>
                        ref.read(savedDesignsProvider.notifier).toggle(design.id),
                    child: Padding(
                      padding: const EdgeInsets.all(7),
                      child: Icon(
                        isSaved
                            ? Icons.favorite_rounded
                            : Icons.favorite_border_rounded,
                        size: 18,
                        color: isSaved
                            ? AppColors.secondaryAccent
                            : AppColors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          design.title,
                          style: theme.textTheme.titleMedium,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (design.reviewCount > 0) ...[
                        const Icon(Icons.star_rounded,
                            size: 15, color: Color(0xFFD69A2D)),
                        const SizedBox(width: 2),
                        Text(
                          design.rating.toStringAsFixed(1),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.textPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    design.shortDescription,
                    style: theme.textTheme.bodySmall,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (design.budgetMax > 0) ...[
                    const SizedBox(height: 6),
                    Text(
                      CurrencyFormatter.formatCompactRange(
                        design.budgetMin,
                        design.budgetMax,
                      ),
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.secondaryAccent,
                      ),
                    ),
                  ],
                  const Spacer(),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: onModify,
                          child: const Text('Modify', style: TextStyle(fontSize: 12.5)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                          ),
                          onPressed: () {
                            ref
                                .read(chatControllerProvider.notifier)
                                .selectDesign(design.id);
                            context.push('/designs/${design.id}');
                          },
                          child: const Text(
                            'View Details',
                            style: TextStyle(fontSize: 12.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InlineProductCard extends ConsumerWidget {
  const _InlineProductCard({required this.product});
  final MarketplaceProduct product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isWishlisted = ref.watch(wishlistProvider).contains(product.id);

    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      onTap: () => context.push('/products/${product.id}'),
      child: Container(
        width: 172,
        decoration: BoxDecoration(
          color: AppColors.cardBg,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          boxShadow: AppTokens.cardShadow,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                SizedBox(
                  height: 132,
                  width: double.infinity,
                  child: (product.imageUrl != null &&
                          product.imageUrl!.isNotEmpty)
                      ? Image.network(
                          product.imageUrl!,
                          headers: const {'ngrok-skip-browser-warning': 'true'},
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Image.asset(
                            product.imageAsset,
                            fit: BoxFit.cover,
                          ),
                        )
                      : Image.asset(product.imageAsset, fit: BoxFit.cover),
                ),
                Positioned(
                  top: 8,
                  right: 8,
                  child: InkWell(
                    onTap: () =>
                        ref.read(wishlistProvider.notifier).toggle(product.id),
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
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    style: theme.textTheme.titleSmall?.copyWith(fontSize: 12.5),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    CurrencyFormatter.format(product.price),
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: AppColors.primaryAccent,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    product.dimensions.isNotEmpty
                        ? product.dimensions
                        : '${product.seller.name} · ${product.deliveryEstimate}',
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 10.5),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (product.fitNote != null && product.fitNote!.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      product.fitNote!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 9.8,
                        color: product.fitStatus == 'oversized'
                            ? AppColors.error
                            : AppColors.success,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CostBreakdownCard extends StatelessWidget {
  const _CostBreakdownCard({required this.breakdown});
  final CostBreakdown breakdown;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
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
              Expanded(
                child: Text(breakdown.title, style: theme.textTheme.titleMedium),
              ),
              Text(
                CurrencyFormatter.formatCompactRange(
                  breakdown.totalMin,
                  breakdown.totalMax,
                ),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.primaryAccent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(),
          const SizedBox(height: 10),
          ...breakdown.items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.category, style: theme.textTheme.titleSmall),
                        Text(item.description, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${CurrencyFormatter.format(item.amountMin)}–\n${CurrencyFormatter.format(item.amountMax)}',
                    textAlign: TextAlign.right,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.warmTint,
              borderRadius: BorderRadius.circular(AppTokens.radiusSm),
            ),
            child: Text(
              breakdown.disclaimer,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: 11,
                color: AppColors.secondaryAccent,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomDimensionChip extends StatelessWidget {
  const _RoomDimensionChip({required this.ctx});
  final Map<String, dynamic> ctx;

  @override
  Widget build(BuildContext context) {
    final l = ctx['length_ft'];
    final w = ctx['width_ft'];
    final wall = ctx['paintable_wall_sqft'];
    final source = ctx['dimensions_source'] == 'user_provided'
        ? 'Confirmed'
        : 'Est.';
    final parts = <String>[];
    if (l != null && w != null) {
      parts.add('$source $l×$w ft');
    }
    if (wall != null) {
      parts.add('~${(wall as num).round()} sqft wall');
    }
    if (parts.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.sageTint,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.straighten_rounded,
            size: 13,
            color: AppColors.primaryAccent,
          ),
          const SizedBox(width: 5),
          Text(
            parts.join(' · '),
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.primaryAccent,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

class _InlineProCard extends StatelessWidget {
  const _InlineProCard({required this.pro});
  final ProfessionalProfile pro;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
        boxShadow: AppTokens.cardShadow,
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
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
                      const Icon(
                        Icons.verified_rounded,
                        size: 14,
                        color: AppColors.success,
                      ),
                    ],
                  ],
                ),
                Text(
                  '${pro.category} · ${pro.rating} (${pro.reviewCount})',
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
              minimumSize: const Size(68, 34),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: () => context.push('/professionals'),
            child: const Text('Book', style: TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}
