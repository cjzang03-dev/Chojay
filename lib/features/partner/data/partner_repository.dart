import '../../../core/config/supabase_client.dart';
import '../domain/incoming_booking.dart';
import '../domain/itinerary_application.dart';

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
    final rows = await supabase
        .from('itinerary_bookings')
        .select('*, itineraries(title)')
        .eq('operator_id', userId)
        .order('created_at', ascending: false);
    final directRows = await supabase
        .from('bookings')
        .select('id, tourist_id, tourist_name, start_date, end_date, num_persons, status, message, created_at')
        .eq('agency_id', userId)
        .order('created_at', ascending: false);

    final bookings = [
      ...rows.map(IncomingBooking.fromJson),
      ...directRows.map(IncomingBooking.fromDirectJson),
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
}
