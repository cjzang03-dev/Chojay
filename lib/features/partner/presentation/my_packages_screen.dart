import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/coming_soon.dart';
import '../../../core/widgets/error_state.dart';
import '../data/operator_packages_providers.dart';
import '../domain/operator_package.dart';
import '../data/team_repository.dart';
import 'package_editor_screen.dart';
import 'package:chojay/core/utils/friendly_error.dart';

/// An operator's own packages (the itineraries they write). Our curated
/// itineraries are applied for from their public trip page instead.
/// Mirrors the website's "Itinerary Proposals" tab: draft -> submit for
/// admin review -> published, only editable while still a draft.
class MyPackagesScreen extends ConsumerWidget {
  const MyPackagesScreen({super.key, this.embedded = false});

  /// Shown inside the Trips tab, which has its own title bar.
  final bool embedded;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final packagesAsync = ref.watch(myPackagesProvider);

    return Scaffold(
      appBar: embedded ? null : AppBar(title: const Text('My Packages')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => const PackageEditorScreen()),
          );
          ref.invalidate(myPackagesProvider);
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New package'),
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(myPackagesProvider.future),
        child: packagesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => ListView(
            children: [
              SizedBox(
                height: MediaQuery.of(context).size.height * 0.7,
                child: ErrorState(
                  message: friendlyError(error),
                  onRetry: () => ref.invalidate(myPackagesProvider),
                ),
              ),
            ],
          ),
          data: (packages) {
            if (packages.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(
                    height: 500,
                    child: ComingSoon(
                      icon: Icons.card_travel_rounded,
                      title: 'No packages yet',
                      message: 'Design a day-by-day trip, set your price, '
                          'and submit it for review. Once our team approves '
                          'it, travellers can book it on your operator page.',
                    ),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              itemCount: packages.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) {
                final package = packages[index];
                return _PackageCard(
                  package: package,
                  onDelete: () => _delete(context, ref, package),
                  onTap: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) =>
                            PackageEditorScreen(packageId: package.id),
                      ),
                    );
                    ref.invalidate(myPackagesProvider);
                  },
                );
              },
            );
          },
        ),
      ),
    );
  }
}

Future<void> _delete(BuildContext context, WidgetRef ref, OperatorPackage package) async {
  final name = package.title.isEmpty ? 'this package' : '"${package.title}"';
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Delete package?'),
      content: Text('This deletes $name and its day-by-day plan. It can\'t be undone.'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
        TextButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('Delete', style: TextStyle(color: AppColors.errorRed)),
        ),
      ],
    ),
  );
  final id = package.id;
  if (ok != true || id == null) return;
  try {
    await ref.read(teamRepositoryProvider).deletePackage(id);
    ref.invalidate(myPackagesProvider);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Deleted ${package.title.isEmpty ? 'package' : package.title}')));
    }
  } catch (e) {
    if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(friendlyError(e))));
  }
}

class _PackageCard extends StatelessWidget {
  const _PackageCard({required this.package, required this.onTap, required this.onDelete});

  final OperatorPackage package;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (package.status) {
      'published' => ('Published', AppColors.himalayanGreen),
      'pending_review' => ('Pending review', AppColors.goldText),
      'archived' => ('Archived', AppColors.stoneGrey),
      _ => ('Draft', AppColors.stoneGrey),
    };

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      package.title.isEmpty ? 'Untitled package' : package.title,
                      style: Theme.of(context).textTheme.titleMedium,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Package options',
                    icon: const Icon(Icons.more_vert_rounded, size: 20),
                    onSelected: (v) => v == 'delete' ? onDelete() : onTap(),
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Open')),
                      PopupMenuItem(value: 'delete', child: Text('Delete', style: TextStyle(color: AppColors.errorRed))),
                    ],
                  ),
                ],
              ),
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (package.shortDescription.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(
                  package.shortDescription,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.stoneGrey, height: 1.4),
                ),
              ],
              const SizedBox(height: 8),
              Text(
                package.composePrice() ?? 'Price not set',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: AppColors.himalayanGreenDark,
                ),
              ),
              if (package.status == 'pending_review') ...[
                const SizedBox(height: 8),
                Text(
                  'Awaiting admin review — you\'ll be notified once it\'s '
                  'approved.',
                  style: TextStyle(fontSize: 12, color: AppColors.stoneGrey),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
