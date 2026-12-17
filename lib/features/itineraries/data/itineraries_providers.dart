import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/itinerary.dart';
import 'itineraries_repository.dart';

final itinerariesRepositoryProvider = Provider<ItinerariesRepository>((ref) {
  return ItinerariesRepository();
});

final publishedItinerariesProvider =
    FutureProvider.autoDispose<List<Itinerary>>((ref) {
  return ref.watch(itinerariesRepositoryProvider).fetchPublished();
});

final itineraryDetailProvider = FutureProvider.autoDispose
    .family<ItineraryDetail, String>((ref, itineraryId) {
  return ref.watch(itinerariesRepositoryProvider).fetchDetail(itineraryId);
});

/// Whether the traveller has an open "line up an operator" request for a trip.
final itineraryRequestedProvider =
    FutureProvider.autoDispose.family<bool, String>((ref, itineraryId) {
  return ref.watch(itinerariesRepositoryProvider).hasOpenRequest(itineraryId);
});

/// Backs the sign-in screen's hero photo — a real published itinerary
/// photo rather than a flat icon.
final signInHeroPhotoProvider = FutureProvider.autoDispose<String?>((ref) {
  return ref.watch(itinerariesRepositoryProvider).fetchFeaturedCoverPhoto();
});
