import '../../../core/config/supabase_client.dart';
import '../../../core/utils/dates.dart';
import '../domain/incoming_booking.dart';
import '../domain/itinerary_application.dart';

/// A guide's link to an operator (agency_guides): pending until the
/// operator accepts them under Dashboard → My Guides.
class GuideOperatorLink {
  const GuideOperatorLink({required this.operatorId, required this.operatorName, required this.status});
  final String operatorId;
  final String operatorName;
  final String status;
  bool get isActive => status == 'active';
}

/// One of an operator's guides, for assigning to a booking. [listingId] is
/// their guide listing, which website bookings point to.
class TeamGuide {
  const TeamGuide({required this.profileId, required this.name, this.listingId});
  final String profileId;
  final String name;
  final String? listingId;
}

class PartnerRepository {
  String get _currentUserId {
    final id = supabase.auth.currentUser?.id;
    if (id == null) throw StateError('Must be signed in.');
    return id;
  }

  /// All of this operator/guide's applications, any status, so their
  /// dashboard can show pending/rejected as well as approved.
  Future<List<ItineraryApplication>> fetchApplications() async {
    final rows = await supabase
        .from('itinerary_operators')
        .select('*, itineraries(title, cover_photo_url)')
        .eq('operator_id', _currentUserId)
        .order('applied_at', ascending: false);
    return rows.map(ItineraryApplication.fromJson).toList();
  }

  /// Applies to fulfill [itineraryId]. No-ops (via the unique constraint)
  /// if already applied — surfaced as an error the UI ignores/refreshes on.
  Future<void> applyToItinerary(String itineraryId) async {
    await supabase.from('itinerary_operators').insert({
      'itinerary_id': itineraryId,
      'operator_id': _currentUserId,
      'status': 'pending',
    });
  }

