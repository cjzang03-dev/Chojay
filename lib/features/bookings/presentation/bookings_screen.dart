import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/coming_soon.dart';
import '../../../core/widgets/error_state.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/presentation/chat_thread_screen.dart';
import '../../itineraries/presentation/itinerary_detail_screen.dart';
import '../data/bookings_providers.dart';
import '../domain/booking_request.dart';
import '../domain/booking_review.dart';

import 'package:chojay/core/utils/friendly_error.dart';

/// A trip is "past" once it has started, or once it can no longer happen
/// (declined or cancelled).
bool _isPast(BookingRequest b) =>
    b.status == 'declined' ||
    b.status == 'cancelled' ||
    daysFromToday(b.travelStartDate) < 0;

class BookingsScreen extends ConsumerWidget {
  const BookingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bookingsAsync = ref.watch(myBookingsProvider);
    final reviews = ref.watch(myBookingReviewsProvider).valueOrNull ?? const {};

    Future<void> refresh() {
      ref.invalidate(myBookingReviewsProvider);
      return ref.refresh(myBookingsProvider.future);
    }

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('My trips'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Upcoming'),
              Tab(text: 'Past'),
            ],
          ),
        ),
        body: bookingsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ErrorState(
            message: friendlyError(error),
            onRetry: () => ref.invalidate(myBookingsProvider),
          ),
          data: (bookings) {
            final upcoming = bookings.where((b) => !_isPast(b)).toList()
              ..sort((a, b) => a.travelStartDate.compareTo(b.travelStartDate));
            final past = bookings.where(_isPast).toList()
              ..sort((a, b) => b.travelStartDate.compareTo(a.travelStartDate));
            return TabBarView(
              children: [
                _TripList(
                  bookings: upcoming,
                  reviews: reviews,
                  onRefresh: refresh,
                  empty: const ComingSoon(
                    icon: Icons.calendar_month_outlined,
                    title: 'Your next chapter starts here',
                    message:
                        'Find a journey that feels like you and send a '
                        'booking request to see it here.',
                  ),
                ),
                _TripList(
                  bookings: past,
                  reviews: reviews,
                  onRefresh: refresh,
                  empty: const ComingSoon(
                    icon: Icons.history_rounded,
                    title: 'No past trips yet',
                    message:
                        'Trips you\'ve taken will appear here, so you can '
                        'share feedback with your operator.',
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _TripList extends StatelessWidget {
  const _TripList({
    required this.bookings,
    required this.reviews,
    required this.onRefresh,
    required this.empty,
  });

  final List<BookingRequest> bookings;
  final Map<String, BookingReview> reviews;
  final Future<void> Function() onRefresh;
  final Widget empty;

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: bookings.isEmpty
          ? ListView(children: [SizedBox(height: 460, child: empty)])
          : ListView.separated(
              padding: const EdgeInsets.all(AppSpacing.md),
              itemCount: bookings.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, i) => _TripCard(
                booking: bookings[i],
                review: reviews[bookings[i].id],
              ),
            ),
    );
  }
}

class _TripCard extends ConsumerStatefulWidget {
  const _TripCard({required this.booking, this.review});

  final BookingRequest booking;
  final BookingReview? review;

  @override
  ConsumerState<_TripCard> createState() => _TripCardState();
}

class _TripCardState extends ConsumerState<_TripCard> {
  bool _busy = false;

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() action, String errorPrefix) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      _snack('$errorPrefix. ${friendlyError(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openChat() => _run(() async {
    final booking = widget.booking;
    final conversationId = await ref
        .read(chatRepositoryProvider)
        .startOrGetConversation(booking.operatorId);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatThreadScreen(
          conversationId: conversationId,
          otherUserId: booking.operatorId,
          otherDisplayName: booking.operatorName ?? 'Operator',
        ),
      ),
    );
  }, 'Couldn\'t open chat');

  Future<void> _cancel() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Cancel this request?'),
        content: const Text(
          'The operator will be told you no longer need this trip. Nothing has been paid.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep it'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancel request'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _run(() async {
      await ref.read(bookingsRepositoryProvider).cancelRequest(widget.booking);
      ref.invalidate(myBookingsProvider);
      _snack('Request cancelled.');
    }, 'Couldn\'t cancel');
  }

  Future<void> _leaveFeedback() async {
    final booking = widget.booking;
    final comment = await showDialog<String>(
      context: context,
      builder: (_) => _FeedbackDialog(
        operatorName: booking.operatorName ?? 'your operator',
      ),
    );
    if (comment == null) return;
    await _run(() async {
      await ref
          .read(bookingsRepositoryProvider)
          .submitFeedback(
            itineraryBookingId: booking.id,
            itineraryId: booking.itineraryId,
            operatorId: booking.operatorId,
            comment: comment,
            itineraryTitle: booking.itineraryTitle,
          );
      ref.invalidate(myBookingReviewsProvider);
      _snack('Thank you — your feedback is posted.');
    }, 'Couldn\'t post feedback');
  }

  @override
  Widget build(BuildContext context) {
    final booking = widget.booking;
    final days = daysFromToday(booking.travelStartDate);
    final photo = booking.itineraryCoverPhotoUrl;
    // Written feedback is for itinerary trips (the website's review form works the same way).
    final canGiveFeedback =
        !booking.isDirect &&
        booking.status == 'confirmed' &&
        days <= 0 &&
        widget.review == null;
    final existingFeedback = widget.review?.comment?.trim();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (photo != null && photo.isNotEmpty)
            SizedBox(
              height: 110,
              width: double.infinity,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.network(
                    photo,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const ColoredBox(color: AppColors.mist),
                  ),
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.transparent, Color(0x8C000000)],
                      ),
                    ),
                  ),
                  Positioned(
                    left: 10,
                    top: 10,
                    child: _StatusChip(status: booking.status, onPhoto: true),
                  ),
                  if (booking.status == 'confirmed' && days > 0)
                    Positioned(
                      left: 14,
                      bottom: 10,
                      child: Text(
                        '$days day${days == 1 ? '' : 's'} to go',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        booking.isDirect
                            ? 'Trip with ${booking.operatorName ?? 'your operator'}'
                            : (booking.itineraryTitle ?? 'Itinerary'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (photo == null || photo.isEmpty)
                      _StatusChip(status: booking.status),
                  ],
                ),
                if (booking.operatorName != null && !booking.isDirect)
                  Text(
                    'with ${booking.operatorName}',
                    style: const TextStyle(color: AppColors.stoneGrey),
                  ),
                const SizedBox(height: 2),
                if (booking.guideName != null)
                  Text(
                    'Your guide: ${booking.guideName}',
                    style: const TextStyle(color: AppColors.stoneGrey),
                  ),
                Text(
                  '${formatDate(booking.travelStartDate)} · ${booking.travelerCount} traveller${booking.travelerCount == 1 ? '' : 's'}',
                  style: const TextStyle(color: AppColors.stoneGrey),
                ),
                if (existingFeedback != null &&
                    existingFeedback.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.mist,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Text(
                      'Your feedback: "$existingFeedback"',
                      style: const TextStyle(
                        fontStyle: FontStyle.italic,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          OverflowBar(
            alignment: MainAxisAlignment.end,
            children: [
              if (!booking.isDirect)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => ItineraryDetailScreen(
                              itineraryId: booking.itineraryId,
                              bookingSummary:
                                  '${_statusWord(booking.status)} · ${formatDate(booking.travelStartDate)} · ${booking.travelerCount} traveller${booking.travelerCount == 1 ? '' : 's'}',
                            ),
                          ),
                        ),
                  child: const Text('Trip details'),
                ),
              TextButton.icon(
                onPressed: _busy ? null : _openChat,
                icon: const Icon(Icons.chat_bubble_outline, size: 18),
                label: const Text('Message'),
              ),
              if (booking.canCancel)
                TextButton(
                  onPressed: _busy ? null : _cancel,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.stoneGrey,
                  ),
                  child: const Text('Cancel request'),
                ),
              if (canGiveFeedback)
                TextButton.icon(
                  onPressed: _busy ? null : _leaveFeedback,
                  icon: const Icon(Icons.rate_review_outlined, size: 18),
                  label: const Text('Share feedback'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FeedbackDialog extends StatefulWidget {
  const _FeedbackDialog({required this.operatorName});

  final String operatorName;

  @override
  State<_FeedbackDialog> createState() => _FeedbackDialogState();
}

class _FeedbackDialogState extends State<_FeedbackDialog> {
  static const _minLength = 10;
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = _controller.text.trim();
    return AlertDialog(
      title: Text('How was your trip with ${widget.operatorName}?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            maxLines: 5,
            maxLength: 1000,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'What stood out? What could have been better?',
            ),
          ),
          const Text(
            'Shown on the operator\'s page with your first name. Please describe your own experience.',
            style: TextStyle(fontSize: 12, color: AppColors.stoneGrey),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: text.length < _minLength
              ? null
              : () => Navigator.of(context).pop(text),
          child: const Text('Post feedback'),
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status, this.onPhoto = false});

  final String status;
  final bool onPhoto;

  @override
  Widget build(BuildContext context) {
    final (color, label) = switch (status) {
      'confirmed' => (AppColors.success, 'Confirmed'),
      'declined' => (AppColors.errorRed, 'Declined'),
      'cancelled' => (AppColors.stoneGrey, 'Cancelled'),
      _ => (AppColors.goldText, 'Waiting for operator'),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: onPhoto ? Colors.white : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

String _statusWord(String status) => switch (status) {
  'confirmed' => 'Confirmed',
  'requested' || 'pending' => 'Requested',
  'cancelled' => 'Cancelled',
  'declined' => 'Declined',
  _ => status,
};
