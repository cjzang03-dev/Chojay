import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/search_field.dart';
import '../../../core/widgets/shimmer_box.dart';
import '../../auth/data/auth_providers.dart';
import '../../events/presentation/festivals_row.dart';
import '../../help/presentation/app_tour.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../operators/data/operators_providers.dart';
import '../../operators/presentation/operator_card.dart';
import '../../travel_info/presentation/before_you_go_screen.dart';
import '../data/itineraries_providers.dart';
import '../domain/itinerary.dart';
import 'itinerary_card.dart';
import 'itinerary_detail_screen.dart';
import 'package:chojay/core/utils/friendly_error.dart';

/// Duration buckets for the Explore screen's filter panel. Kept as a plain
/// enum (rather than a free-text range) since the itinerary list is small
/// enough that coarse buckets are simpler for a tourist to reason about
/// than typing exact day counts.
enum _DurationFilter {
  any('Any length', null, null),
  short('Up to 5 days', null, 5),
  medium('6–10 days', 6, 10),
  long('11+ days', 11, null);

  const _DurationFilter(this.label, this.min, this.max);

  final String label;
  final int? min;
  final int? max;

  bool matches(int? days) {
    if (this == _DurationFilter.any) return true;
    if (days == null) return false;
    if (min != null && days < min!) return false;
    if (max != null && days > max!) return false;
    return true;
  }
}

/// The tourist's home/browse screen: a greeting, an Itineraries / Operators
/// switch, search, and either our curated itineraries (with upcoming
/// festivals and the Before you go guide) or the verified operators list.
/// Operators' own packages live on their operator page, not here.
class ItinerariesScreen extends ConsumerStatefulWidget {
  const ItinerariesScreen({super.key});

  @override
  ConsumerState<ItinerariesScreen> createState() => _ItinerariesScreenState();
}

class _ItinerariesScreenState extends ConsumerState<ItinerariesScreen> {
  _ExploreMode _mode = _ExploreMode.itineraries;
  String _query = '';
  String? _selectedCategory;
  _DurationFilter _durationFilter = _DurationFilter.any;

  bool get _hasActiveFilter =>
      _query.trim().isNotEmpty ||
      _selectedCategory != null ||
      _durationFilter != _DurationFilter.any;

  void _resetFilters() {
    setState(() {
      _query = '';
      _selectedCategory = null;
      _durationFilter = _DurationFilter.any;
    });
  }

  List<Itinerary> _filtered(List<Itinerary> all) {
    return all.where((itinerary) {
      if (_selectedCategory != null &&
          itinerary.category != _selectedCategory) {
        return false;
      }
      if (!_durationFilter.matches(itinerary.durationDays)) return false;
      if (_query.trim().isEmpty) return true;
      final q = _query.trim().toLowerCase();
      return itinerary.title.toLowerCase().contains(q) ||
          (itinerary.description?.toLowerCase().contains(q) ?? false);
    }).toList();
  }

  Future<void> _openDurationFilter() async {
    final picked = await showModalBottomSheet<_DurationFilter>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.lg,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Trip length',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.sm),
              for (final option in _DurationFilter.values)
                RadioListTile<_DurationFilter>(
                  value: option,
                  groupValue: _durationFilter,
                  contentPadding: EdgeInsets.zero,
                  title: Text(option.label),
                  onChanged: (value) => Navigator.of(context).pop(value),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) setState(() => _durationFilter = picked);
  }