  /// Booking requests travellers have sent this operator/guide, newest
  /// first: itinerary bookings plus (for operators) bookings made straight
  /// from their profile page on the website.
  Future<List<IncomingBooking>> fetchIncomingBookings() async {
    final userId = _currentUserId;
    // guide_id is needed so the card shows who is guiding (and "Change guide").
    const directCols = 'id, tourist_id, tourist_name, start_date, end_date, num_persons, status, message, created_at, guide_id, '
        'arrival_datetime, flight_number';

    // These don't depend on each other, so fetch them together.
    Future<List<Map<String, dynamic>>> assignedTrips() async {
      // Trips this person is the assigned guide on (RUN_THIS_9).
      try {
        return List<Map<String, dynamic>>.from(await supabase
            .from('itinerary_bookings')
            .select('*, itineraries(title)')
            .eq('guide_id', userId)
            .neq('operator_id', userId));
      } catch (_) {
        return [];
      }
    }

    Future<List<Map<String, dynamic>>> assignedDirectTrips() async {
      // Website bookings point to the guide's listing, not their account.
      final myListings = await supabase.from('guide_listings').select('id').eq('user_id', userId);
      final listingIds = myListings.map((l) => l['id'] as String).toList();
      if (listingIds.isEmpty) return [];
      return List<Map<String, dynamic>>.from(
          await supabase.from('bookings').select(directCols).inFilter('guide_id', listingIds));
    }

    final results = await Future.wait<List<Map<String, dynamic>>>([
      supabase
          .from('itinerary_bookings')
          .select('*, itineraries(title)')
          .eq('operator_id', userId)
          .order('created_at', ascending: false)
          .then((r) => List<Map<String, dynamic>>.from(r)),
      supabase
          .from('bookings')
          .select(directCols)
          .eq('agency_id', userId)
          .order('created_at', ascending: false)
          .then((r) => List<Map<String, dynamic>>.from(r)),
      assignedTrips(),
      assignedDirectTrips(),
    ]);
    final rows = results[0], directRows = results[1], assignedRows = results[2], assignedDirect = results[3];

    final bookings = [
      ...rows.map(IncomingBooking.fromJson),
      ...directRows.map(IncomingBooking.fromDirectJson),
      ...assignedRows.map((r) => IncomingBooking.fromJson(r).asAssignedToMe()),
      ...assignedDirect.map((r) => IncomingBooking.fromDirectJson(r).asAssignedToMe()),
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final touristIds = bookings.map((b) => b.touristId).toSet().toList();
    if (touristIds.isEmpty) return bookings;

    final namesById = await _contactNames(touristIds);
    return bookings
        .map((b) => b.copyWithTouristName(namesById[b.touristId]))
        .toList();
  }

  /// Names of travellers who booked or messaged this person. Uses the
  /// contact lookup from RUN_THIS_8; falls back to the public lookup (which
  /// leaves travellers out) if that script hasn't been run yet.
  Future<Map<String, String?>> _contactNames(List<String> ids) async {
    List rows;
    try {
      rows = await supabase.rpc('get_contact_profiles', params: {'profile_ids': ids}) as List;
    } catch (_) {
      rows = await supabase.rpc('get_public_profiles_by_ids', params: {'profile_ids': ids}) as List;
    }
    return {for (final p in rows) (p as Map)['id'] as String: p['full_name'] as String?};
  }

  /// Confirms or declines a request and tells the traveller — the same
  /// update and notification the website's operator dashboard sends.
  Future<void> respondToBooking(IncomingBooking booking, {required bool confirm}) async {
    final status = confirm ? 'confirmed' : 'declined';
    final table = booking.isDirect ? 'bookings' : 'itinerary_bookings';
    final updated = await supabase
        .from(table)
        .update({'status': status})
        .eq('id', booking.id)
        .select('id');
    if ((updated as List).isEmpty) {
      throw StateError("This booking couldn't be updated. Please try again.");
    }
    final trip = booking.itineraryTitle ?? 'your trip';
    await supabase.from('notifications').insert({
      'user_id': booking.touristId,
      'title': confirm ? 'Booking confirmed' : 'Booking declined',
      'message': confirm
          ? (booking.isDirect
              ? 'Your booking is confirmed. Agree the final price and payment with the operator in Messages — their payment details are under My Bookings.'
              : 'Your booking for "$trip" has been confirmed. Message the operator to arrange payment and details.')
          : (booking.isDirect
              ? 'Your booking request was declined. Please try booking another operator.'
              : 'Your booking request for "$trip" was declined. Try booking another operator for this itinerary.'),
      'type': confirm ? 'success' : 'warning',
      'related_id': booking.id,
    });
  }

  /// The operator(s) this guide has joined or asked to join.
  Future<List<GuideOperatorLink>> fetchMyOperators() async {
    final rows = await supabase
        .from('agency_guides')
        .select('agency_id, status')
        .eq('guide_id', _currentUserId);
    final ids = rows.map((r) => r['agency_id'] as String).toSet().toList();
    if (ids.isEmpty) return [];
    final profiles = await supabase.rpc('get_public_profiles_by_ids', params: {'profile_ids': ids}) as List;
    final names = {for (final p in profiles) (p as Map)['id'] as String: p['full_name'] as String?};
    return rows
        .map((r) => GuideOperatorLink(
              operatorId: r['agency_id'] as String,
              operatorName: names[r['agency_id']] ?? 'Your operator',
              status: r['status'] as String? ?? 'pending',
            ))
        .toList();
  }

  /// This operator's active guides, with their listing ids where they have one.
  Future<List<TeamGuide>> fetchTeamGuides() async {
    final team = await supabase
        .from('agency_guides')
        .select('guide_id')
        .eq('agency_id', _currentUserId)
        .eq('status', 'active');
    final ids = team.map((r) => r['guide_id'] as String).toList();
    if (ids.isEmpty) return [];
    final listings = await supabase
        .from('guide_listings')
        .select('id, user_id, full_name')
        .inFilter('user_id', ids)
        .eq('status', 'active');
    final listingByUser = {for (final l in listings) l['user_id'] as String: l};
    // Team members' names (contact lookup, RUN_THIS_8), else their listing's name.
    final names = <String, String?>{};
    try {
      final people = await supabase.rpc('get_contact_profiles', params: {'profile_ids': ids}) as List;
      for (final p in people) {
        names[(p as Map)['id'] as String] = p['full_name'] as String?;
      }
    } catch (_) {}
    return ids
        .map((id) => TeamGuide(
              profileId: id,
              name: names[id] ?? listingByUser[id]?['full_name'] as String? ?? 'Guide',
              listingId: listingByUser[id]?['id'] as String?,
            ))
        .toList();
  }

  /// Puts one of the operator's guides on a booking and tells the guide and
  /// the traveller. Itinerary bookings store the guide's account; website
  /// bookings store their guide listing.
  Future<void> assignGuide(IncomingBooking booking, TeamGuide guide) async {
    final value = booking.isDirect ? guide.listingId : guide.profileId;
    if (value == null) {
      throw StateError("${guide.name}'s guide profile isn't public yet, so they can't be put on this booking.");
    }
    final updated = await supabase
        .from(booking.isDirect ? 'bookings' : 'itinerary_bookings')
        .update({'guide_id': value})
        .eq('id', booking.id)
        .select('id') as List;
    if (updated.isEmpty) throw StateError("The booking couldn't be updated.");
    final trip = booking.isDirect ? 'a trip' : '"${booking.itineraryTitle ?? 'a trip'}"';
    final date = formatDate(booking.travelStartDate);
    await supabase.from('notifications').insert([
      {
        'user_id': guide.profileId,
        'title': "You're guiding a trip",
        'message': "You've been assigned to $trip starting $date (${booking.travelerCount} "
            "traveller${booking.travelerCount == 1 ? '' : 's'}). It's in your Bookings.",
        'type': 'booking',
        'related_id': booking.id,
      },
      {
        'user_id': booking.touristId,
        'title': 'Your guide is confirmed',
        'message': '${guide.name} will be your guide for $trip.',
        'type': 'success',
        'related_id': booking.id,
      },
    ]);
  }
}
