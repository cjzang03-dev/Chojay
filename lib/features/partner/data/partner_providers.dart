import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/incoming_booking.dart';
import 'partner_repository.dart';

final partnerRepositoryProvider = Provider<PartnerRepository>((ref) {
  return PartnerRepository();
});

final incomingBookingsProvider =
    FutureProvider.autoDispose<List<IncomingBooking>>((ref) {
  return ref.watch(partnerRepositoryProvider).fetchIncomingBookings();
});

final myOperatorsProvider = FutureProvider.autoDispose<List<GuideOperatorLink>>((ref) {
  return ref.watch(partnerRepositoryProvider).fetchMyOperators();
});

final teamGuidesProvider = FutureProvider.autoDispose<List<TeamGuide>>((ref) {
  return ref.watch(partnerRepositoryProvider).fetchTeamGuides();
});
