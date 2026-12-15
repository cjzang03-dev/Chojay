import '../../../core/config/supabase_client.dart';
import '../../itineraries/domain/itinerary.dart';
import '../domain/operator_profile.dart';

/// Reads the same data the website's /operators page uses: the
/// `get_verified_operators` RPC for who is listed (cross-user profile reads
/// go through RPCs because RLS hides other users' `profiles` rows), public
/// `agency_listings` for each operator's About details, and
/// `itinerary_operators` for which trips they run.
class OperatorsRepository {
  Future<List<OperatorSummary>> fetchVerifiedOperators() async {
    final rows = await supabase.rpc('get_verified_operators');
    final operators = [
      for (final r in (rows as List).cast<Map<String, dynamic>>())
        (id: r['id'] as String, name: (r['full_name'] as String?)?.trim()),
    ];
    if (operators.isEmpty) return [];
    final ids = operators.map((o) => o.id).toList();

    final results = await Future.wait<Object>([
      _listingsByOperator(ids),
      _publishedTripsByOperator(ids),
      _feedbackCounts(ids),
    ]);
    final listings = results[0] as Map<String, Map<String, dynamic>>;
    final trips = results[1] as Map<String, List<Itinerary>>;
    final feedbackCounts = results[2] as Map<String, int>;

    return [
      for (final o in operators)
        _summary(
          id: o.id,
          rpcName: o.name,
          listing: listings[o.id],
          trips: trips[o.id] ?? const [],
          feedbackCount: feedbackCounts[o.id] ?? 0,
        ),
    ];
  }

  Future<OperatorDetail> fetchOperator(String operatorId) async {
    final results = await Future.wait<Object>([
      _publicProfiles([operatorId]),
      _listingsByOperator([operatorId]),
      _publishedTripsByOperator([operatorId]),
      fetchFeedback(operatorId),
    ]);
    final profiles = results[0] as List<Map<String, dynamic>>;
    final listing = (results[1] as Map<String, Map<String, dynamic>>)[operatorId];
    final trips = (results[2] as Map<String, List<Itinerary>>)[operatorId] ?? const [];
    final feedback = results[3] as List<OperatorFeedback>;

    final summary = _summary(
      id: operatorId,
      rpcName: profiles.isEmpty ? null : (profiles.first['full_name'] as String?)?.trim(),
      listing: listing,
      trips: trips,
      feedbackCount: feedback.length,
    );
    return OperatorDetail(
      summary: summary,
      // agency_listings keeps the operator's text in `description` (there is no bio column).
      bio: (listing?['description'] ?? listing?['bio']) as String?,
      website: listing?['website'] as String?,
      packages: trips.where((t) => !t.isCurated && t.createdBy == operatorId).toList(),
      itineraries: trips.where((t) => t.isCurated).toList(),
      feedback: feedback,
    );
  }

  /// Written feedback only, newest first. Star-only reviews from before
  /// feedback became written-only have no comment and aren't shown.
  Future<List<OperatorFeedback>> fetchFeedback(String operatorId) async {
    final rows = await supabase
        .from('itinerary_booking_reviews')
        .select('comment, created_at, tourist_id, itineraries(title)')
        .eq('operator_id', operatorId)
        .not('comment', 'is', null)
        .order('created_at', ascending: false)
        .limit(50);
    final withText = rows.where((r) => (r['comment'] as String?)?.trim().isNotEmpty ?? false).toList();
    if (withText.isEmpty) return [];

    final touristIds = withText.map((r) => r['tourist_id'] as String).toSet().toList();
    final profiles = await _publicProfiles(touristIds);
    final firstNames = {
      for (final p in profiles)
        p['id'] as String: (p['full_name'] as String?)?.trim().split(RegExp(r'\s+')).first,
    };

    return [
      for (final r in withText)
        OperatorFeedback(
          comment: (r['comment'] as String).trim(),
          createdAt: DateTime.parse(r['created_at'] as String).toLocal(),
          travellerFirstName: firstNames[r['tourist_id']],
          itineraryTitle: (r['itineraries'] as Map<String, dynamic>?)?['title'] as String?,
        ),
    ];
  }

  OperatorSummary _summary({
    required String id,
    required String? rpcName,
    required Map<String, dynamic>? listing,
    required List<Itinerary> trips,
    required int feedbackCount,
  }) {
    final listingName = (listing?['full_name'] as String?)?.trim();
    final name = (rpcName?.isNotEmpty ?? false)
        ? rpcName!
        : (listingName?.isNotEmpty ?? false)
            ? listingName!
            : 'Tour operator';
    return OperatorSummary(
      id: id,
      name: name,
      photoUrl: listing?['photo_url'] as String?,
      location: listing?['location'] as String?,
      packageCount: trips.where((t) => !t.isCurated && t.createdBy == id).length,
      itineraryCount: trips.where((t) => t.isCurated).length,
      feedbackCount: feedbackCount,
      coverPhotos: trips
          .map((t) => t.coverPhotoUrl)
          .whereType<String>()
          .where((u) => u.isNotEmpty)
          .take(3)
          .toList(),
    );
  }

  Future<List<Map<String, dynamic>>> _publicProfiles(List<String> ids) async {
    final rows = await supabase.rpc('get_public_profiles_by_ids', params: {'profile_ids': ids});
    return (rows as List).cast<Map<String, dynamic>>();
  }

  Future<Map<String, Map<String, dynamic>>> _listingsByOperator(List<String> ids) async {
    final rows = await supabase.from('agency_listings').select().inFilter('profile_id', ids);
    return {for (final r in rows) r['profile_id'] as String: r};
  }

  Future<Map<String, List<Itinerary>>> _publishedTripsByOperator(List<String> ids) async {
    final rows = await supabase
        .from('itinerary_operators')
        .select('operator_id, itineraries(*)')
        .eq('status', 'approved')
        .inFilter('operator_id', ids);
    final byOperator = <String, List<Itinerary>>{};
    for (final r in rows) {
      final itinerary = r['itineraries'] as Map<String, dynamic>?;
      if (itinerary == null || itinerary['status'] != 'published') continue;
      byOperator.putIfAbsent(r['operator_id'] as String, () => []).add(Itinerary.fromJson(itinerary));
    }
    return byOperator;
  }

  Future<Map<String, int>> _feedbackCounts(List<String> ids) async {
    final rows = await supabase
        .from('itinerary_booking_reviews')
        .select('operator_id, comment')
        .inFilter('operator_id', ids)
        .not('comment', 'is', null);
    final counts = <String, int>{};
    for (final r in rows) {
      if ((r['comment'] as String?)?.trim().isEmpty ?? true) continue;
      counts.update(r['operator_id'] as String, (c) => c + 1, ifAbsent: () => 1);
    }
    return counts;
  }
}
