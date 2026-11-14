import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../core/net/api_client.dart';
import '../core/storage/local_db.dart';
import '../core/storage/prefs.dart';
import 'reports_controller.dart';

const _uploadTask = 'ecoguard.upload';
const _sweepTask = 'ecoguard.sweep';

/// Runs in a separate background isolate started by Android, with the app
/// closed. It opens the local database, uploads whatever is queued and exits.
/// Uploads are idempotent, so it does not matter if the open app is sending
/// the same report at the same moment.
@pragma('vm:entry-point')
void backgroundDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      final api = ApiClient();
      await api.restore();
      final reports = ReportsController(api, await LocalDb.open(), await Prefs.open());
      await reports.load();
      await reports.pushQueue();
      // Anything still waiting means there was no connection after all:
      // returning false asks Android to try again later with back-off.
      return reports.waitingToSend == 0;
    } catch (_) {
      return false;
    }
  });
}

/// Schedules uploads with Android's WorkManager, which survives the app being
/// closed and the phone restarting, and waits for a connection by itself.
class BackgroundSync {
  static bool _ready = false;

  static Future<void> init() async {
    try {
      await Workmanager().initialize(backgroundDispatcher);
      _ready = true;
      // A safety net a few times a day for anything a one-off job missed.
      await Workmanager().registerPeriodicTask(
        _sweepTask,
        _sweepTask,
        frequency: const Duration(hours: 6),
        constraints: Constraints(networkType: NetworkType.connected),
      );
    } catch (error) {
      debugPrint('Background upload is off: $error');
    }
  }

  /// Call after a report is saved. The job starts as soon as the phone has a
  /// connection, even if the app has been closed in the meantime.
  static Future<void> uploadWhenConnected() async {
    if (!_ready) return;
    try {
      await Workmanager().registerOneOffTask(
        _uploadTask,
        _uploadTask,
        constraints: Constraints(networkType: NetworkType.connected),
        existingWorkPolicy: ExistingWorkPolicy.replace,
        backoffPolicy: BackoffPolicy.exponential,
        backoffPolicyDelay: const Duration(minutes: 1),
      );
    } catch (_) {
      // The foreground sync still covers it.
    }
  }
}
