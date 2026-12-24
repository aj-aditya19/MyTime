import '../cloud/cloud_service.dart';
import '../data/repository.dart';
import 'database.dart';
import 'device.dart';
import 'sync_service.dart';
import 'tracker.dart';

/// Everything the UI needs, created once in main().
class Services {
  Services({
    required this.db,
    required this.cloud,
    required this.device,
    required this.sync,
    required this.repo,
    this.tracker, // Windows only
  });
  final UsageDb db;
  final CloudService cloud;
  final DeviceInfo device;
  final SyncService sync;
  final UsageRepository repo;
  final Tracker? tracker;
}
