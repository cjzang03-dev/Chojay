import '../../../core/config/supabase_client.dart';
import '../domain/itinerary.dart';

class ItinerariesRepository {
  /// Whether the signed-in traveller already asked us to line up an
  /// operator for this trip (and it's still open).
  Future<bool> hasOpenRequest(String itineraryId) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) return false;
    final rows = await supabase
        .from('itinerary_requests')
        .select('id')
        .eq('tourist_id', uid)
        .eq('itinerary_id', itineraryId)
        .inFilter('status', ['pending', 'in_progress'])
        .limit(1);
    return rows.isNotEmpty;
  }

  /// Asks our team to line up a verified operator for a trip that has none
  /// yet — the same request the website sends. A database trigger tells
  /// the admins.
  Future<void> requestItinerary(String itineraryId, String? notes) async {
    final uid = supabase.auth.currentUser?.id;
    if (uid == null) throw StateError('Please sign in first.');
    await supabase.from('itinerary_requests').insert({
      'tourist_id': uid,
      'itinerary_id': itineraryId,
      'notes': (notes ?? '').trim().isEmpty ? null : notes!.trim(),
      'status': 'pending',
    });
  }

  /// The public catalog: published itineraries only, newest first.
  Future<List<Itinerary>> fetchPublished() async {
    final rows = await supabase
        .from('itineraries')
        .select()
        .eq('status', 'published')
        .order('created_at', ascending: false);
    return rows.map(Itinerary.fromJson).toList();
  }

  /// A single real cover photo for the sign-in screen's hero background —
  /// reuses already-approved itinerary photography instead of introducing
  /// a new (untrusted) external image source. Works pre-auth: this table's
  /// published rows are publicly readable, same as the website's own
  /// unauthenticated /explore browsing.
  Future<String?> fetchFeaturedCoverPhoto() async {
    final rows = await supabase
        .from('itineraries')
        .select('cover_photo_url')
        .eq('status', 'published')
        .not('cover_photo_url', 'is', null)
        .order('created_at', ascending: false)
        .limit(1);
    if (rows.isEmpty) return null;
    return rows.first['cover_photo_url'] as String?;
  }

  Future<Itinerary> fetchById(String id) async {
    final row =
        await supabase.from('itineraries').select().eq('id', id).single();
    return Itinerary.fromJson(row);
  }

  Future<List<ItineraryDay>> fetchDays(String itineraryId) async {
    final rows = await supabase
        .from('itinerary_days')
        .select()
        .eq('itinerary_id', itineraryId)
        .order('day_number', ascending: true);
    return rows.map(ItineraryDay.fromJson).toList();
  }

  /// The tourist's picker list: operators who applied and were admin-approved
  /// for this specific itinerary — never auto-assigned (product decision).
  Future<List<ApprovedOperator>> fetchApprovedOperators(
    String itineraryId,
  ) async {
    final rows = await supabase
        .from('itinerary_operators')
        .select('operator_id')
        .eq('itinerary_id', itineraryId)
        .eq('status', 'approved');

    final operatorIds =
        rows.map((r) => r['operator_id'] as String).toList();
    if (operatorIds.isEmpty) return [];

    // Batched, RLS-safe profile lookup — matches ChatRepository's pattern
    // rather than embedding `profiles` directly (see ApprovedOperator.fromRow).
    final profiles = await supabase
        .rpc('get_public_profiles_by_ids', params: {'profile_ids': operatorIds});
    final profilesById = {
      for (final p in (profiles as List)) (p as Map)['id'] as String: p,
    };

    return rows
        .map((r) => ApprovedOperator.fromRow(
              r,
              profile: profilesById[r['operator_id']] as Map<String, dynamic>?,
            ))
        .toList();
  }

  Future<ItineraryDetail> fetchDetail(String itineraryId) async {
    final itinerary = await fetchById(itineraryId);
    final results = await Future.wait([
      fetchDays(itineraryId),
      fetchApprovedOperators(itineraryId),
    ]);
    return ItineraryDetail(
      itinerary: itinerary,
      days: results[0] as List<ItineraryDay>,
      approvedOperators: results[1] as List<ApprovedOperator>,
    );
  }
}
