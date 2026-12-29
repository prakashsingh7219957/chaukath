import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../data/mock/mock_seed_data.dart';
import '../../../providers/app_providers.dart';
import '../../../shared/models/domain_models.dart';
import '../../../shared/widgets/common_widgets.dart';

/// Professional discovery & quotation request workflow.
class ProfessionalsScreen extends ConsumerStatefulWidget {
  const ProfessionalsScreen({super.key});

  @override
  ConsumerState<ProfessionalsScreen> createState() =>
      _ProfessionalsScreenState();
}

class _ProfessionalsScreenState extends ConsumerState<ProfessionalsScreen> {
  String _selectedCategory = 'All';
  static const List<String> _categories = [
    'All',
    'Interior Designers',
    'Contractors',
    'Carpenters',
    'Electricians',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allPros = ref.watch(liveProfessionalsProvider).valueOrNull ??
        (AppConfig.useMockData ? MockSeedData.professionals : const []);
    final list = _selectedCategory == 'All'
        ? allPros
        : allPros
            .where((p) => p.category == _selectedCategory)
            .toList();

    return Scaffold(
      backgroundColor: AppColors.primaryBg,
      appBar: AppBar(title: const Text('Our Professionals')),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
            child: Text(
              'Verified experts for your home project',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              scrollDirection: Axis.horizontal,
              itemCount: _categories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final cat = _categories[index];
                final isSelected = cat == _selectedCategory;
                return ChoiceChip(
                  label: Text(cat),
                  selected: isSelected,
                  showCheckmark: false,
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: list.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'No verified professionals listed yet.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: list.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) => _ProCard(
                      pro: list[index],
                      onViewProfile: () =>
                          _showProfileSheet(context, list[index]),
                      onRequestQuote: () =>
                          _showQuoteSheet(context, list[index]),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  void _showProfileSheet(BuildContext context, ProfessionalProfile pro) {
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 32,
                    backgroundImage: AssetImage(pro.avatarAsset),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(pro.name, style: theme.textTheme.headlineSmall),
                            if (pro.isVerified) ...[
                              const SizedBox(width: 6),
                              const Icon(
                                Icons.verified_rounded,
                                size: 17,
                                color: AppColors.success,
                              ),
                            ],
                          ],
                        ),
                        Text(pro.specialization, style: theme.textTheme.bodySmall),
                        const SizedBox(height: 4),
                        StatusPill(
                          label: '${pro.experienceYears} yrs · ${pro.completedProjects} projects',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(pro.bio, style: theme.textTheme.bodyMedium),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Service Area', style: theme.textTheme.bodySmall),
                  Text(pro.location, style: theme.textTheme.titleSmall),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Consultation Charge', style: theme.textTheme.bodySmall),
                  Text(
                    '${CurrencyFormatter.format(pro.consultationCharge)} / ${pro.chargeUnit}',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: AppColors.secondaryAccent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _showQuoteSheet(context, pro);
                  },
                  child: const Text('Request Quote'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showQuoteSheet(BuildContext context, ProfessionalProfile pro) {
    final scopeCtrl = TextEditingController(
      text: 'Living room redesign execution & site measurement',
    );
    final budgetCtrl = TextEditingController(text: '45000');
    final theme = Theme.of(context);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          4,
          20,
          MediaQuery.of(sheetContext).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Request Quote · ${pro.name}', style: theme.textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              'Share your scope so ${pro.name.split(' ').first} can prepare an itemized quotation.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            TextField(
              controller: scopeCtrl,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Work scope'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: budgetCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Indicative budget (INR)',
                prefixText: '₹ ',
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  final projects = ref.read(projectsProvider);
                  final projectId =
                      projects.isNotEmpty ? projects.first.id : 'proj-default';
                  final amount = num.tryParse(budgetCtrl.text.trim()) ?? 45000;
                  ref.read(quotationsProvider.notifier).addRequest(
                        projectId: projectId,
                        providerName: '${pro.name} (${pro.category})',
                        scope: scopeCtrl.text.trim(),
                        estimatedAmount: amount,
                      );
                  Navigator.pop(sheetContext);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Quote request sent to ${pro.name}. View it under Projects → Quotations.',
                      ),
                    ),
                  );
                },
                child: const Text('Submit Quote Request'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProCard extends StatelessWidget {
  const _ProCard({
    required this.pro,
    required this.onViewProfile,
    required this.onRequestQuote,
  });

  final ProfessionalProfile pro;
  final VoidCallback onViewProfile;
  final VoidCallback onRequestQuote;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        boxShadow: AppTokens.cardShadow,
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 28,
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
                            style: theme.textTheme.titleMedium,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (pro.isVerified) ...[
                          const SizedBox(width: 5),
                          const Icon(
                            Icons.verified_rounded,
                            size: 16,
                            color: AppColors.success,
                          ),
                        ],
                      ],
                    ),
                    Text(
                      pro.specialization,
                      style: theme.textTheme.bodySmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        const Icon(Icons.star_rounded,
                            size: 15, color: Color(0xFFD69A2D)),
                        const SizedBox(width: 3),
                        Text(
                          '${pro.rating} (${pro.reviewCount} reviews)',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          '${pro.experienceYears} yrs exp',
                          style: theme.textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(pro.location, style: theme.textTheme.bodySmall),
                    Text(
                      '${CurrencyFormatter.format(pro.consultationCharge)} / ${pro.chargeUnit}',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: AppColors.secondaryAccent,
                      ),
                    ),
                  ],
                ),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
                onPressed: onViewProfile,
                child: const Text('Profile', style: TextStyle(fontSize: 12.5)),
              ),
              const SizedBox(width: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
                onPressed: onRequestQuote,
                child: const Text('Request Quote', style: TextStyle(fontSize: 12.5)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
