import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/device/device_profile.dart';
import 'core/i18n/strings.dart';
import 'core/net/api_client.dart';
import 'core/storage/local_db.dart';
import 'core/storage/prefs.dart';
import 'data/content_controller.dart';
import 'data/location_service.dart';
import 'data/push_service.dart';
import 'data/reports_controller.dart';
import 'data/session_controller.dart';
import 'data/settings_controller.dart';
import 'data/sync_service.dart';

/// Everything long-lived, built once in main() and wired together here.
class AppServices {
  AppServices._({required this.api, required this.db, required this.prefs, required this.device, required this.strings,
      required this.settings, required this.session, required this.reports, required this.content, required this.sync});

  final ApiClient api;
  final LocalDb db;
  final Prefs prefs;
  final DeviceProfile device;
  final Strings strings;
  final SettingsController settings;
  final SessionController session;
  final ReportsController reports;
  final ContentController content;
  final SyncService sync;
  final LocationService location = LocationService();
  late final PushService push = PushService(api, prefs);

  static AppServices? _instance;

  static Future<AppServices> create() async {
    final device = await DeviceProfile.detect();
    device.apply();
    final prefs = await Prefs.open();
    final db = await LocalDb.open();
    final api = ApiClient();
    final strings = Strings();
    await strings.load(prefs.language ?? 'en');

    final settings = SettingsController(prefs, strings, device);
    final session = SessionController(api, db, prefs);
    final reports = ReportsController(api, db, prefs);
    final content = ContentController(api, db, prefs, device);
    final sync = SyncService(reports, content, session);

    session.anonymousCodes = () => reports.anonymousCodes;
    session.onSignedIn = (user, claimed) async {
      if (!user.isStaff) await reports.adoptAll(user.id);
      await sync.run();
    };
    session.onChanged = () {
      // Re-link this phone's push token to whoever is signed in now.
      _instance?.push.registerDevice();
    };

    await session.restore();
    await reports.load();
    await content.loadCached();
    return _instance = AppServices._(api: api, db: db, prefs: prefs, device: device, strings: strings, settings: settings,
        session: session, reports: reports, content: content, sync: sync);
  }
}

final servicesProvider = Provider<AppServices>((ref) => throw UnimplementedError('Overridden in main()'));

final settingsProvider = ChangeNotifierProvider<SettingsController>((ref) => ref.watch(servicesProvider).settings);
final sessionProvider = ChangeNotifierProvider<SessionController>((ref) => ref.watch(servicesProvider).session);
final reportsProvider = ChangeNotifierProvider<ReportsController>((ref) => ref.watch(servicesProvider).reports);
final contentProvider = ChangeNotifierProvider<ContentController>((ref) => ref.watch(servicesProvider).content);
final syncProvider = ChangeNotifierProvider<SyncService>((ref) => ref.watch(servicesProvider).sync);
