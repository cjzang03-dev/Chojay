import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/links.dart';
import '../../../core/config/supabase_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/data/auth_providers.dart';
import '../../currency/presentation/exchange_rate_card.dart';
import '../../notifications/presentation/notifications_screen.dart';
import '../../travel_info/presentation/before_you_go_screen.dart';
import 'edit_profile_screen.dart';
import 'privacy_account_screen.dart';
import '../../travel_info/presentation/how_booking_works_screen.dart';
import '../../feedback/presentation/send_feedback_screen.dart';
import '../../help/presentation/icon_guide_screen.dart';

/// The team's WhatsApp number, set by the admin on the website
/// (platform_settings.whatsapp_number) — the same number the website's
/// WhatsApp button uses.
final supportWhatsAppProvider = FutureProvider.autoDispose<String?>((ref) async {
  final row = await supabase
      .from('platform_settings')
      .select('whatsapp_number')
      .eq('id', 1)
      .maybeSingle();
  final digits = (row?['whatsapp_number'] as String?)?.replaceAll(RegExp(r'[^0-9]'), '');
  return digits == null || digits.isEmpty ? null : digits;
});

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  Future<void> _contactUs(BuildContext context, String? whatsApp) async {
    final uri = whatsApp != null
        ? Uri.parse('https://wa.me/$whatsApp')
        : Uri(scheme: 'mailto', path: SiteLinks.supportEmail, query: 'subject=Help%20with%20my%20trip');
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn\'t open WhatsApp or email.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authRepositoryProvider).currentUser;
    // Re-read on auth-state changes so sign-out reflects immediately.
    ref.watch(authStateProvider);
    final profile = ref.watch(currentProfileProvider).valueOrNull;
    final whatsApp = ref.watch(supportWhatsAppProvider).valueOrNull;
    // Operators and guides use this tab too; don't talk to them as travellers.
    final isPartner = profile?.isPartner ?? false;

    // profiles.full_name/photo_url (editable in-app) win once set; Google's
    // own metadata is just the fallback for a brand-new profile.
    final name = profile?.fullName?.isNotEmpty == true
        ? profile!.fullName!
        : user?.userMetadata?['full_name'] as String? ??
            user?.userMetadata?['name'] as String? ??
            'Traveller';
    final avatarUrl = profile?.photoUrl?.isNotEmpty == true
        ? profile!.photoUrl
        : user?.userMetadata?['avatar_url'] as String?;

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(AppSpacing.md),
        children: [
          Text(
            isPartner ? 'Your Journey in Bhutan account' : 'A journey that\'s uniquely yours',
            style: const TextStyle(color: AppColors.stoneGrey),
          ),
          const SizedBox(height: AppSpacing.sm),
          Container(
            padding: const EdgeInsets.all(AppSpacing.lg),
            decoration: BoxDecoration(
              color: AppColors.himalayanGreen,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: Colors.white.withValues(alpha: 0.15),
                  backgroundImage:
                      avatarUrl != null && avatarUrl.isNotEmpty
                          ? NetworkImage(avatarUrl)
                          : null,
                  child: avatarUrl == null || avatarUrl.isEmpty
                      ? const Icon(Icons.person, color: Colors.white, size: 32)
                      : null,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        profile?.roleLabel ?? 'Traveller',
                        style: const TextStyle(color: Colors.white70, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EditProfileScreen(profile: profile),
                    ),
                  ),
                  icon: const Icon(Icons.edit_rounded),
                  tooltip: 'Edit profile',
                  // The app-wide icon button style is white; on this red
                  // card that made a white pencil on a white circle.
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
          ),
          if (profile?.isAdmin ?? false) ...[
            const SizedBox(height: AppSpacing.sm),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.admin_panel_settings_outlined, color: AppColors.himalayanGreen),
                title: const Text('Admin dashboard', style: TextStyle(fontWeight: FontWeight.w700)),
                subtitle: const Text('Approve operators, payments and content on the website'),
                trailing: const Icon(Icons.open_in_new_rounded, size: 20),
                onTap: () => openExternal(context, SiteLinks.admin),
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          const ExchangeRateCard(),
          const SizedBox(height: AppSpacing.lg),
          const Text(
            'ACCOUNT & PREFERENCES',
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
                _MenuRow(
                  icon: Icons.person_outline_rounded,
                  label: 'Personal information',
                  subtitle: isPartner ? 'Your account details' : 'Your traveller details',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => EditProfileScreen(profile: profile),
                    ),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                _MenuRow(
                  icon: Icons.notifications_none_rounded,
                  label: 'Notifications',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(
                        builder: (_) => const NotificationsScreen()),
                  ),
                ),
                if (!isPartner) ...[
                  const Divider(height: 1, indent: 56),
                  _MenuRow(
                    icon: Icons.assignment_outlined,
                    label: 'Before you go',
                    subtitle: 'Visa, fees, seasons & money',
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const BeforeYouGoScreen()),
                    ),
                  ),
                ],
                const Divider(height: 1, indent: 56),
                _MenuRow(
                  icon: Icons.handshake_outlined,
                  label: 'How booking works',
                  subtitle: 'Requests, payment & refunds',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const HowBookingWorksScreen()),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                _MenuRow(
                  icon: Icons.help_outline_rounded,
                  label: 'Icon guide',
                  subtitle: 'What each icon in the app means',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => IconGuideScreen(partner: isPartner)),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                _MenuRow(
                  icon: Icons.support_agent_rounded,
                  label: 'Contact us',
                  subtitle: whatsApp != null ? 'WhatsApp our team' : 'Email our team',
                  onTap: () => _contactUs(context, whatsApp),
                ),
                const Divider(height: 1, indent: 56),
                _MenuRow(
                  icon: Icons.rate_review_outlined,
                  label: 'Send feedback',
                  subtitle: 'Tell us what to improve',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const SendFeedbackScreen()),
                  ),
                ),
                const Divider(height: 1, indent: 56),
                _MenuRow(
                  icon: Icons.shield_outlined,
                  label: 'Privacy & account',
                  subtitle: 'Your information, your choice',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PrivacyAccountScreen()),
                  ),
                ),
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

class _MenuRow extends StatelessWidget {
  const _MenuRow({
    required this.icon,
    required this.label,
    required this.onTap,
    this.subtitle,
  });

  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      onTap: onTap,
      leading: Icon(icon, color: AppColors.himalayanGreenDark),
      title: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: subtitle == null ? null : Text(subtitle!),
      trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.stoneGrey),
    );
  }
}
