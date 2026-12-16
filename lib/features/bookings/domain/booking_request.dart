/// A tourist's request to book an itinerary through a chosen, approved
/// operator. Mirrors the `itinerary_bookings` table (see
/// `supabase/migrations/20260910_itinerary_bookings.sql`) — a new,
/// additive-only table for the itinerary model, separate from the
/// website's legacy `bookings` table.
///
/// This is a *request*: no payment or final price is captured here. Per
/// product decision, the platform's indicative price is shown as-is and
/// the exact price for a given group is confirmed directly between
/// operator and tourist in chat (not auto-calculated or charged).
class BookingRequest {
  const BookingRequest({
    required this.id,
    required this.itineraryId,
    required this.operatorId,
    required this.travelStartDate,
    required this.travelerCount,
    this.indicativePriceSnapshot,
    this.notes,
    required this.status,
    required this.createdAt,
    this.itineraryTitle,
    this.itineraryCoverPhotoUrl,
    this.operatorName,
    this.isDirect = false,
    this.guideName,
  });

  final String id;
  final String itineraryId;
  final String operatorId;
  final DateTime travelStartDate;
  final int travelerCount;
  final String? indicativePriceSnapshot;
  final String? notes;
  final String status;
  final DateTime createdAt;

  // Denormalized display fields, populated when fetched via a join
  // (fetchMyBookings); absent right after a fresh insert.
  final String? itineraryTitle;
  final String? itineraryCoverPhotoUrl;
  final String? operatorName;

  /// Booked straight with an operator from their profile page on the
  /// website (the `bookings` table), not through one of our itineraries.
  final bool isDirect;

  /// The guide the operator put on this trip, once they have.
  final String? guideName;

  BookingRequest withGuideName(String? name) => BookingRequest(
        id: id,
        itineraryId: itineraryId,
        operatorId: operatorId,
        travelStartDate: travelStartDate,
        travelerCount: travelerCount,
        indicativePriceSnapshot: indicativePriceSnapshot,
        notes: notes,
        status: status,
        createdAt: createdAt,
        itineraryTitle: itineraryTitle,
        itineraryCoverPhotoUrl: itineraryCoverPhotoUrl,
        operatorName: operatorName,
        isDirect: isDirect,
        guideName: name,
      );

  /// Still waiting for the operator, so the traveller can cancel for free.
  bool get canCancel => isDirect ? status == 'pending' : status == 'requested';

  factory BookingRequest.fromDirectJson(Map<String, dynamic> json, {String? operatorName}) {
    return BookingRequest(
      id: json['id'] as String,
      itineraryId: '',
      operatorId: (json['agency_id'] as String?) ?? '',
      travelStartDate: DateTime.parse(json['start_date'] as String),
      travelerCount: json['num_persons'] as int? ?? 1,
      notes: json['message'] as String?,
      status: json['status'] as String? ?? 'pending',
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      operatorName: operatorName,
      isDirect: true,
    );
  }

  factory BookingRequest.fromJson(Map<String, dynamic> json) {
    final itinerary = json['itineraries'] as Map<String, dynamic>?;
    final operatorProfile = json['operator'] as Map<String, dynamic>?;
    return BookingRequest(
      id: json['id'] as String,
      itineraryId: json['itinerary_id'] as String,
      operatorId: json['operator_id'] as String,
      travelStartDate: DateTime.parse(json['travel_start_date'] as String),
      travelerCount: json['traveler_count'] as int? ?? 1,
      indicativePriceSnapshot: json['indicative_price_snapshot'] as String?,
      notes: json['notes'] as String?,
      status: json['status'] as String? ?? 'requested',
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      itineraryTitle: itinerary?['title'] as String?,
      itineraryCoverPhotoUrl: itinerary?['cover_photo_url'] as String?,
      operatorName: (operatorProfile?['full_name'] as String?)?.trim().isNotEmpty == true
          ? operatorProfile!['full_name'] as String
          : operatorProfile?['email'] as String?,
    );
  }
}
