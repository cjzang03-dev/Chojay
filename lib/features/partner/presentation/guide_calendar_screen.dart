import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/utils/friendly_error.dart';
import '../../../core/widgets/error_state.dart';
import '../data/team_repository.dart';

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// The guide's calendar, as on the website: days of confirmed trips are
/// booked; tapping a free day blocks it so the operator knows you're away.
class GuideCalendarScreen extends ConsumerStatefulWidget {
  const GuideCalendarScreen({super.key});
  @override
  ConsumerState<GuideCalendarScreen> createState() => _GuideCalendarScreenState();
}

class _GuideCalendarScreenState extends ConsumerState<GuideCalendarScreen> {
  late DateTime _month;
  final _busy = <DateTime>{};
  // Shown straight away while the change saves.
  final _blockedNow = <DateTime>{};
  final _unblockedNow = <DateTime>{};

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
  }

  Future<void> _toggle(DateTime day, bool isBlocked) async {
    setState(() {
      _busy.add(day);
      if (isBlocked) {
        _unblockedNow.add(day);
        _blockedNow.remove(day);
      } else {
        _blockedNow.add(day);
        _unblockedNow.remove(day);
      }
    });
    try {
      await ref.read(teamRepositoryProvider).toggleBlocked(day, isBlocked: isBlocked);
      ref.invalidate(guideCalendarProvider);
      await ref.read(guideCalendarProvider.future);
      if (mounted) setState(() { _blockedNow.remove(day); _unblockedNow.remove(day); });
    } catch (e) {
      if (mounted) {
        setState(() { _blockedNow.remove(day); _unblockedNow.remove(day); });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text("Couldn't save that day. ${friendlyError(e)}")));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(day));
    }
  }

  @override
  Widget build(BuildContext context) {
    final calAsync = ref.watch(guideCalendarProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Calendar')),
      body: calAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorState(message: friendlyError(e), onRetry: () => ref.invalidate(guideCalendarProvider)),
        data: (cal) {
          final today = DateTime.now();
          final todayDay = DateTime(today.year, today.month, today.day);
          final first = DateTime(_month.year, _month.month, 1);
          final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
          final lead = first.weekday % 7; // Sunday first
          final upcomingBooked = cal.booked.where((d) => !d.isBefore(todayDay)).length;
          return RefreshIndicator(
            onRefresh: () => ref.refresh(guideCalendarProvider.future),
            child: ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                Text(
                  'Tap a free day to block it when you\'re not available, so your operator doesn\'t '
                  'put you on a trip then. Tap it again to free it.',
                  style: TextStyle(color: AppColors.stoneGrey, height: 1.45),
                ),
                const SizedBox(height: AppSpacing.md),
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            IconButton(
                              tooltip: 'Previous month',
                              icon: const Icon(Icons.chevron_left_rounded),
                              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
                            ),
                            Expanded(
                              child: Text('${_monthNames[_month.month - 1]} ${_month.year}',
                                  textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium),
                            ),
                            IconButton(
                              tooltip: 'Next month',
                              icon: const Icon(Icons.chevron_right_rounded),
                              onPressed: () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            for (final d in const ['S', 'M', 'T', 'W', 'T', 'F', 'S'])
                              Expanded(
                                child: Center(
                                  child: Text(d, style: TextStyle(fontSize: 12, color: AppColors.stoneGrey, fontWeight: FontWeight.w600)),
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
                            for (var i = 0; i < lead; i++) const SizedBox.shrink(),
                            for (var n = 1; n <= daysInMonth; n++)
                              Builder(builder: (_) {
                                final day = DateTime(_month.year, _month.month, n);
                                final booked = cal.booked.contains(day);
                                final blocked = !booked &&
                                    !_unblockedNow.contains(day) &&
                                    (cal.blocked.contains(day) || _blockedNow.contains(day));
                                final past = day.isBefore(todayDay);
                                final isToday = day == todayDay;
                                return _DayCell(
                                  day: n,
                                  booked: booked,
                                  blocked: blocked,
                                  past: past,
                                  today: isToday,
                                  saving: _busy.contains(day),
                                  onTap: booked || past || _busy.contains(day) ? null : () => _toggle(day, blocked),
                                  semantics: '${formatDate(day)}: ${booked ? 'booked' : blocked ? 'blocked by you' : past ? 'past' : 'free'}',
                                );
                              }),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                const Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.sm,
                  children: [
                    _Legend(color: AppColors.himalayanGreen, label: 'Booked trip'),
                    _Legend(color: AppColors.stoneGreyLight, label: 'Blocked by you', striped: true),
                    _Legend(color: AppColors.mist, label: 'Free'),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  upcomingBooked == 0 ? 'No booked trip days coming up.' : '$upcomingBooked booked trip day${upcomingBooked == 1 ? '' : 's'} coming up.',
                  style: TextStyle(color: AppColors.stoneGrey),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.day,
    required this.booked,
    required this.blocked,
    required this.past,
    required this.today,
    required this.saving,
    required this.onTap,
    required this.semantics,
  });
  final int day;
  final bool booked, blocked, past, today, saving;
  final VoidCallback? onTap;
  final String semantics;

  @override
  Widget build(BuildContext context) {
    final bg = booked ? AppColors.himalayanGreen : blocked ? AppColors.stoneGreyLight : past ? Colors.transparent : AppColors.mist;
    final fg = booked ? Colors.white : past ? AppColors.stoneGrey.withValues(alpha: 0.5) : AppColors.himalayanGreenDark;
    return Semantics(
      label: semantics,
      button: onTap != null,
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              border: today ? Border.all(color: AppColors.himalayanGreen, width: 2) : null,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (blocked) const Positioned.fill(child: CustomPaint(painter: _Stripes())),
                saving
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : Text('$day', style: TextStyle(color: fg, fontWeight: today || booked ? FontWeight.w700 : FontWeight.w500)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Stripes extends CustomPainter {
  const _Stripes();
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.stoneGrey.withValues(alpha: 0.25)
      ..strokeWidth = 2;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)));
    for (double x = -size.height; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, size.height), Offset(x + size.height, 0), p);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Legend extends StatelessWidget {
  const _Legend({required this.color, required this.label, this.striped = false});
  final Color color;
  final String label;
  final bool striped;
  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 16,
            height: 16,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
            child: striped ? const CustomPaint(painter: _Stripes()) : null,
          ),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: AppColors.stoneGrey, fontSize: 13)),
        ],
      );
}
