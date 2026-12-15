import 'package:ride_journal/domain/entities/sync_outcome.dart';
import 'package:ride_journal/domain/repositories/ride_repository.dart';

class PushOutbox {
  final RideRepository repository;

  const PushOutbox(this.repository);

  Future<SyncOutcome> call() => repository.pushOutbox();
}
