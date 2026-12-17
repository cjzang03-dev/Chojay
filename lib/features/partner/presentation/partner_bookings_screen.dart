import 'package:collection/collection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/coming_soon.dart';
import '../../../core/widgets/error_state.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/presentation/chat_thread_screen.dart';
import '../data/partner_providers.dart';
import '../data/partner_repository.dart';
import '../domain/incoming_booking.dart';
import 'package:chojay/core/utils/friendly_error.dart';

/// Booking requests travellers have sent this operator/guide: itinerary
/// bookings and bookings made straight from the operator's profile page.
/// Operators confirm or decline here (the traveller is notified), and can
/// message the traveller.
class PartnerBookingsScreen extends ConsumerWidget {
  const PartnerBookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookingsAsync = ref.watch(incomingBookingsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Bookings')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(incomingBookingsProvider.future),
        child: bookingsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, stackTrace) => ListView(
            children: [
              SizedBox(
                height: MediaQuery.of(context).size.height * 0.7,
                child: ErrorState(
                  message: friendlyError(error),
                  onRetry: () => ref.invalidate(incomingBookingsProvider),
                ),
              ),
            ],
          ),
          data: (bookings) {
            if (bookings.isEmpty) {
              return ListView(
                children: const [
                  SizedBox(
                    height: 500,
                    child: ComingSoon(
                      icon: Icons.calendar_month_outlined,
                      title: 'No booking requests yet',
                      message: 'Requests from travellers who book you will show up here.',
                    ),
                  ),
                ],
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: bookings.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _IncomingBookingTile(booking: bookings[index]),
            );
          },
        ),
      ),
    );
  }
}

class _IncomingBookingTile extends ConsumerStatefulWidget {
  const _IncomingBookingTile({required this.booking});

  final IncomingBooking booking;

  @override
  ConsumerState<_IncomingBookingTile> createState() => _IncomingBookingTileState();
}

class _IncomingBookingTileState extends ConsumerState<_IncomingBookingTile> {
  bool _openingChat = false;
  bool _responding = false;
  late IncomingBooking _booking = widget.booking;
  String? _guideName;

