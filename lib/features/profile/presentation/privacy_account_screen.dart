import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/links.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/data/auth_providers.dart';

/// Account deletion and data requests go to the support inbox named in the
/// website's Privacy Policy and Delete Your Account page, which also lets
/// people ask without the app (a Google Play requirement).
class PrivacyAccountScreen extends ConsumerWidget {
  const PrivacyAccountScreen({super.key});

  Future<void> _emailSupport(
    BuildContext context, {
    required String subject,
  }) async {
    final uri = Uri(
      scheme: 'mailto',
      path: SiteLinks.supportEmail,
      query: 'subject=${Uri.encodeComponent(subject)}',
    );
    final opened = await launchUrl(uri);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn\'t open your email app.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & account')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          const Text(
            'We only collect what\'s needed to run your bookings and keep the '
            'platform safe. We never sell your information or use it for '
            'advertising.',
            style: TextStyle(color: AppColors.stoneGrey, height: 1.5),
          ),
          const SizedBox(height: AppSpacing.lg),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.description_outlined,
                    color: AppColors.himalayanGreenDark,
                  ),
                  title: const Text('Request a copy of your data'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _emailSupport(context, subject: 'Data request'),
                ),
                const Divider(height: 1, indent: 56),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: AppColors.errorRed,
                  ),
                  title: const Text('Request account deletion'),
                  subtitle: const Text('Completed within 30 days'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () =>
                      _emailSupport(context, subject: 'Delete my account'),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          const Text(
            'LEGAL',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              color: AppColors.stoneGrey,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Card(
            child: Column(
              children: [
                for (final (index, (label, url)) in const [
                  ('Terms of Use', SiteLinks.terms),
                  ('Privacy Policy', SiteLinks.privacy),
                  ('Refund Policy', SiteLinks.refund),
                  ('How account deletion works', SiteLinks.deleteAccount),
                ].indexed) ...[
                  if (index > 0) const Divider(height: 1, indent: 16),
                  ListTile(
                    title: Text(label),
                    trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                    onTap: () => openExternal(context, url),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          OutlinedButton.icon(
            onPressed: () => ref.read(authRepositoryProvider).signOut(),
            icon: const Icon(Icons.logout_rounded, size: 18),
            label: const Text('Sign out'),
          ),
        ],
      ),
    );
  }
}
