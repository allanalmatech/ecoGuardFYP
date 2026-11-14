import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import 'content_controller.dart';
import 'reports_controller.dart';
import 'session_controller.dart';

/// Decides when to talk to the server: at start-up, whenever a connection
/// comes back, after a report is saved, and when the user pulls to refresh.
/// Everything it triggers is safe to repeat.
class SyncService extends ChangeNotifier {
  SyncService(this._reports, this._content, this._session);

  final ReportsController _reports;
  final ContentController _content;
  final SessionController _session;
  StreamSubscription<List<ConnectivityResult>>? _watch;
  bool _online = true;
  bool _running = false;

  bool get online => _online;
  bool get running => _running;

  Future<void> start() async {
    final connectivity = Connectivity();
    _online = _hasNetwork(await connectivity.checkConnectivity());
    _watch = connectivity.onConnectivityChanged.listen((results) {
      final now = _hasNetwork(results);
      final cameBack = now && !_online;
      _online = now;
      notifyListeners();
      if (cameBack) run();
    });
    unawaited(run());
  }

  static bool _hasNetwork(List<ConnectivityResult> results) => results.any((r) => r != ConnectivityResult.none);

  Future<void> run({bool includeFailed = false}) async {
    if (_running || !_online) return;
    _running = true;
    notifyListeners();
    try {
      await _reports.pushQueue(includeFailed: includeFailed);
      await _reports.pullStatuses();
      final user = _session.user;
      await _content.refresh(signedInReporter: user != null && !user.isStaff);
    } finally {
      _running = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _watch?.cancel();
    super.dispose();
  }
}
