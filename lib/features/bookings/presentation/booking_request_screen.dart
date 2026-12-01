import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../chat/data/chat_providers.dart';
import '../../chat/presentation/chat_thread_screen.dart';
import '../../itineraries/domain/itinerary.dart';
import '../data/bookings_providers.dart';
import '../../travel_info/presentation/how_booking_works_screen.dart';
import 'package:chojay/core/utils/friendly_error.dart';

/// A short, curated list rather than every country on earth — covers the
/// nationalities Bhutan's government fee (SDF) actually distinguishes
/// (India, Bangladesh, Maldives pay a different rate from everyone else)
/// plus the countries Bhutan's tourists most commonly come from.
const _nationalities = [
  'India',
  'Bangladesh',
  'Maldives',
  'United States',
  'United Kingdom',
  'Australia',
  'Canada',
  'Germany',
  'France',
  'Japan',
  'Singapore',
  'Other',
];

/// Build order step 5: pick an operator from the approved list (already
/// done on the detail screen), show the itinerary's indicative price as-is
/// (never recalculated here), and submit a quote *request* — not a
/// booking. Submitting also starts (or reuses) a chat thread with the
/// operator and drops in a summary message — per product decision, exact
/// terms including group/room pricing are confirmed there, not
/// auto-calculated here.
class BookingRequestScreen extends ConsumerStatefulWidget {
  const BookingRequestScreen({
    super.key,
    required this.itinerary,
    required this.operator,
  });

  final Itinerary itinerary;
  final ApprovedOperator operator;

  @override
  ConsumerState<BookingRequestScreen> createState() =>
      _BookingRequestScreenState();
}

class _BookingRequestScreenState extends ConsumerState<BookingRequestScreen> {
  DateTime? _travelStartDate;
  int _travelerCount = 2;
  String? _nationality;
  final _notesController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _travelStartDate ?? now.add(const Duration(days: 30)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 730)),
    );
    if (picked != null) setState(() => _travelStartDate = picked);
  }

  Future<void> _submit() async {
    final travelStartDate = _travelStartDate;
    if (travelStartDate == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pick a travel start date first.')),
      );
      return;
    }
    if (_nationality == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select your passport nationality first.')),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final userNotes = _notesController.text.trim();
      final notes = [
        'Passport nationality: $_nationality.',
        if (userNotes.isNotEmpty) userNotes,
      ].join(' ');

      await ref.read(bookingsRepositoryProvider).createBookingRequest(
            itineraryId: widget.itinerary.id,
            operatorId: widget.operator.profileId,
            travelStartDate: travelStartDate,
            travelerCount: _travelerCount,
            indicativePriceSnapshot: widget.itinerary.indicativePrice,
            notes: notes,
          );
      ref.invalidate(myBookingsProvider);
      if (!mounted) return;

      // Best-effort: the quote request itself already succeeded above, so
      // a hiccup here shouldn't block the user — fall back to a plain
      // confirmation instead of opening the thread.
      try {
        final chatRepository = ref.read(chatRepositoryProvider);
        final conversationId =
            await chatRepository.startOrGetConversation(widget.operator.profileId);
        final dateLabel =
            '${travelStartDate.year}-${travelStartDate.month.toString().padLeft(2, '0')}-${travelStartDate.day.toString().padLeft(2, '0')}';
        await chatRepository.sendMessage(
          conversationId: conversationId,
          receiverId: widget.operator.profileId,
          content: 'New booking request: "${widget.itinerary.title}" — '
              '$dateLabel, $_travelerCount traveler(s), $_nationality passport. '
              '${widget.itinerary.indicativePrice ?? ''} sample price — '
              'let\'s confirm exact details here.',
        );
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ChatThreadScreen(
              conversationId: conversationId,
              otherUserId: widget.operator.profileId,
              otherDisplayName: widget.operator.displayName,
            ),
          ),
        );
      } catch (_) {
        if (!mounted) return;
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Quote request sent to ${widget.operator.displayName}. '
              'Track it in the My trips tab.',
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Couldn\'t send request. ${friendlyError(e)}')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final itinerary = widget.itinerary;
    final dateLabel = _travelStartDate == null
        ? 'Choose a date'
        : '${_travelStartDate!.year}-${_travelStartDate!.month.toString().padLeft(2, '0')}-${_travelStartDate!.day.toString().padLeft(2, '0')}';

    return Scaffold(
      appBar: AppBar(title: const Text('Book this trip')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(itinerary.title,
                      style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('with ${widget.operator.displayName} · ${widget.operator.roleLabel}',
                      style: TextStyle(color: AppColors.stoneGrey)),
                  if (itinerary.indicativePrice != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Sample price · from ${itinerary.indicativePrice!}',
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: AppColors.himalayanGreenDark,
                      ),
                    ),
                    Text(
                      'Government fees depend on nationality and age — '
                      'confirm current rates with your operator. This isn\'t '
                      'a final charge — nothing is paid until the operator confirms.',
                      style: TextStyle(fontSize: 12, color: AppColors.stoneGrey, height: 1.4),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Travel start date', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _isSubmitting ? null : _pickDate,
            icon: const Icon(Icons.calendar_month_outlined),
            label: Text(dateLabel),
          ),
          const SizedBox(height: 24),
          Text('Number of travelers', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          Row(
            children: [
              IconButton.filledTonal(
                onPressed: _isSubmitting || _travelerCount <= 1
                    ? null
                    : () => setState(() => _travelerCount--),
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 56,
                child: Text(
                  '$_travelerCount',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton.filledTonal(
                onPressed: _isSubmitting || _travelerCount >= 20
                    ? null
                    : () => setState(() => _travelerCount++),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text('Passport nationality', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Government fees depend on nationality and age.',
            style: TextStyle(fontSize: 12, color: AppColors.stoneGrey),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _nationality,
            isExpanded: true,
            decoration: const InputDecoration(hintText: 'Select nationality'),
            items: [
              for (final nationality in _nationalities)
                DropdownMenuItem(value: nationality, child: Text(nationality)),
            ],
            onChanged: _isSubmitting
                ? null
                : (value) => setState(() => _nationality = value),
          ),
          const SizedBox(height: 24),
          Text('Anything the operator should know? (optional)',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _notesController,
            enabled: !_isSubmitting,
            maxLines: 3,
            decoration: const InputDecoration(
              border: OutlineInputBorder(),
              hintText: 'e.g. dietary needs, flexible dates, group size',
            ),
          ),
          const SizedBox(height: 28),
          ElevatedButton(
            onPressed: _isSubmitting ? null : _submit,
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Send booking request'),
          ),
          const SizedBox(height: 6),
          const HowBookingWorksLink(center: true),
        ],
      ),
    );
  }
}
