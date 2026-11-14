import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

/// Small on-device settings. Anything larger lives in [LocalDb].
class Prefs {
  Prefs(this._p);

  final SharedPreferences _p;

  static Future<Prefs> open() async => Prefs(await SharedPreferences.getInstance());

  String? get language => _p.getString('language');
  set language(String? v) => v == null ? _p.remove('language') : _p.setString('language', v);

  bool get tutorialSeen => _p.getBool('tutorial_seen') ?? false;
  set tutorialSeen(bool v) => _p.setBool('tutorial_seen', v);

  bool get reduceMotion => _p.getBool('reduce_motion') ?? false;
  set reduceMotion(bool v) => _p.setBool('reduce_motion', v);

  bool get highContrast => _p.getBool('high_contrast') ?? false;
  set highContrast(bool v) => _p.setBool('high_contrast', v);

  bool get largeText => _p.getBool('large_text') ?? false;
  set largeText(bool v) => _p.setBool('large_text', v);

  bool get vibrate => _p.getBool('vibrate') ?? true;
  set vibrate(bool v) => _p.setBool('vibrate', v);

  String? get bootstrapEtag => _p.getString('bootstrap_etag');
  set bootstrapEtag(String? v) => v == null ? _p.remove('bootstrap_etag') : _p.setString('bootstrap_etag', v);

  String? get messagesCursor => _p.getString('messages_cursor');
  set messagesCursor(String? v) => v == null ? _p.remove('messages_cursor') : _p.setString('messages_cursor', v);

  /// A random id for this install. It is not tied to the person or the
  /// handset; it only lets the phone prove which anonymous reports it sent.
  String get deviceId {
    var id = _p.getString('device_id');
    if (id == null) {
      id = const Uuid().v4();
      _p.setString('device_id', id);
    }
    return id;
  }
}
