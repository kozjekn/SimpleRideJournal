import 'package:ride_journal/domain/entities/ride.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';

class UpdateRideMeta {
  final RideRepository repository;

  const UpdateRideMeta(this.repository);

  Future<void> call(
    String id, {
    String? name,
    RideVisibility? visibility,
  }) {
    return repository.updateRideMeta(id, name: name, visibility: visibility);
  }
}
