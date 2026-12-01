import '../../itineraries/domain/itinerary.dart';

/// A verified operator as listed in the Operators tab.
class OperatorSummary {
  const OperatorSummary({
    required this.id,
    required this.name,
    this.photoUrl,
    this.location,
    this.packageCount = 0,
    this.itineraryCount = 0,
    this.feedbackCount = 0,
    this.coverPhotos = const [],
  });

  final String id;
  final String name;
  final String? photoUrl;
  final String? location;

  /// The operator's own packages (source = 'operator_proposed').
  final int packageCount;

  /// Our curated itineraries this operator is approved to run.
  final int itineraryCount;
  final int feedbackCount;

  /// Up to three cover photos from their trips, for the card preview.
  final List<String> coverPhotos;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
    return parts.take(2).map((p) => p[0].toUpperCase()).join();
  }
}

/// Written feedback a traveller left after a trip with this operator.
class OperatorFeedback {
  const OperatorFeedback({
    required this.comment,
    required this.createdAt,
    this.travellerFirstName,
    this.itineraryTitle,
  });

  final String comment;
  final DateTime createdAt;
  final String? travellerFirstName;
  final String? itineraryTitle;
}

/// Everything the operator page shows.
class OperatorDetail {
  const OperatorDetail({
    required this.summary,
    this.bio,
    this.website,
    this.packages = const [],
    this.itineraries = const [],
    this.feedback = const [],
  });

  final OperatorSummary summary;
  final String? bio;
  final String? website;
  final List<Itinerary> packages;
  final List<Itinerary> itineraries;
  final List<OperatorFeedback> feedback;

  bool get hasAbout =>
      (bio?.trim().isNotEmpty ?? false) ||
      (summary.location?.trim().isNotEmpty ?? false) ||
      (website?.trim().isNotEmpty ?? false);
}
