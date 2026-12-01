import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/operator_profile.dart';
import 'operators_repository.dart';

final operatorsRepositoryProvider = Provider<OperatorsRepository>((ref) {
  return OperatorsRepository();
});

final verifiedOperatorsProvider =
    FutureProvider.autoDispose<List<OperatorSummary>>((ref) {
  return ref.watch(operatorsRepositoryProvider).fetchVerifiedOperators();
});

final operatorDetailProvider =
    FutureProvider.autoDispose.family<OperatorDetail, String>((ref, operatorId) {
  return ref.watch(operatorsRepositoryProvider).fetchOperator(operatorId);
});
