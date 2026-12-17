import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/links.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/dates.dart';
import '../../../core/widgets/error_state.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/presentation/chat_thread_screen.dart';
import '../../favorites/data/favorites_providers.dart';
import '../../itineraries/domain/itinerary.dart';
import '../../itineraries/presentation/itinerary_detail_screen.dart';
import '../data/operators_providers.dart';
import '../domain/operator_profile.dart';
import 'operator_card.dart';
import '../../travel_info/presentation/how_booking_works_screen.dart';
import 'package:chojay/core/utils/friendly_error.dart';

class OperatorProfileScreen extends ConsumerWidget {
  const OperatorProfileScreen({super.key, required this.operatorId});

  final String operatorId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detailAsync = ref.watch(operatorDetailProvider(operatorId));
    final isSaved = ref.watch(savedOperatorIdsProvider).valueOrNull?.contains(operatorId) ?? false;

    return Scaffold(
      appBar: AppBar(
        actions: [
          IconButton(
            tooltip: isSaved ? 'Remove from saved' : 'Save operator',
            onPressed: () => ref.read(savedOperatorIdsProvider.notifier).toggle(operatorId),
            icon: Icon(
              isSaved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              color: isSaved ? AppColors.errorRed : null,
            ),
          ),
        ],
      ),
      body: detailAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorState(
          message: friendlyError(error),
          onRetry: () => ref.invalidate(operatorDetailProvider(operatorId)),
        ),
        data: (detail) => RefreshIndicator(
          onRefresh: () => ref.refresh(operatorDetailProvider(operatorId).future),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
            children: [
              _Header(detail: detail),
              if (detail.hasAbout) ...[
                const _SectionTitle('About'),
                _About(detail: detail),
              ],
              const _SectionTitle('Their Packages'),
              if (detail.packages.isEmpty)
                const _Muted('No packages of their own published yet.')
              else
                for (final trip in detail.packages) _TripRow(itinerary: trip),
              if (detail.itineraries.isNotEmpty) ...[
                const _SectionTitle('Our itineraries they run'),
                for (final trip in detail.itineraries) _TripRow(itinerary: trip),
              ],
              const _SectionTitle('What travellers say'),
              _FeedbackList(feedback: detail.feedback),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends ConsumerStatefulWidget {
  const _Header({required this.detail});

  final OperatorDetail detail;

  @override
  ConsumerState<_Header> createState() => _HeaderState();
}

class _HeaderState extends ConsumerState<_Header> {
  bool _openingChat = false;

  Future<void> _chat() async {
    final summary = widget.detail.summary;
    setState(() => _openingChat = true);
    try {
      final conversationId =
          await ref.read(chatRepositoryProvider).startOrGetConversation(summary.id);
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => ChatThreadScreen(
            conversationId: conversationId,
            otherUserId: summary.id,
            otherDisplayName: summary.name,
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
    final summary = widget.detail.summary;
    final location = summary.location?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            OperatorAvatar(summary: summary, size: 64),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(summary.name, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(Icons.verified_outlined, size: 15, color: AppColors.success),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Verified operator${location != null && location.isNotEmpty ? ' · $location' : ''}',
                          style: const TextStyle(fontSize: 12.5, color: AppColors.success, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  Text(
                    summary.feedbackCount == 0
                        ? 'No traveller reviews yet'
                        : '${summary.feedbackCount} traveller review${summary.feedbackCount == 1 ? '' : 's'}',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.stoneGrey),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: _openingChat ? null : _chat,
            icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
            label: const Text('Chat with this operator'),
          ),
        ),
        const SizedBox(height: 2),
        const HowBookingWorksLink(),
      ],
    );
  }
}

class _About extends StatelessWidget {
  const _About({required this.detail});

  final OperatorDetail detail;

  @override
  Widget build(BuildContext context) {
    final bio = detail.bio?.trim();
    final location = detail.summary.location?.trim();
    final website = detail.website?.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (bio != null && bio.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(bio, style: const TextStyle(height: 1.55)),
          ),
        if (location != null && location.isNotEmpty)
          _AboutLine(icon: Icons.place_outlined, text: location),
        if (website != null && website.isNotEmpty)
          InkWell(
            onTap: () => openExternal(context, website.startsWith('http') ? website : 'https://$website'),
            child: _AboutLine(icon: Icons.public_rounded, text: website, link: true),
          ),
      ],
    );
  }
}

class _AboutLine extends StatelessWidget {
  const _AboutLine({required this.icon, required this.text, this.link = false});

  final IconData icon;
  final String text;
  final bool link;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.himalayanGreen),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                color: link ? AppColors.himalayanGreen : AppColors.stoneGrey,
                decoration: link ? TextDecoration.underline : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TripRow extends StatelessWidget {
  const _TripRow({required this.itinerary});

  final Itinerary itinerary;

  void _open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ItineraryDetailScreen(itineraryId: itinerary.id)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final facts = [
      if (itinerary.durationLabel.isNotEmpty) itinerary.durationLabel,
      if (itinerary.difficulty != null) itinerary.difficulty!,
    ].join(' · ');
    final photo = itinerary.coverPhotoUrl;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(context),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 100,
                child: photo != null && photo.isNotEmpty
                    ? Image.network(photo, fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const _PhotoPlaceholder())
                    : const _PhotoPlaceholder(),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(itinerary.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700)),
                      if (facts.isNotEmpty)
                        Text(facts, style: const TextStyle(fontSize: 12, color: AppColors.stoneGrey)),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              itinerary.shortPrice == null ? 'Price on request' : 'from ${itinerary.shortPrice}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.himalayanGreen),
                            ),
                          ),
                          FilledButton(
                            onPressed: () => _open(context),
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(horizontal: 14),
                              visualDensity: VisualDensity.compact,
                            ),
                            child: const Text('Book'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhotoPlaceholder extends StatelessWidget {
  const _PhotoPlaceholder();

  @override
  Widget build(BuildContext context) {
    // A real Bhutan photo, not an icon (too small here for the "Sample photo" label).
    return Image.asset('assets/images/tigers_nest.jpg', fit: BoxFit.cover);
  }
}

class _FeedbackList extends StatefulWidget {
  const _FeedbackList({required this.feedback});

  final List<OperatorFeedback> feedback;

  @override
  State<_FeedbackList> createState() => _FeedbackListState();
}

class _FeedbackListState extends State<_FeedbackList> {
  bool _showAll = false;

  @override
  Widget build(BuildContext context) {
    if (widget.feedback.isEmpty) {
      return const _Muted('No feedback yet. Travellers can leave feedback after their trip.');
    }
    final shown = _showAll ? widget.feedback : widget.feedback.take(3).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in shown)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.mist,
              borderRadius: BorderRadius.circular(AppRadius.sm),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '"${item.comment}"',
                  style: TextStyle(
                    fontFamily: Theme.of(context).textTheme.headlineSmall?.fontFamily,
                    fontStyle: FontStyle.italic,
                    fontSize: 14.5,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  [
                    item.travellerFirstName ?? 'Traveller',
                    if (item.itineraryTitle != null) item.itineraryTitle!,
                    formatMonthYear(item.createdAt),
                  ].join(' · '),
                  style: const TextStyle(fontSize: 12, color: AppColors.stoneGrey),
                ),
              ],
            ),
          ),
        if (!_showAll && widget.feedback.length > 3)
          TextButton(
            onPressed: () => setState(() => _showAll = true),
            child: Text('Read all ${widget.feedback.length} reviews'),
          ),
      ],
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 10),
      child: Text(text, style: Theme.of(context).textTheme.titleLarge),
    );
  }
}

class _Muted extends StatelessWidget {
  const _Muted(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(text, style: const TextStyle(color: AppColors.stoneGrey, height: 1.4));
  }
}
