import 'package:ride_journal/domain/entities/ride_summary.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';

class GetOutboxRides {
  final RideRepository repository;

  const GetOutboxRides(this.repository);

  Future<List<RideSummary>> call() => repository.getOutboxRides();
}
