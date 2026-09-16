import 'package:ride_journal/domain/entities/ride_read_result.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';

class GetRideDetail {
  final RideRepository repository;

  const GetRideDetail(this.repository);

  Future<RideDetailResult> call(String id) => repository.getRideDetail(id);
}
