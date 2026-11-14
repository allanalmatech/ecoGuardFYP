import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../core/config.dart';
import '../core/net/api_client.dart';
import '../core/storage/prefs.dart';

/// Device push notifications through Firebase Cloud Messaging.
///
/// Push is an accelerator, not the delivery channel: every notice also sits in
/// the server inbox and is fetched on sync. So when Firebase is not configured,
/// blocked, or the person declines notifications, nothing is lost; it only
/// arrives a little later.
///
/// While the app is closed or in the background, Android shows the notification
/// itself. While the app is open, [onMessage] runs so the inbox refreshes at once.
class PushService {
  PushService(this._api, this._prefs);

  final ApiClient _api;
  final Prefs _prefs;
  bool _ready = false;

  Future<void> start({required VoidCallback onMessage}) async {
    if (!AppConfig.pushConfigured) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: AppConfig.firebaseApiKey,
          appId: AppConfig.firebaseAppId,
          messagingSenderId: AppConfig.firebaseSenderId,
          projectId: AppConfig.firebaseProjectId,
        ),
      );
      final messaging = FirebaseMessaging.instance;
      // Android 13+ asks the person; older versions grant it silently.
      await messaging.requestPermission();
      _ready = true;
      messaging.onTokenRefresh.listen(_register);
      FirebaseMessaging.onMessage.listen((_) => onMessage());
      FirebaseMessaging.onMessageOpenedApp.listen((_) => onMessage());
      await registerDevice();
    } catch (error) {
      debugPrint('Push is off: $error');
    }
  }

  /// Tells the server which account this phone belongs to. Called at start
  /// and again after signing in or out, so officers and residents each get
  /// only their own notices.
  Future<void> registerDevice() async {
    if (!_ready) return;
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _register(token);
    } catch (_) {
      // Offline or Play services missing: try again next start.
    }
  }

  Future<void> _register(String token) async {
    try {
      await _api.post('/devices', {'token': token, 'device_id': _prefs.deviceId, 'platform': defaultTargetPlatform.name});
    } catch (_) {}
  }
}
