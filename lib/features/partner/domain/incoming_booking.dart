/// A traveller's booking request directed at the signed-in operator/guide:
/// either for one of our itineraries (`itinerary_bookings`) or made straight
/// with the operator from their profile page on the website (`bookings`).
class IncomingBooking {
  const IncomingBooking({
    required this.id,
    required this.itineraryId,
    required this.touristId,
    required this.travelStartDate,
    required this.travelerCount,
    this.indicativePriceSnapshot,
    this.notes,
    required this.status,
    required this.createdAt,
    this.itineraryTitle,
    this.touristName,
    this.isDirect = false,
    this.travelEndDate,
    this.guideId,
    this.assignedToMe = false,
    this.arrivalAt,
    this.flightNumber,
  });

  final String id;
  final String itineraryId;
  final String touristId;
  final DateTime travelStartDate;
  final int travelerCount;
  final String? indicativePriceSnapshot;
  final String? notes;
  final String status;
  final DateTime createdAt;
  final String? itineraryTitle;
  final String? touristName;

  /// Booked straight with the operator (the `bookings` table), not through an itinerary.
  final bool isDirect;
  final DateTime? travelEndDate;

  /// Guide on this booking: their account (itinerary bookings) or their
  /// guide listing (website bookings).
  final String? guideId;

  /// The signed-in guide was put on this trip by their operator: they can
  /// see it and message the traveller, but confirming is the operator's job.
  final bool assignedToMe;

  /// Traveller's arrival time and flight (website bookings), if they added them.
  final DateTime? arrivalAt;
  final String? flightNumber;

  /// Still waiting for the operator to confirm or decline.
  bool get isAwaitingReply => status == 'requested' || status == 'pending';

  /// A booking made straight with the operator from their profile page.
  factory IncomingBooking.fromDirectJson(Map<String, dynamic> json) {
    final end = json['end_date'] as String?;
    return IncomingBooking(
      id: json['id'] as String,
      itineraryId: '',
      touristId: json['tourist_id'] as String,
      travelStartDate: DateTime.parse(json['start_date'] as String),
      travelEndDate: end == null ? null : DateTime.parse(end),
      travelerCount: json['num_persons'] as int? ?? 1,
      notes: json['message'] as String?,
      status: json['status'] as String? ?? 'pending',
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      touristName: json['tourist_name'] as String?,
      isDirect: true,
      guideId: json['guide_id'] as String?,
      arrivalAt: DateTime.tryParse(json['arrival_datetime'] as String? ?? ''),
      flightNumber: json['flight_number'] as String?,
    );
  }

  factory IncomingBooking.fromJson(Map<String, dynamic> json) {
    final itinerary = json['itineraries'] as Map<String, dynamic>?;
    return IncomingBooking(
      id: json['id'] as String,
      itineraryId: json['itinerary_id'] as String,
      touristId: json['tourist_id'] as String,
      travelStartDate: DateTime.parse(json['travel_start_date'] as String),
      travelerCount: json['traveler_count'] as int? ?? 1,
      indicativePriceSnapshot: json['indicative_price_snapshot'] as String?,
      notes: json['notes'] as String?,
      status: json['status'] as String? ?? 'requested',
      createdAt: DateTime.parse(json['created_at'] as String).toLocal(),
      itineraryTitle: itinerary?['title'] as String?,
      guideId: json['guide_id'] as String?,
    );
  }

  IncomingBooking asAssignedToMe() => _copy(assignedToMe: true);
  IncomingBooking withGuide(String? id) => _copy(guideId: id);

  IncomingBooking _copy({bool? assignedToMe, String? guideId}) => IncomingBooking(
        id: id,
        itineraryId: itineraryId,
        touristId: touristId,
        travelStartDate: travelStartDate,
        travelerCount: travelerCount,
        indicativePriceSnapshot: indicativePriceSnapshot,
        notes: notes,
        status: status,
        createdAt: createdAt,
        itineraryTitle: itineraryTitle,
        touristName: touristName,
        isDirect: isDirect,
        travelEndDate: travelEndDate,
        guideId: guideId ?? this.guideId,
        assignedToMe: assignedToMe ?? this.assignedToMe,
        arrivalAt: arrivalAt,
        flightNumber: flightNumber,
      );

  IncomingBooking copyWithTouristName(String? name) => IncomingBooking(
        id: id,
        itineraryId: itineraryId,
        touristId: touristId,
        travelStartDate: travelStartDate,
        travelerCount: travelerCount,
        indicativePriceSnapshot: indicativePriceSnapshot,
        notes: notes,
        status: status,
        createdAt: createdAt,
        itineraryTitle: itineraryTitle,
        touristName: name ?? touristName,
        isDirect: isDirect,
        travelEndDate: travelEndDate,
        guideId: guideId,
        assignedToMe: assignedToMe,
        arrivalAt: arrivalAt,
        flightNumber: flightNumber,
      );

  IncomingBooking copyWithStatus(String newStatus) => IncomingBooking(
        id: id,
        itineraryId: itineraryId,
        touristId: touristId,
        travelStartDate: travelStartDate,
        travelerCount: travelerCount,
        indicativePriceSnapshot: indicativePriceSnapshot,
        notes: notes,
        status: newStatus,
        createdAt: createdAt,
        itineraryTitle: itineraryTitle,
        touristName: touristName,
        isDirect: isDirect,
        travelEndDate: travelEndDate,
        guideId: guideId,
        assignedToMe: assignedToMe,
        arrivalAt: arrivalAt,
        flightNumber: flightNumber,
      );
}
