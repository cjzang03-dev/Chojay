import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/coming_soon.dart';
import '../../../core/widgets/error_state.dart';
import '../../itineraries/data/itineraries_providers.dart';
import '../../itineraries/presentation/itinerary_card.dart';
import '../../itineraries/presentation/itinerary_detail_screen.dart';
import '../../operators/data/operators_providers.dart';
import '../../operators/presentation/operator_card.dart';
import '../data/favorites_providers.dart';
import 'package:chojay/core/utils/friendly_error.dart';

/// The Saved tab: saved trips and saved operators. Both reuse the lists the
/// Explore tab already loads, filtered down to what the tourist saved.
class FavoritesScreen extends ConsumerWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Saved'),
          bottom: const TabBar(tabs: [Tab(text: 'Trips'), Tab(text: 'Operators')]),
        ),
        body: const TabBarView(children: [_SavedTrips(), _SavedOperators()]),
      ),
    );
  }
}

class _SavedTrips extends ConsumerWidget {
  const _SavedTrips();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itinerariesAsync = ref.watch(publishedItinerariesProvider);
    final favoriteIds = ref.watch(favoriteIdsProvider).valueOrNull ?? const {};

    return itinerariesAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => ErrorState(
        message: friendlyError(error),
        onRetry: () => ref.invalidate(publishedItinerariesProvider),
      ),
      data: (all) {
        final favorites = all.where((i) => favoriteIds.contains(i.id)).toList();
        if (favorites.isEmpty) {
          return const ComingSoon(
            icon: Icons.favorite_border_rounded,
            title: 'No saved trips yet',
            message: 'Tap the heart on a trip to find it here.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.md),
          itemCount: favorites.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
          itemBuilder: (context, index) {
            final itinerary = favorites[index];
            return ItineraryCard(
              itinerary: itinerary,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => ItineraryDetailScreen(itineraryId: itinerary.id),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _SavedOperators extends ConsumerWidget {
  const _SavedOperators();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final operatorsAsync = ref.watch(verifiedOperatorsProvider);
    final savedIds = ref.watch(savedOperatorIdsProvider).valueOrNull ?? const {};

    return operatorsAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => ErrorState(
        message: friendlyError(error),
        onRetry: () => ref.invalidate(verifiedOperatorsProvider),
      ),
      data: (all) {
        final saved = all.where((o) => savedIds.contains(o.id)).toList();
        if (saved.isEmpty) {
          return const ComingSoon(
            icon: Icons.groups_outlined,
            title: 'No saved operators yet',
            message: 'Tap the heart on an operator to find them here.',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(AppSpacing.md),
          itemCount: saved.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
          itemBuilder: (context, index) => OperatorCard(summary: saved[index]),
        );
      },
    );
  }
}