  @override
  Widget build(BuildContext context) {
    final itinerariesAsync = ref.watch(publishedItinerariesProvider);
    final user = ref.watch(authRepositoryProvider).currentUser;
    final firstName =
        (user?.userMetadata?['full_name'] as String? ??
                user?.userMetadata?['name'] as String? ??
                '')
            .split(' ')
            .firstOrNull;

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => ref.refresh(publishedItinerariesProvider.future),
          child: CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.md,
                  AppSpacing.md,
                  AppSpacing.md,
                  0,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  firstName == null || firstName.isEmpty
                                      ? 'Kuzuzangpo'
                                      : 'Kuzuzangpo, $firstName',
                                  style: const TextStyle(
                                    color: AppColors.stoneGrey,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  'Discover Bhutan',
                                  style: Theme.of(context)
                                      .textTheme
                                      .headlineMedium,
                                ),
                              ],
                            ),
                          ),
                          KeyedSubtree(key: AppTour.bellKey, child: const NotificationBell()),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      const _HeroCard(),
                      const SizedBox(height: AppSpacing.md),
                      SegmentedButton<_ExploreMode>(
                        showSelectedIcon: false,
                        expandedInsets: EdgeInsets.zero,
                        segments: const [
                          ButtonSegment(
                            value: _ExploreMode.itineraries,
                            label: Text('Itineraries'),
                          ),
                          ButtonSegment(
                            value: _ExploreMode.operators,
                            label: Text('Operators'),
                          ),
                        ],
                        selected: {_mode},
                        onSelectionChanged: (selection) => setState(() {
                          _mode = selection.first;
                          _query = '';
                        }),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        children: [
                          Expanded(
                            child: KeyedSubtree(
                              key: AppTour.searchKey,
                              child: AppSearchField(
                              key: ValueKey(_mode),
                              hintText: _mode == _ExploreMode.itineraries
                                  ? 'Search places, journeys, experiences…'
                                  : 'Search operators by name',
                              onChanged: (value) =>
                                  setState(() => _query = value),
                            ),
                            ),
                          ),
                          if (_mode == _ExploreMode.itineraries) ...[
                            const SizedBox(width: AppSpacing.sm),
                            KeyedSubtree(
                              key: AppTour.filterKey,
                              child: _FilterButton(
                                active: _durationFilter != _DurationFilter.any,
                                onTap: _openDurationFilter,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_mode == _ExploreMode.operators)
                _OperatorsSliver(query: _query)
              else ...[
                const SliverToBoxAdapter(child: FestivalsRow()),
                itinerariesAsync.when(
                  loading: () => SliverPadding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    sliver: SliverList.separated(
                      itemCount: 3,
                      separatorBuilder: (_, _) =>
                          const SizedBox(height: AppSpacing.md),
                      itemBuilder: (_, _) => const ItineraryCardSkeleton(),
                    ),
                  ),
                  error: (error, stackTrace) => SliverToBoxAdapter(
                    child: SizedBox(
                      height: MediaQuery.of(context).size.height * 0.6,
                      child: ErrorState(
                        message: friendlyError(error),
                        onRetry: () =>
                            ref.invalidate(publishedItinerariesProvider),
                      ),
                    ),
                  ),
                  data: (published) {
                    final all = published.where((i) => i.isCurated).toList();
                    if (all.isEmpty) {
                      return const SliverToBoxAdapter(
                        child: _EmptyState(
                          icon: Icons.explore_outlined,
                          title: 'No journeys yet',
                          message: 'Check back soon for curated Bhutan trips.',
                        ),
                      );
                    }

                    final categories =
                        all
                            .map((i) => i.category)
                            .whereType<String>()
                            .where((c) => c.isNotEmpty)
                            .toSet()
                            .toList()
                          ..sort();
                    final filtered = _filtered(all);

                    return SliverMainAxisGroup(
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.md,
                              AppSpacing.md,
                              AppSpacing.md,
                              0,
                            ),
                            child: Text(
                              'Our itineraries',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ),
                        if (categories.isNotEmpty)
                          SliverToBoxAdapter(
                            child: SizedBox(
                              height: 44,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                  vertical: AppSpacing.sm,
                                ),
                                itemCount: categories.length + 1,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(width: AppSpacing.sm),
                                itemBuilder: (context, index) {
                                  final label = index == 0
                                      ? 'All'
                                      : categories[index - 1];
                                  final selected = index == 0
                                      ? _selectedCategory == null
                                      : _selectedCategory == label;
                                  return ChoiceChip(
                                    label: Text(label),
                                    selected: selected,
                                    onSelected: (_) => setState(() {
                                      _selectedCategory = index == 0
                                          ? null
                                          : label;
                                    }),
                                  );
                                },
                              ),
                            ),
                          ),
                        if (filtered.isEmpty)
                          SliverToBoxAdapter(
                            child: _EmptyState(
                              icon: Icons.search_off_rounded,
                              title: 'No matches',
                              message: 'Try a different search, category, or trip length.',
                              onReset: _hasActiveFilter ? _resetFilters : null,
                              resetLabel: 'Show all journeys',
                            ),
                          )
                        else
                          SliverPadding(
                            // Extra bottom padding so the last card clears the
                            // bottom nav bar fully, rather than sitting flush
                            // against it.
                            padding: const EdgeInsets.fromLTRB(
                              AppSpacing.md,
                              AppSpacing.sm,
                              AppSpacing.md,
                              AppSpacing.xl + AppSpacing.lg,
                            ),
                            sliver: SliverList.separated(
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: AppSpacing.md),
                              itemBuilder: (context, index) {
                                final itinerary = filtered[index];
                                return ItineraryCard(
                                  itinerary: itinerary,
                                  onTap: () => Navigator.of(context).push(
                                    MaterialPageRoute(
                                      builder: (_) => ItineraryDetailScreen(
                                        itineraryId: itinerary.id,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

enum _ExploreMode { itineraries, operators }

/// The Tiger's Nest picture at the top of Explore. Tapping it, or its
/// "Before you go" pill, opens the visa, fees and seasons guide.
class _HeroCard extends StatelessWidget {
  const _HeroCard();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Before you go: visa, fees, best seasons and money',
      excludeSemantics: true,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: AspectRatio(
          aspectRatio: 16 / 10,
          child: Material(
            child: Ink.image(
              image: const AssetImage('assets/images/tigers_nest.jpg'),
              fit: BoxFit.cover,
              child: InkWell(
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const BeforeYouGoScreen()),
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        Colors.black.withValues(alpha: 0.6),
                        Colors.black.withValues(alpha: 0.05),
                      ],
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'PARO, BHUTAN',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          'A little closer\nto extraordinary.',
                          style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(AppRadius.pill),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.assignment_outlined, color: Colors.white, size: 16),
                              SizedBox(width: 6),
                              Text(
                                'Before you go',
                                style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              Icon(Icons.chevron_right_rounded, color: Colors.white, size: 18),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OperatorsSliver extends ConsumerWidget {
  const _OperatorsSliver({required this.query});

  final String query;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final operatorsAsync = ref.watch(verifiedOperatorsProvider);
    return operatorsAsync.when(
      loading: () => SliverPadding(
        padding: const EdgeInsets.all(AppSpacing.md),
        sliver: SliverList.separated(
          itemCount: 3,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
          itemBuilder: (_, _) => const ItineraryCardSkeleton(),
        ),
      ),
      error: (error, _) => SliverToBoxAdapter(
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.5,
          child: ErrorState(
            message: friendlyError(error),
            onRetry: () => ref.invalidate(verifiedOperatorsProvider),
          ),
        ),
      ),
      data: (operators) {
        final q = query.trim().toLowerCase();
        final shown = q.isEmpty
            ? operators
            : operators.where((o) => o.name.toLowerCase().contains(q)).toList();
        if (shown.isEmpty) {
          return SliverToBoxAdapter(
            child: _EmptyState(
              icon: Icons.groups_outlined,
              title: operators.isEmpty ? 'No operators yet' : 'No matches',
              message: operators.isEmpty
                  ? 'Verified operators will appear here soon.'
                  : 'Try a different name.',
            ),
          );
        }
        return SliverPadding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xl + AppSpacing.lg,
          ),
          sliver: SliverList.separated(
            itemCount: shown.length + 1,
            separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.sm),
            itemBuilder: (context, i) => i == 0
                ? const Text(
                    'Bhutanese tour operators whose information our team has checked. '
                    'Tap one to see their packages, feedback, and to chat.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.stoneGrey,
                      height: 1.45,
                    ),
                  )
                : OperatorCard(summary: shown[i - 1]),
          ),
        );
      },
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.active, required this.onTap});

  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: active ? AppColors.himalayanGreen : AppColors.mist,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Icon(
            Icons.tune_rounded,
            color: active ? Colors.white : AppColors.himalayanGreenDark,
          ),
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.message,
    this.onReset,
    this.resetLabel,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onReset;
  final String? resetLabel;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: AppColors.stoneGrey),
          const SizedBox(height: 16),
          Text(title, style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.stoneGrey, height: 1.4),
          ),
          if (onReset != null) ...[
            const SizedBox(height: AppSpacing.md),
            OutlinedButton(
              onPressed: onReset,
              child: Text(resetLabel ?? 'Reset'),
            ),
          ],
        ],
      ),
    );
  }
}
