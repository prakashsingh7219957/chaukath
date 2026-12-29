import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/mock/mock_seed_data.dart';
import '../../../providers/app_providers.dart';
import '../../../shared/models/domain_models.dart';
import '../../../shared/widgets/common_widgets.dart';
import 'projects_screen.dart';

/// Detailed project workspace linking conversation history, selected design,
/// shortlisted products, quotations, milestones, and execution status.
class ProjectDetailScreen extends ConsumerWidget {
  const ProjectDetailScreen({super.key, required this.projectId});
  final String projectId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final projects = ref.watch(projectsProvider);
    final project = projects.firstWhere(
      (p) => p.id == projectId,
      orElse: () => projects.first,
    );
    final theme = Theme.of(context);
    final products = MockSeedData.products
        .where((p) => project.productIds.contains(p.id))
        .toList();

    return Scaffold(
      backgroundColor: AppColors.primaryBg,
      appBar: AppBar(title: const Text('My Project')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          // Top hero card matching screenshot layout
          Container(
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
                        width: 82,
                        height: 82,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(project.name, style: theme.textTheme.titleMedium),
                          const SizedBox(height: 5),
                          StatusPill(label: project.status.label),
                          const SizedBox(height: 6),
                          Text(
                            '${project.propertyType} · ${project.roomName}',
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                ProjectProgressStepper(activeStep: project.status.stepIndex),
              ],
            ),
          ),

          const SizedBox(height: 16),
          // Budget overview
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              boxShadow: AppTokens.cardShadow,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Target Budget', style: theme.textTheme.bodySmall),
                    Text(
                      CurrencyFormatter.format(project.budgetTarget),
                      style: theme.textTheme.titleLarge ??
                          theme.textTheme.headlineSmall,
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Committed / Cart', style: theme.textTheme.bodySmall),
                    Text(
                      CurrencyFormatter.format(project.spentOrCommitted),
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: AppColors.secondaryAccent,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (project.nextStepTitle != null) ...[
            const SizedBox(height: 16),
            Text('Next Steps', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.sageTint,
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.event_note_rounded,
                    color: AppColors.primaryAccent,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          project.nextStepTitle!,
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: AppColors.primaryAccent,
                          ),
                        ),
                        if (project.nextStepSubtitle != null)
                          Text(
                            project.nextStepSubtitle!,
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 18),
          Text('Execution Milestones', style: theme.textTheme.titleMedium),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              boxShadow: AppTokens.cardShadow,
            ),
            child: Column(
              children: project.milestones.map((m) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  child: Row(
                    children: [
                      Icon(
                        m.isCompleted
                            ? Icons.check_circle_rounded
                            : m.isCurrent
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_unchecked_rounded,
                        size: 20,
                        color: m.isCompleted || m.isCurrent
                            ? AppColors.primaryAccent
                            : AppColors.textTertiary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(m.title, style: theme.textTheme.titleSmall),
                            Text(m.subtitle, style: theme.textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),

          if (products.isNotEmpty) ...[
            const SizedBox(height: 18),
            Text('Project Items', style: theme.textTheme.titleMedium),
            const SizedBox(height: 10),
            ...products.map(
              (prod) => Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.cardBg,
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  boxShadow: AppTokens.cardShadow,
                ),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset(
                        prod.imageAsset,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(prod.name, style: theme.textTheme.titleSmall),
                          Text(
                            CurrencyFormatter.format(prod.price),
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    const StatusPill(label: 'Shortlisted'),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: const BoxDecoration(
            color: AppColors.cardBg,
            border: Border(top: BorderSide(color: AppColors.divider)),
          ),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => context.push('/professionals'),
                  child: const Text('Find Pros'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: () {
                    ref.read(chatControllerProvider.notifier).openConversation(
                          project.conversationId,
                          fallbackTitle: project.name,
                        );
                    context.go('/home');
                  },
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 17),
                  label: const Text('Continue AI Chat'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