  Future<void> _assignGuide() async {
    final List<TeamGuide> team;
    try {
      team = await ref.read(teamGuidesProvider.future);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t load your guides. ${friendlyError(e)}')));
      return;
    }
    if (!mounted) return;
    if (team.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No guides in your team yet. Guides join with your operator code, then you accept them on the website under Dashboard → My Guides.'),
      ));
      return;
    }
    final picked = await showModalBottomSheet<TeamGuide>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text('Choose a guide', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            for (final g in team)
              ListTile(
                leading: const Icon(Icons.hiking_rounded),
                title: Text(g.name),
                trailing: _isCurrentGuide(g) ? const Icon(Icons.check_rounded, color: AppColors.success) : null,
                onTap: () => Navigator.pop(context, g),
              ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() => _responding = true);
    try {
      await ref.read(partnerRepositoryProvider).assignGuide(_booking, picked);
      if (!mounted) return;
      setState(() {
        _booking = _booking.withGuide(_booking.isDirect ? picked.listingId : picked.profileId);
        _guideName = picked.name;
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${picked.name} is on this trip. They and the traveller have been told.')));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t assign the guide. ${friendlyError(e)}')));
    } finally {
      if (mounted) setState(() => _responding = false);
    }
  }

  bool _isCurrentGuide(TeamGuide g) =>
      _booking.guideId != null && (_booking.guideId == g.profileId || _booking.guideId == g.listingId);

  Future<void> _respond(bool confirm) async {
    if (!confirm) {
      final sure = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Decline this booking?'),
          content: const Text('The traveller will be told it was declined.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
            TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Decline')),
          ],
        ),
      );
      if (sure != true) return;
    }
    setState(() => _responding = true);
    try {
      await ref.read(partnerRepositoryProvider).respondToBooking(_booking, confirm: confirm);
      if (!mounted) return;
      setState(() => _booking = _booking.copyWithStatus(confirm ? 'confirmed' : 'declined'));
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(confirm ? 'Booking confirmed. The traveller has been told.' : 'Booking declined.'),
      ));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t update the booking. ${friendlyError(e)}')),
      );
    } finally {
      if (mounted) setState(() => _responding = false);
    }
  }

  Future<void> _openChat() async {
    setState(() => _openingChat = true);
    try {
      final conversationId = await ref
          .read(chatRepositoryProvider)
          .startOrGetConversation(widget.booking.touristId);
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatThreadScreen(
            conversationId: conversationId,
            otherUserId: widget.booking.touristId,
            otherDisplayName: widget.booking.touristName ?? 'Traveller',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t open chat. ${friendlyError(e)}')),
      );
    } finally {
      if (mounted) setState(() => _openingChat = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final booking = _booking;
    final date = booking.travelStartDate;
    final dateLabel = formatDate(date);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    booking.isDirect ? 'Booking with you' : (booking.itineraryTitle ?? 'Itinerary'),
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                booking.assignedToMe ? const _GuideChip() : _StatusChip(status: booking.status),
              ],
            ),
            const SizedBox(height: 4),
            Text('from ${booking.touristName ?? 'a traveller'}',
                style: TextStyle(color: AppColors.stoneGrey)),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(Icons.calendar_month_outlined, size: 16, color: AppColors.stoneGrey),
                const SizedBox(width: 6),
                Text(dateLabel, style: TextStyle(color: AppColors.stoneGrey)),
                const SizedBox(width: 16),
                const Icon(Icons.group_outlined, size: 16, color: AppColors.stoneGrey),
                const SizedBox(width: 6),
                Text('${booking.travelerCount}', style: TextStyle(color: AppColors.stoneGrey)),
              ],
            ),
            if (!booking.assignedToMe) ...[
              const SizedBox(height: 6),
              Builder(builder: (context) {
                final team = ref.watch(teamGuidesProvider).valueOrNull ?? const <TeamGuide>[];
                final current = _guideName ?? team.where(_isCurrentGuide).map((g) => g.name).firstOrNull;
                return Row(
                  children: [
                    const Icon(Icons.hiking_rounded, size: 16, color: AppColors.stoneGrey),
                    const SizedBox(width: 6),
                    Text(current != null ? 'Guide: $current' : 'No guide assigned yet',
                        style: const TextStyle(color: AppColors.stoneGrey)),
                  ],
                );
              }),
            ],
            if (booking.arrivalAt != null || (booking.flightNumber ?? '').isNotEmpty) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.flight_land_outlined, size: 16, color: AppColors.stoneGrey),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      [
                        if (booking.arrivalAt != null) 'Arrives ${formatBhutanTime(booking.arrivalAt!)} (Bhutan time)',
                        if ((booking.flightNumber ?? '').isNotEmpty) 'Flight ${booking.flightNumber}',
                      ].join(' · '),
                      style: TextStyle(color: AppColors.stoneGrey),
                    ),
                  ),
                ],
              ),
            ],
            if (booking.notes != null && booking.notes!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(booking.notes!, style: const TextStyle(fontStyle: FontStyle.italic)),
            ],
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 4,
              children: [
                TextButton.icon(
                  onPressed: _openingChat ? null : _openChat,
                  icon: const Icon(Icons.chat_bubble_outline, size: 18),
                  label: const Text('Message'),
                ),
                if (!booking.assignedToMe &&
                    (booking.isAwaitingReply || booking.status == 'confirmed'))
                  OutlinedButton.icon(
                    onPressed: _responding ? null : _assignGuide,
                    icon: const Icon(Icons.hiking_rounded, size: 18),
                    label: Text(booking.guideId == null ? 'Assign guide' : 'Change guide'),
                  ),
                if (booking.isAwaitingReply && !booking.assignedToMe) ...[
                  OutlinedButton(
                    onPressed: _responding ? null : () => _respond(false),
                    child: const Text('Decline'),
                  ),
                  FilledButton(
                    onPressed: _responding ? null : () => _respond(true),
                    child: const Text('Confirm'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'confirmed' => ('Confirmed', AppColors.success),
      'declined' => ('Declined', AppColors.errorRed),
      'cancelled' => ('Cancelled', AppColors.stoneGrey),
      'completed' => ('Completed', AppColors.success),
      _ => ('Waiting for you', AppColors.goldText),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

class _GuideChip extends StatelessWidget {
  const _GuideChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.himalayanGreen.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(999),
      ),
      child: const Text("You're the guide",
          style: TextStyle(color: AppColors.himalayanGreen, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}
