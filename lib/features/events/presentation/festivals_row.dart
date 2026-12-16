import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../data/events_repository.dart';
import 'festival_calendar_screen.dart';

/// "Festivals coming up" — a horizontal row on Explore. Hidden entirely when
/// there's nothing upcoming (or the events can't be loaded), so it never
/// shows an empty or broken section.
class FestivalsRow extends ConsumerWidget {
  const FestivalsRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(upcomingEventsProvider).valueOrNull ?? const [];
    // Between seasons nothing is upcoming yet, but the calendar can still show
    // last year's dates — keep a way in to it.
    final hasCalendar =
        events.isNotEmpty ||
        (ref.watch(calendarEventsProvider).valueOrNull?.isNotEmpty ?? false);
    if (!hasCalendar) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.md,
            AppSpacing.sm,
            0,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  events.isEmpty ? 'Festivals' : 'Festivals coming up',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const FestivalCalendarScreen(),
                  ),
                ),
                icon: const Icon(Icons.calendar_month_rounded, size: 18),
                label: const Text('Calendar'),
              ),
            ],
          ),
        ),
        if (events.isEmpty)
          const Padding(
            padding: EdgeInsets.fromLTRB(
              AppSpacing.md,
              0,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: Text(
              "Next year's dates aren't announced yet. Open the calendar to see when each festival was last held.",
              style: TextStyle(
                color: AppColors.stoneGrey,
                fontSize: 13,
                height: 1.4,
              ),
            ),
          )
        else ...[
          const SizedBox(height: AppSpacing.sm),
          SizedBox(
            height: 186,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              itemCount: events.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, i) => _FestivalCard(event: events[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _FestivalCard extends StatelessWidget {
  const _FestivalCard({required this.event});

  final BhutanEvent event;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 160,
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showModalBottomSheet<void>(
            context: context,
            showDragHandle: true,
            builder: (_) => _FestivalSheet(event: event),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 96,
                width: double.infinity,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (event.imageUrl != null && event.imageUrl!.isNotEmpty)
                      Image.network(
                        event.imageUrl!,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const _EventPlaceholder(),
                      )
                    else
                      const _EventPlaceholder(),
                    Positioned(
                      left: 8,
                      top: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Column(
                          children: [
                            Text(
                              monthAbbrev(event.startDate),
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: AppColors.himalayanGreen,
                              ),
                            ),
                            Text(
                              '${event.startDate.day}',
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                height: 1.1,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                      ),
                    ),
                    if (event.place.isNotEmpty)
                      Text(
                        event.place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.stoneGrey,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EventPlaceholder extends StatelessWidget {
  const _EventPlaceholder();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppColors.mist,
      child: Center(
        child: Icon(Icons.festival_rounded, color: AppColors.himalayanGreen),
      ),
    );
  }
}

class _FestivalSheet extends StatelessWidget {
  const _FestivalSheet({required this.event});

  final BhutanEvent event;

  @override
  Widget build(BuildContext context) =>
      SafeArea(child: FestivalDetails(event: event));
}

/// One festival's name, dates, place and description — used in the sheet
/// from the Explore row and from the festival calendar.
class FestivalDetails extends StatelessWidget {
  const FestivalDetails({super.key, required this.event});

  final BhutanEvent event;

  @override
  Widget build(BuildContext context) {
    final sameDay = event.startDate == event.endDate;
    final days = daysFromToday(event.startDate);
    final credit = event.photoCreditUrl;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(event.name, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 6),
          Text(
            sameDay
                ? formatDate(event.startDate)
                : '${formatDate(event.startDate)} – ${formatDate(event.endDate)}',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: AppColors.himalayanGreen,
            ),
          ),
          if (event.place.isNotEmpty)
            Text(
              event.place,
              style: const TextStyle(color: AppColors.stoneGrey),
            ),
          if (days > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'In $days day${days == 1 ? '' : 's'}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.stoneGrey,
                ),
              ),
            ),
          if (event.description != null &&
              event.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(event.description!, style: const TextStyle(height: 1.5)),
          ],
          const SizedBox(height: 12),
          const Text(
            'Festival dates follow the lunar calendar and can shift — confirm with your operator when you book.',
            style: TextStyle(
              fontSize: 12,
              color: AppColors.stoneGrey,
              height: 1.4,
            ),
          ),
          if (credit != null)
            TextButton(
              style: TextButton.styleFrom(padding: EdgeInsets.zero),
              onPressed: () => openExternal(context, credit),
              child: const Text('Photo: Wikimedia Commons · credits & licence'),
            ),
        ],
      ),
    );
  }
}
