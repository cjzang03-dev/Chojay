import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../favorites/data/favorites_providers.dart';
import '../domain/operator_profile.dart';
import 'operator_profile_screen.dart';

/// Operator avatar: their uploaded photo, or initials on a brand gradient.
class OperatorAvatar extends StatelessWidget {
  const OperatorAvatar({super.key, required this.summary, this.size = 52});

  final OperatorSummary summary;
  final double size;

  @override
  Widget build(BuildContext context) {
    final photo = summary.photoUrl;
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          colors: [AppColors.himalayanGreen, AppColors.himalayanGreenDark],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      alignment: Alignment.center,
      child: photo != null && photo.isNotEmpty
          ? Image.network(
              photo,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _Initials(summary: summary, size: size),
            )
          : _Initials(summary: summary, size: size),
    );
  }
}

class _Initials extends StatelessWidget {
  const _Initials({required this.summary, required this.size});

  final OperatorSummary summary;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      summary.initials,
      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.34),
    );
  }
}

class OperatorCard extends ConsumerWidget {
  const OperatorCard({super.key, required this.summary});

  final OperatorSummary summary;

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => OperatorProfileScreen(operatorId: summary.id)),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripLine = [
      if (summary.packageCount > 0)
        '${summary.packageCount} package${summary.packageCount == 1 ? '' : 's'}',
      if (summary.itineraryCount > 0)
        'runs ${summary.itineraryCount} of our itinerar${summary.itineraryCount == 1 ? 'y' : 'ies'}',
    ].join(' · ');
    final isSaved = ref.watch(savedOperatorIdsProvider).valueOrNull?.contains(summary.id) ?? false;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  OperatorAvatar(summary: summary),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          summary.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        const Row(
                          children: [
                            Icon(Icons.verified_outlined, size: 14, color: AppColors.success),
                            SizedBox(width: 4),
                            Text(
                              'Verified operator',
                              style: TextStyle(fontSize: 12, color: AppColors.success, fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                        Text(
                          summary.feedbackCount == 0
                              ? 'No traveller reviews yet'
                              : '${summary.feedbackCount} traveller review${summary.feedbackCount == 1 ? '' : 's'}',
                          style: const TextStyle(fontSize: 12, color: AppColors.stoneGrey),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: isSaved ? 'Remove from saved' : 'Save operator',
                    onPressed: () => ref.read(savedOperatorIdsProvider.notifier).toggle(summary.id),
                    icon: Icon(
                      isSaved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: isSaved ? AppColors.errorRed : AppColors.stoneGrey,
                    ),
                  ),
                ],
              ),
              if (summary.coverPhotos.isNotEmpty) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                        child: i < summary.coverPhotos.length
                            ? ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: AspectRatio(
                                  aspectRatio: 4 / 3,
                                  child: Image.network(
                                    summary.coverPhotos[i],
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => const ColoredBox(
                                      color: AppColors.mist,
                                      child: Icon(Icons.landscape_rounded, color: AppColors.himalayanGreen, size: 28),
                                    ),
                                  ),
                                ),
                              )
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ],
              if (tripLine.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(tripLine, style: const TextStyle(fontSize: 12, color: AppColors.stoneGrey)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
