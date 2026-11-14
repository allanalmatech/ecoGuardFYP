import 'package:flutter/foundation.dart';

import '../core/net/api_client.dart';
import '../core/storage/local_db.dart';
import '../core/storage/prefs.dart';
import '../domain/models.dart';

/// Who is using the app. Signed out is a normal, fully working state:
/// reporting never requires an account.
class SessionController extends ChangeNotifier {
  SessionController(this._api, this._db, this._prefs) {
    _api.onSessionExpired = () {
      _user = null;
      _db.remove('user');
      notifyListeners();
    };
  }

  final ApiClient _api;
  final LocalDb _db;
  final Prefs _prefs;
  AppUser? _user;

  AppUser? get user => _user;
  bool get signedIn => _user != null;

  /// Tracking codes of reports sent from this phone without an account,
  /// supplied by the reports controller so sign-up can claim them.
  List<String> Function() anonymousCodes = () => const [];

  /// Called after sign-in with the number of earlier reports now attached.
  void Function(AppUser user, int claimed)? onSignedIn;

  /// Called whenever the signed-in person changes (in or out).
  void Function()? onChanged;

  Future<void> restore() async {
    await _api.restore();
    final cached = await _db.getJson('user');
    if (_api.hasSession && cached is Map) {
      _user = AppUser.fromJson(Map<String, dynamic>.from(cached));
      notifyListeners();
    }
  }

  Future<int> signIn(String identifier, String password) =>
      _open('/auth/login', {'identifier': identifier.trim(), 'password': password});

  Future<int> register(String name, String identifier, String password, String language) => _open(
      '/auth/register', {'name': name.trim(), 'identifier': identifier.trim(), 'password': password, 'language': language});

  /// Returns how many earlier reports were attached to the account.
  Future<int> _open(String path, Map<String, dynamic> body) async {
    final data = await _api.post(path, {...body, 'claim_codes': anonymousCodes(), 'device_id': _prefs.deviceId});
    await _api.setTokens(data['access_token'] as String, data['refresh_token'] as String);
    final user = AppUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
    _user = user;
    await _db.putJson('user', user.toJson());
    final claimed = (data['claimed_reports'] as num?)?.toInt() ?? 0;
    notifyListeners();
    onSignedIn?.call(user, claimed);
    onChanged?.call();
    return claimed;
  }

  /// Sends a code to the account's phone (SMS) or e-mail. Returns the masked
  /// destination and, on a development server without an SMS provider, the code.
  Future<({String sentTo, String? devCode})> requestCode() async {
    final data = await _api.post('/auth/verify/request');
    return (sentTo: (data['sent_to'] ?? '') as String, devCode: data['dev_code'] as String?);
  }

  /// Confirms the code. Earlier reports that carry this phone number or
  /// e-mail are then attached to the account. Returns how many.
  Future<int> confirmCode(String code) async {
    final data = await _api.post('/auth/verify/confirm', {'code': code.trim(), 'claim_codes': anonymousCodes(), 'device_id': _prefs.deviceId});
    final user = AppUser.fromJson(Map<String, dynamic>.from(data['user'] as Map));
    _user = user;
    await _db.putJson('user', user.toJson());
    final claimed = (data['claimed_reports'] as num?)?.toInt() ?? 0;
    notifyListeners();
    onSignedIn?.call(user, claimed);
    onChanged?.call();
    return claimed;
  }

  Future<String?> forgotPassword(String identifier) async {
    final data = await _api.post('/auth/password/forgot', {'identifier': identifier.trim()});
    return data['dev_code'] as String?;
  }

  Future<void> resetPassword(String identifier, String code, String newPassword) =>
      _api.post('/auth/password/reset', {'identifier': identifier.trim(), 'code': code.trim(), 'new_password': newPassword});

  Future<void> signOut() async {
    await _api.setTokens(null, null);
    await _db.remove('user');
    await _db.remove('wallet');
    _user = null;
    notifyListeners();
    onChanged?.call();
  }
}
