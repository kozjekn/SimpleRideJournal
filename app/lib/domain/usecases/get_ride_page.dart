import 'package:ride_journal/domain/entities/ride_read_result.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';

class GetRidePage {
  final RideRepository repository;

  const GetRidePage(this.repository);

  Future<RidePageResult> call({
    required int skip,
    required int limit,
    bool rebuildCache = false,
  }) {
    return repository.getRidePage(
      skip: skip,
      limit: limit,
      rebuildCache: rebuildCache,
    );
  }
}
