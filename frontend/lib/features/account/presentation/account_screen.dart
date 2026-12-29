import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/dio_client.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../providers/app_providers.dart';
import '../../../providers/auth_providers.dart';
import '../../../providers/billing_providers.dart';

/// Account & settings screen mirroring the clean list structure of the screenshot.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    final savedCount = ref.watch(savedDesignsProvider).length;
    final wishlistCount = ref.watch(wishlistProvider).length;
    final creditsBalance =
        ref.watch(billingSummaryProvider).valueOrNull?.totalCreditsBalance ??
            500;
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.primaryBg,
      appBar: AppBar(
        title: const Text('My Account'),
        actions: [
          IconButton(
            onPressed: () => context.push('/onboarding'),
            tooltip: 'View Onboarding',
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          // Profile header
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.cardBg,
              borderRadius: BorderRadius.circular(AppTokens.radiusLg),
              boxShadow: AppTokens.cardShadow,
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundImage: AssetImage(user.avatarAsset),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user.fullName, style: theme.textTheme.headlineSmall),
                      const SizedBox(height: 2),
                      Text(user.email, style: theme.textTheme.bodySmall),
                      Text(
                        '${user.city} · ${user.phone}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          _AccountGroup(
            items: [
              _AccountItem(
                icon: Icons.work_outline_rounded,
                label: 'My Projects',
                onTap: () => context.go('/projects'),
              ),
              _AccountItem(
                icon: Icons.shopping_bag_outlined,
                label: 'My Orders',
                onTap: () => context.go('/projects'),
              ),
              _AccountItem(
                icon: Icons.auto_awesome_outlined,
                label: 'Saved Designs',
                trailingText: '$savedCount',
                onTap: () => context.go('/projects'),
              ),
              _AccountItem(
                icon: Icons.favorite_border_rounded,
                label: 'Wishlist',
                trailingText: '$wishlistCount',
                onTap: () => context.go('/explore'),
              ),
            ],
          ),
          const SizedBox(height: 14),

          _AccountGroup(
            items: [
              _AccountItem(
                icon: Icons.bolt_rounded,
                label: 'Model Credits & Plans',
                trailingText: '$creditsBalance cr',
                onTap: () => context.push('/subscription'),
              ),
              if (AppConfig.enablePartnerOnboarding)
                _AccountItem(
                  icon: Icons.storefront_outlined,
                  label: 'Partner / Sell on Chaukath',
                  trailingText: 'Onboard',
                  onTap: () => context.push('/provider-onboarding'),
                ),
              _AccountItem(
                icon: Icons.location_on_outlined,
                label: 'Saved Addresses',
                onTap: () => _showAddressesSheet(context, ref),
              ),
              _AccountItem(
                icon: Icons.credit_card_outlined,
                label: 'Payment Methods',
                onTap: () => _showInfoSnack(
                  context,
                  'Online payments are not enabled yet. Orders are saved as quote requests.',
                ),
              ),
              _AccountItem(
                icon: Icons.explore_outlined,
                label: 'Take App Tour',
                trailingText: '30 sec',
                onTap: () {
                  ref.read(tourReplayTriggerProvider.notifier).state++;
                  context.go('/home');
                },
              ),
              _AccountItem(
                icon: Icons.help_outline_rounded,
                label: 'Help & Support',
                onTap: () => context.go('/home'),
              ),
              _AccountItem(
                icon: Icons.info_outline_rounded,
                label: 'About Chaukath',
                trailingText: 'v0.2',
                onTap: () => _showInfoSnack(
                  context,
                  '${AppConfig.appName} — ${AppConfig.tagline}',
                ),
              ),
              _AccountItem(
                icon: Icons.lock_outline_rounded,
                label: AppConfig.useMockData
                    ? 'Sign In / Register (JWT)'
                    : 'Sign Out',
                onTap: () {
                  if (AppConfig.useMockData) {
                    context.push('/auth');
                  } else {
                    ref.read(authProvider.notifier).logout();
                    context.go('/auth');
                  }
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showInfoSnack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _showAddressesSheet(BuildContext context, WidgetRef ref) {
    if (AppConfig.useMockData) {
      _showInfoSnack(context, 'Preview mode: sign in against live backend to save addresses.');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => _AddressesSheet(dio: ref.read(dioProvider)),
    );
  }
}

class _AddressesSheet extends StatefulWidget {
  const _AddressesSheet({required this.dio});
  final dynamic dio;

  @override
  State<_AddressesSheet> createState() => _AddressesSheetState();
}

class _AddressesSheetState extends State<_AddressesSheet> {
  List<Map<String, dynamic>> _items = const [];
  bool _loading = true;
  final _line1Ctrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _stateCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _line1Ctrl.dispose();
    _cityCtrl.dispose();
    _stateCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final res = await widget.dio.get<List<dynamic>>('/addresses');
      if (!mounted) return;
      setState(() {
        _items = (res.data ?? []).whereType<Map<String, dynamic>>().toList();
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    if (_line1Ctrl.text.trim().length < 3 ||
        _cityCtrl.text.trim().isEmpty ||
        _stateCtrl.text.trim().isEmpty ||
        _pinCtrl.text.trim().length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter address line, city, state, and PIN code.'),
        ),
      );
      return;
    }
    try {
      await widget.dio.post<Map<String, dynamic>>('/addresses', data: {
        'label': 'Home',
        'line1': _line1Ctrl.text.trim(),
        'city': _cityCtrl.text.trim(),
        'state': _stateCtrl.text.trim(),
        'postal_code': _pinCtrl.text.trim(),
        'is_default': _items.isEmpty,
      });
      _line1Ctrl.clear();
      _cityCtrl.clear();
      _stateCtrl.clear();
      _pinCtrl.clear();
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not save address. Please retry.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Saved Addresses',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_items.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('No saved addresses yet.'),
              )
            else
              ..._items.map((a) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.location_on_outlined),
                    title: Text('${a['line1']}, ${a['city']}'),
                    subtitle: Text('${a['state']} - ${a['postal_code']}'),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline, size: 19),
                      onPressed: () async {
                        await widget.dio.delete<void>('/addresses/${a['id']}');
                        await _load();
                      },
                    ),
                  )),
            const Divider(),
            TextField(
                controller: _line1Ctrl,
                decoration: const InputDecoration(labelText: 'Address line 1')),
            Row(
              children: [
                Expanded(
                    child: TextField(
                        controller: _cityCtrl,
                        decoration: const InputDecoration(labelText: 'City'))),
                const SizedBox(width: 8),
                Expanded(
                    child: TextField(
                        controller: _stateCtrl,
                        decoration: const InputDecoration(labelText: 'State'))),
                const SizedBox(width: 8),
                Expanded(
                    child: TextField(
                        controller: _pinCtrl,
                        decoration: const InputDecoration(labelText: 'PIN'))),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _add,
                child: const Text('Save Address'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountGroup extends StatelessWidget {
  const _AccountGroup({required this.items});
  final List<_AccountItem> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(AppTokens.radiusLg),
        boxShadow: AppTokens.cardShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: List.generate(items.length, (i) {
          final item = items[i];
          return Column(
            children: [
              ListTile(
                leading: Icon(
                  item.icon,
                  color: AppColors.textPrimary,
                  size: 21,
                ),
                title: Text(
                  item.label,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w500,
                      ),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (item.trailingText != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: Text(
                          item.trailingText!,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: AppColors.textTertiary,
                    ),
                  ],
                ),
                onTap: item.onTap,
              ),
              if (i < items.length - 1)
                const Padding(
                  padding: EdgeInsets.only(left: 54),
                  child: Divider(height: 1),
                ),
            ],
          );
        }),
      ),
    );
  }
}

class _AccountItem {
  const _AccountItem({
    required this.icon,
    required this.label,
    required this.onTap,
    this.trailingText,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String? trailingText;
}
