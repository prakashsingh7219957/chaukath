import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_tokens.dart';
import '../../../../data/mock/mock_seed_data.dart';
import '../../../../providers/app_providers.dart';
import '../../../../providers/billing_providers.dart';
import '../../../../shared/widgets/common_widgets.dart';

/// Modal bottom sheet for toggling AI plugins (selectable capabilities,
/// never permanent navigation tabs).
void showPluginsBottomSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) => const _PluginsSheetContent(),
  );
}

class _PluginsSheetContent extends ConsumerWidget {
  const _PluginsSheetContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final plugins = ref.watch(pluginsProvider);
    final theme = Theme.of(context);

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('AI Capabilities & Plugins', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Enable the capabilities Chaukath should use in this conversation.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            ...plugins.map((plugin) {
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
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
                        color: plugin.isEnabled
                            ? AppColors.sageTint
                            : AppColors.secondaryBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        iconFromKey(plugin.iconName),
                        size: 20,
                        color: plugin.isEnabled
                            ? AppColors.primaryAccent
                            : AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(plugin.name, style: theme.textTheme.titleSmall),
                          const SizedBox(height: 2),
                          Text(
                            plugin.description,
                            style: theme.textTheme.bodySmall,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Switch.adaptive(
                      value: plugin.isEnabled,
                      activeTrackColor: AppColors.primaryAccent,
                      onChanged: (_) =>
                          ref.read(pluginsProvider.notifier).toggle(plugin.id),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}

/// Modal bottom sheet exposing quick AI tools.
void showToolsBottomSheet(
  BuildContext context, {
  required void Function(String promptTemplate) onSelectTool,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (context) {
      final theme = Theme.of(context);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Design & Planning Tools', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Run a focused workflow right inside your active chat.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: MockSeedData.tools.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.55,
                ),
                itemBuilder: (context, index) {
                  final tool = MockSeedData.tools[index];
                  return InkWell(
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    onTap: () {
                      Navigator.pop(context);
                      onSelectTool(tool.promptTemplate);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.cardBg,
                        borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                        boxShadow: AppTokens.cardShadow,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Icon(
                            iconFromKey(tool.iconName),
                            size: 20,
                            color: AppColors.secondaryAccent,
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tool.label,
                                style: theme.textTheme.titleSmall?.copyWith(fontSize: 12.5),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tool.subtitle,
                                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

/// Modal bottom sheet for logical model capability profiles.
/// Actual AI provider mappings stay on the FastAPI backend.
void showModelSelectorBottomSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    builder: (context) => const _ModelSelectorContent(),
  );
}

class _ModelSelectorContent extends ConsumerWidget {
  const _ModelSelectorContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final models = ref.watch(modelProfilesProvider);
    final selectedKey = ref.watch(selectedModelKeyProvider);
    final summary = ref.watch(billingSummaryProvider).valueOrNull ??
        BillingSummary.mockDefault;
    final theme = Theme.of(context);

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 6, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Choose Intelligence Tier',
                    style: theme.textTheme.headlineSmall,
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    Navigator.pop(context);
                    context.push('/subscription');
                  },
                  child: StatusPill(
                    label: '${summary.totalCreditsBalance} cr',
                    backgroundColor: AppColors.sageTint,
                    foregroundColor: AppColors.primaryAccent,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Pick speed for everyday planning or our flagship tiers for complex rooms & spatial accuracy.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            ...models.map((m) {
              final isSelected = m.key == selectedKey;
              final wallet = summary.walletFor(m.key);
              final isLocked = wallet.totalCredits < m.creditsPerMessage;
              return InkWell(
                borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                onTap: () {
                  if (isLocked) {
                    Navigator.pop(context);
                    context.push('/subscription?model=${m.key}');
                    return;
                  }
                  ref.read(selectedModelKeyProvider.notifier).state = m.key;
                  Navigator.pop(context);
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.sageTint
                        : (isLocked
                            ? AppColors.secondaryBg.withValues(alpha: 0.5)
                            : AppColors.cardBg),
                    borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                    border: Border.all(
                      color: isSelected
                          ? AppColors.primaryAccent
                          : Colors.transparent,
                      width: 1.4,
                    ),
                    boxShadow: AppTokens.cardShadow,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    '${m.name} · ${m.tierLabel}',
                                    style: theme.textTheme.titleMedium,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                StatusPill(
                                  label: m.badge,
                                  backgroundColor: isSelected
                                      ? AppColors.primaryAccent
                                      : AppColors.secondaryBg,
                                  foregroundColor: isSelected
                                      ? Colors.white
                                      : AppColors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            isLocked
                                ? Icons.lock_outline_rounded
                                : (isSelected
                                    ? Icons.check_circle_rounded
                                    : Icons.radio_button_unchecked_rounded),
                            color: isLocked
                                ? AppColors.secondaryAccent
                                : (isSelected
                                    ? AppColors.primaryAccent
                                    : AppColors.textTertiary),
                            size: 20,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          ...List.generate(
                            5,
                            (idx) => Container(
                              width: 18,
                              height: 4,
                              margin: const EdgeInsets.only(right: 4),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(2),
                                color: idx < m.performanceScore
                                    ? AppColors.primaryAccent
                                    : AppColors.divider,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${m.speedLabel} · ${m.reasoningLabel} · ${m.visionLabel}',
                              style: theme.textTheme.labelSmall
                                  ?.copyWith(fontSize: 10.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(m.description, style: theme.textTheme.bodySmall),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          StatusPill(
                            label: '${m.creditsPerMessage}+ cr / task',
                            backgroundColor: AppColors.cardBg,
                            foregroundColor: AppColors.primaryAccent,
                          ),
                          const SizedBox(width: 6),
                          StatusPill(
                            label: isLocked
                                ? 'Buy ${m.name} from ₹${m.minPackInr}'
                                : '${wallet.totalCredits} ${m.name} cr left',
                            backgroundColor: isLocked
                                ? AppColors.warningBg
                                : AppColors.successBg,
                            foregroundColor: isLocked
                                ? AppColors.warning
                                : AppColors.success,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            }),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.pop(context);
                  context.push('/subscription?model=$selectedKey');
                },
                icon: const Icon(Icons.bolt_rounded, size: 17),
                label: const Text('Manage Model Wallets & Credits'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modal bottom sheet for attaching room photos (Gallery, Camera, or Sample Room).
void showImageUploadBottomSheet(
  BuildContext context, {
  required VoidCallback onPickGallery,
  required VoidCallback onCaptureCamera,
  required VoidCallback onUseSampleRoom,
}) {
  showModalBottomSheet<void>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add Room Photo', style: theme.textTheme.headlineSmall),
              const SizedBox(height: 4),
              Text(
                'Upload a photo so Chaukath can suggest layouts matched to your lighting and proportions.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppColors.sageTint,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.panorama_horizontal_outlined,
                      size: 16,
                      color: AppColors.primaryAccent,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Wide view tip: Stand in one spot and turn slowly with ~35% overlap (or use your phone\'s Panorama mode) so Chaukath can stitch a full-room view.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontSize: 11,
                          color: AppColors.primaryAccent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _UploadOptionTile(
                icon: Icons.camera_alt_outlined,
                title: 'Capture with Camera',
                subtitle: 'Take a quick snapshot of your room',
                onTap: () {
                  Navigator.pop(context);
                  onCaptureCamera();
                },
              ),
              const SizedBox(height: 10),
              _UploadOptionTile(
                icon: Icons.photo_library_outlined,
                title: 'Choose from Gallery',
                subtitle: 'Select an existing room photo',
                onTap: () {
                  Navigator.pop(context);
                  onPickGallery();
                },
              ),
              const SizedBox(height: 10),
              _UploadOptionTile(
                icon: Icons.weekend_outlined,
                title: 'Try Sample Empty Living Room',
                subtitle: 'Demo the full redesign workflow instantly',
                highlight: true,
                onTap: () {
                  Navigator.pop(context);
                  onUseSampleRoom();
                },
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _UploadOptionTile extends StatelessWidget {
  const _UploadOptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(AppTokens.radiusMd),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: highlight ? AppColors.sageTint : AppColors.cardBg,
          borderRadius: BorderRadius.circular(AppTokens.radiusMd),
          boxShadow: AppTokens.cardShadow,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: highlight
                    ? AppColors.primaryAccent
                    : AppColors.secondaryBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                icon,
                color: highlight ? Colors.white : AppColors.textPrimary,
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: theme.textTheme.titleSmall),
                  Text(subtitle, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textTertiary),
          ],
        ),
      ),
    );
  }
}
