import '../../../core/config/supabase_client.dart';

/// Operators a tourist has saved, in `saved_operators` (tourist_id,
/// operator_id) — the operator equivalent of `saved_itineraries`.
class SavedOperatorsRepository {
  Future<Set<String>> fetchIds() async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return {};
    final rows = await supabase
        .from('saved_operators')
        .select('operator_id')
        .eq('tourist_id', userId);
    return rows.map((r) => r['operator_id'] as String).toSet();
  }

  Future<void> add(String operatorId) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;
    await supabase.from('saved_operators').upsert(
      {'tourist_id': userId, 'operator_id': operatorId},
      onConflict: 'tourist_id,operator_id',
    );
  }

  Future<void> remove(String operatorId) async {
    final userId = supabase.auth.currentUser?.id;
    if (userId == null) return;
    await supabase
        .from('saved_operators')
        .delete()
        .eq('tourist_id', userId)
        .eq('operator_id', operatorId);
  }
}
