import '../../../core/config/supabase_client.dart';
import '../../../core/utils/dates.dart';
import '../domain/booking_request.dart';
import '../domain/booking_review.dart';

class BookingsRepository {
  /// Creates a booking *request* — no payment, no final price. The operator
  /// confirms availability and exact terms (including group/room pricing)
  /// directly with the tourist once chat (build order step 6) lands.
  Future<void> createBookingRequest({
    required String itineraryId,
    required String operatorId,
    required DateTime travelStartDate,
    required int travelerCount,
    String? indicativePriceSnapshot,
    String? notes,
    String? itineraryTitle,
  }) async {
    final touristId = supabase.auth.currentUser?.id;
    if (touristId == null) {
      throw StateError('Must be signed in to request a booking.');
    }
    final date = travelStartDate.toIso8601String().split('T').first;
    await supabase.from('itinerary_bookings').insert({
      'itinerary_id': itineraryId,
      'operator_id': operatorId,
      'tourist_id': touristId,
      'travel_start_date': date,
      'traveler_count': travelerCount,
      'indicative_price_snapshot': indicativePriceSnapshot,
      'notes': notes,
    });

    // Tell the operator (best-effort: the request itself is already saved).
    try {
      await supabase.from('notifications').insert({
        'user_id': operatorId,
        'title': 'New booking request',
        'message': '${itineraryTitle ?? 'A trip'} · ${formatDate(travelStartDate)} · '
            '$travelerCount traveller${travelerCount == 1 ? '' : 's'}',
        'type': 'booking',
      });
    } catch (_) {}
  }

  /// The signed-in tourist's own booking requests, newest first, with
  /// enough of the itinerary and operator joined in for a display list.
  ///
  /// Assumes Postgres' default FK constraint naming
  /// (`itinerary_bookings_operator_id_fkey`) to disambiguate the two
  /// `profiles` relationships (operator_id and tourist_id) — verify this
  /// against the actual constraint name once the migration is applied.
  Future<List<BookingRequest>> fetchMyBookings() async {
    final touristId = supabase.auth.currentUser?.id;
    if (touristId == null) return [];

    final rows = await supabase
        .from('itinerary_bookings')
        .select(
          '*, itineraries(title, cover_photo_url), '
          'operator:profiles!itinerary_bookings_operator_id_fkey(full_name, email)',
        )
        .eq('tourist_id', touristId)
        .order('created_at', ascending: false);

    // Bookings made straight with an operator on the website.
    final directRows = await supabase
        .from('bookings')
        .select('id, agency_id, guide_id, start_date, num_persons, status, message, created_at')
        .eq('tourist_id', touristId)
        .order('created_at', ascending: false);
    final operatorIds = directRows
        .map((r) => r['agency_id'] as String?)
        .whereType<String>()
        .toSet()
        .toList();
    var namesById = <String, String?>{};
    if (operatorIds.isNotEmpty) {
      final profiles = await supabase
          .rpc('get_public_profiles_by_ids', params: {'profile_ids': operatorIds}) as List;
      namesById = {for (final p in profiles) (p as Map)['id'] as String: p['full_name'] as String?};
    }

    // Guides the operator put on these trips: itinerary bookings point to
    // the guide's account (RUN_THIS_9), website bookings to a guide listing.
    final guideIds = rows.map((r) => r['guide_id'] as String?).whereType<String>().toSet().toList();
    var guideNames = <String, String?>{};
    if (guideIds.isNotEmpty) {
      try {
        final people = await supabase.rpc('get_contact_profiles', params: {'profile_ids': guideIds}) as List;
        guideNames = {for (final p in people) (p as Map)['id'] as String: p['full_name'] as String?};
      } catch (_) {}
    }
    final listingIds = directRows.map((r) => r['guide_id'] as String?).whereType<String>().toSet().toList();
    var listingNames = <String, String?>{};
    if (listingIds.isNotEmpty) {
      final listings = await supabase.from('guide_listings').select('id, full_name').inFilter('id', listingIds);
      listingNames = {for (final l in listings) l['id'] as String: l['full_name'] as String?};
    }

    return [
      ...rows.map((r) => BookingRequest.fromJson(r).withGuideName(guideNames[r['guide_id']])),
      ...directRows.map((r) => BookingRequest.fromDirectJson(r, operatorName: namesById[r['agency_id']])
          .withGuideName(listingNames[r['guide_id']])),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  /// The signed-in tourist's own reviews of their itinerary bookings,
  /// keyed by `itinerary_booking_id`, so the bookings list can show
  /// "already reviewed" state without a per-tile query.
  Future<Map<String, BookingReview>> fetchMyReviews() async {
    final touristId = supabase.auth.currentUser?.id;
    if (touristId == null) return {};

    final rows = await supabase
        .from('itinerary_booking_reviews')
        .select('itinerary_booking_id, rating, comment')
        .eq('tourist_id', touristId);
    return {
      for (final row in rows)
        row['itinerary_booking_id'] as String: BookingReview.fromJson(row),
    };
  }

  /// Leaves written feedback for a confirmed booking whose trip has
  /// started (enforced by the UI, matching the website). Feedback is
  /// written-only — no star rating.
  Future<void> submitFeedback({
    required String itineraryBookingId,
    required String itineraryId,
    required String operatorId,
    required String comment,
    String? itineraryTitle,
  }) async {
    final touristId = supabase.auth.currentUser?.id;
    if (touristId == null) {
      throw StateError('Must be signed in to leave feedback.');
    }
    await supabase.from('itinerary_booking_reviews').insert({
      'itinerary_booking_id': itineraryBookingId,
      'itinerary_id': itineraryId,
      'operator_id': operatorId,
      'tourist_id': touristId,
      'comment': comment,
    });

    // Best-effort: the feedback itself already succeeded above.
    try {
      await supabase.from('notifications').insert({
        'user_id': operatorId,
        'title': 'New feedback from a traveller',
        'message':
            '"${comment.length > 80 ? '${comment.substring(0, 80)}...' : comment}"'
            '${itineraryTitle != null ? ' — $itineraryTitle' : ''}',
        'type': 'success',
      });
    } catch (_) {}
  }

  /// Cancels a request the operator hasn't answered yet. The database only
  /// allows a tourist to move their own 'requested' booking to 'cancelled'.
  Future<void> cancelRequest(BookingRequest booking) async {
    final touristId = supabase.auth.currentUser?.id;
    if (touristId == null) throw StateError('Must be signed in.');
    final updated = await supabase
        .from(booking.isDirect ? 'bookings' : 'itinerary_bookings')
        .update({'status': 'cancelled'})
        .eq('id', booking.id)
        .eq('tourist_id', touristId)
        .eq('status', booking.isDirect ? 'pending' : 'requested')
        .select('id');
    if (updated.isEmpty) {
      throw StateError('This request can no longer be cancelled — the operator may have just replied.');
    }
    try {
      await supabase.from('notifications').insert({
        'user_id': booking.operatorId,
        'title': 'Booking request cancelled',
        'message': 'A traveller cancelled their booking request'
            '${booking.itineraryTitle != null ? ' for "${booking.itineraryTitle}"' : ''}.',
        'type': 'info',
      });
    } catch (_) {}
  }
}
