import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/links.dart';
import '../../../core/theme/app_theme.dart';
import '../../auth/data/auth_providers.dart';
import '../../help/presentation/app_tour.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../data/admin_repository.dart';
import 'admin_requests_screen.dart';
import 'admin_widgets.dart';

/// The admin's first tab: what needs attention, at a glance.
class AdminHomeScreen extends ConsumerWidget {
  const AdminHomeScreen({super.key, required this.onOpenApprovals, required this.onOpenRequests});

  /// Opens the Approvals tab at a section (0 people, 1 packages, 2 applications).
  final void Function(int section) onOpenApprovals;
  final VoidCallback onOpenRequests;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = (ref.watch(currentProfileProvider).valueOrNull?.fullName ?? '').trim().split(' ').first;
    int? count<T>(ProviderListenable<AsyncValue<List<T>>> p) => ref.watch(p).valueOrNull?.length;
    final people = count(pendingPeopleProvider);
    final packages = count(pendingPackagesProvider);
    final apps = count(pendingApplicationsProvider);
    final requests = count(openRequestsProvider);
    final feedback = ref.watch(adminFeedbackProvider).valueOrNull;
    final contact = ref.watch(adminContactProvider).valueOrNull;
    final loaded = [people, packages, apps, requests].every((c) => c != null);
    final waiting = (people ?? 0) + (packages ?? 0) + (apps ?? 0) + (requests ?? 0);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin'),
        actions: [KeyedSubtree(key: AppTour.bellKey, child: const NotificationBell())],
      ),
      body: RefreshIndicator(
        onRefresh: () async => refreshAdmin(ref),
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Text(name.isEmpty || name.toLowerCase() == 'admin' ? 'Kuzuzangpo' : 'Kuzuzangpo, $name',
                style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 4),
            Text(
              !loaded
                  ? 'Checking what needs you...'
                  : waiting == 0
                      ? 'Nothing is waiting for you. All caught up.'
                      : '$waiting ${waiting == 1 ? 'thing needs' : 'things need'} your attention.',
              style: const TextStyle(color: AppColors.stoneGrey),
            ),
            const SizedBox(height: AppSpacing.lg),
            const AdminLabel('WAITING FOR YOU'),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: AppSpacing.sm,
              crossAxisSpacing: AppSpacing.sm,
              childAspectRatio: 1.35,
              children: [
                _CountCard(icon: Icons.verified_user_outlined, label: 'People to verify', count: people, onTap: () => onOpenApprovals(0)),
                _CountCard(icon: Icons.card_travel_outlined, label: 'Packages to review', count: packages, onTap: () => onOpenApprovals(1)),
                _CountCard(icon: Icons.how_to_reg_outlined, label: 'Operator applications', count: apps, onTap: () => onOpenApprovals(2)),
                _CountCard(icon: Icons.map_outlined, label: 'Trip requests', count: requests, onTap: onOpenRequests),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            const AdminLabel('FROM TRAVELLERS AND PARTNERS'),
            Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.lightbulb_outline, color: AppColors.himalayanGreen),
                    title: const Text('Feedback'),
                    subtitle: Text(feedback == null ? 'Ideas and problems sent from the app and website' : _latest(feedback.length, feedback.firstOrNull?.createdAt)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminFeedbackScreen())),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.mail_outline, color: AppColors.himalayanGreen),
                    title: const Text('Contact messages'),
                    subtitle: Text(contact == null ? 'Messages from the contact form' : _latest(contact.length, contact.firstOrNull?.createdAt)),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminContactScreen())),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const AdminLabel('MORE ON THE WEBSITE'),
            Card(
              margin: EdgeInsets.zero,
              child: ListTile(
                leading: const Icon(Icons.open_in_new_rounded, color: AppColors.himalayanGreen),
                title: const Text('Full admin dashboard'),
                subtitle: const Text('Write itineraries, add operators to trips, festivals, users and reports'),
                onTap: () => openExternal(context, SiteLinks.admin),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }

  static String _latest(int n, DateTime? newest) {
    if (n == 0) return 'None yet';
    if (newest == null) return '$n received';
    final days = DateTime.now().difference(newest).inDays;
    final when = days == 0 ? 'today' : days == 1 ? 'yesterday' : '$days days ago';
    return '${n >= 50 ? 'Latest 50' : '$n'} received · newest $when';
  }
}

class _CountCard extends StatelessWidget {
  const _CountCard({required this.icon, required this.label, required this.count, required this.onTap});
  final IconData icon;
  final String label;
  final int? count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final busy = (count ?? 0) > 0;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Icon(icon, color: busy ? AppColors.himalayanGreen : AppColors.stoneGrey),
                  const Spacer(),
                  Text(
                    count == null ? '–' : '$count',
                    style: TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      color: busy ? AppColors.himalayanGreen : AppColors.stoneGrey,
                    ),
                  ),
                ],
              ),
              Text(label, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w600, height: 1.2)),
            ],
          ),
        ),
      ),
    );
  }
}
