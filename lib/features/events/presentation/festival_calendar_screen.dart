import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../data/events_repository.dart';
import 'festivals_row.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// A month calendar with festival days marked. Tapping a marked day shows
/// that day's festivals — no long list to scroll through.
class FestivalCalendarScreen extends ConsumerStatefulWidget {
  const FestivalCalendarScreen({super.key});

  @override
  ConsumerState<FestivalCalendarScreen> createState() =>
      _FestivalCalendarScreenState();
}

class _FestivalCalendarScreenState
    extends ConsumerState<FestivalCalendarScreen> {
  DateTime? _month;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(calendarEventsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Festival calendar')),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, _) => _Message(
          text: "Couldn't load the festivals. Check your connection and try again.",
          onRetry: () => ref.invalidate(calendarEventsProvider),
        ),
        data: (all) {
          final today = _day(DateTime.now());
          final upcoming = all
              .where((e) => !_day(e.endDate).isBefore(today))
              .toList();
          final showingLastYear = upcoming.isEmpty && all.isNotEmpty;
          final events = showingLastYear ? all : upcoming;
          if (events.isEmpty) {
            return const _Message(
              text: 'No festivals are listed right now. Check back soon.',
            );
          }

          final byDay = <DateTime, List<BhutanEvent>>{};
          for (final e in events) {
            for (
              var d = _day(e.startDate);
              !d.isAfter(_day(e.endDate));
              d = DateTime(d.year, d.month, d.day + 1)
            ) {
              byDay.putIfAbsent(d, () => []).add(e);
            }
          }
          final months = <DateTime, Set<String>>{};
          byDay.forEach(
            (d, evs) => months
                .putIfAbsent(DateTime(d.year, d.month), () => {})
                .addAll(evs.map((e) => e.id)),
          );
          final monthKeys = months.keys.toList()..sort();
          final first = events.first.startDate;
          final month = _month ?? DateTime(first.year, first.month);

          return ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              if (showingLastYear)
                const Padding(
                  padding: EdgeInsets.only(bottom: AppSpacing.md),
                  child: Text(
                    "Upcoming dates haven't been announced yet, so these are the latest "
                    'dates we have. Most festivals fall around the same time each year.',
                    style: TextStyle(color: AppColors.stoneGrey, height: 1.4),
                  ),
                ),
              _MonthGrid(
                month: month,
                byDay: byDay,
                onMonth: (delta) => setState(
                  () => _month = DateTime(month.year, month.month + delta),
                ),
                onDay: (day) =>
                    _openDay(context, day, byDay[day]!, showingLastYear),
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                'MONTHS WITH FESTIVALS',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: AppColors.stoneGrey,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final m in monthKeys)
                    ChoiceChip(
                      label: Text(
                        '${formatMonthYear(m)} · ${months[m]!.length}',
                      ),
                      selected: m.year == month.year && m.month == month.month,
                      onSelected: (_) => setState(() => _month = m),
                    ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              const Text(
                'Festival dates follow the lunar calendar and can shift. Confirm with your operator when you book.',
                style: TextStyle(
                  fontSize: 12,
                  color: AppColors.stoneGrey,
                  height: 1.4,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openDay(
    BuildContext context,
    DateTime day,
    List<BhutanEvent> events,
    bool lastYear,
  ) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (_) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.8,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    lastYear
                        ? '${formatDate(day)} (already held)'
                        : formatDate(day),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: AppColors.stoneGrey,
                    ),
                  ),
                ),
                for (final e in events) FestivalDetails(event: e),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthGrid extends StatelessWidget {
  const _MonthGrid({
    required this.month,
    required this.byDay,
    required this.onMonth,
    required this.onDay,
  });

  final DateTime month;
  final Map<DateTime, List<BhutanEvent>> byDay;
  final ValueChanged<int> onMonth;
  final ValueChanged<DateTime> onDay;

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leading =
        DateTime(month.year, month.month, 1).weekday % 7; // Sunday first
    final today = _day(DateTime.now());
    final hasAny = byDay.keys.any(
      (d) => d.year == month.year && d.month == month.month,
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: () => onMonth(-1),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
                Expanded(
                  child: Text(
                    '${_monthNames[month.month - 1]} ${month.year}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: () => onMonth(1),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
              ],
            ),
            Row(
              children: [
                for (final w in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                  Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.stoneGrey,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            GridView.count(
              crossAxisCount: 7,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              children: [
                for (var i = 0; i < leading; i++) const SizedBox.shrink(),
                for (var d = 1; d <= daysInMonth; d++)
                  _DayCell(
                    day: DateTime(month.year, month.month, d),
                    events:
                        byDay[DateTime(month.year, month.month, d)] ?? const [],
                    isToday: DateTime(month.year, month.month, d) == today,
                    onTap: onDay,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Container(
                  width: 14,
                  height: 14,
                  decoration: BoxDecoration(
                    color: AppColors.himalayanGreen.withValues(alpha: 0.12),
                    border: Border.all(
                      color: AppColors.himalayanGreen.withValues(alpha: 0.35),
                    ),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    hasAny
                        ? 'Marked dates have a festival. Tap one to see it.'
                        : 'No festivals listed this month.',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.stoneGrey,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.events,
    required this.isToday,
    required this.onTap,
  });

  final DateTime day;
  final List<BhutanEvent> events;
  final bool isToday;
  final ValueChanged<DateTime> onTap;

  @override
  Widget build(BuildContext context) {
    final marked = events.isNotEmpty;
    final label = marked
        ? '${formatDate(day)}: ${events.map((e) => e.name).join(', ')}'
        : formatDate(day);
    return Semantics(
      button: marked,
      label: label,
      excludeSemantics: true,
      child: Material(
        color: marked
            ? AppColors.himalayanGreen.withValues(alpha: 0.12)
            : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: marked
                ? AppColors.himalayanGreen.withValues(alpha: 0.35)
                : isToday
                ? AppColors.stoneGrey
                : Colors.transparent,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: marked ? () => onTap(day) : null,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Text(
                '${day.day}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: marked ? FontWeight.w800 : FontWeight.w400,
                  color: marked
                      ? AppColors.himalayanGreen
                      : AppColors.stoneGrey,
                ),
              ),
              if (marked)
                Positioned(
                  bottom: 5,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (final _ in events.take(3))
                        Container(
                          width: 4,
                          height: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: const BoxDecoration(
                            color: AppColors.himalayanGreen,
                            shape: BoxShape.circle,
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

class _Message extends StatelessWidget {
  const _Message({required this.text, this.onRetry});

  final String text;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppColors.stoneGrey),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: AppSpacing.sm),
              TextButton(onPressed: onRetry, child: const Text('Try again')),
            ],
          ],
        ),
      ),
    );
  }
}
