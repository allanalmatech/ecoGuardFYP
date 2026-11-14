import 'package:flutter/foundation.dart';

import '../core/device/device_profile.dart';
import '../core/geo/buffer.dart';
import '../core/net/api_client.dart';
import '../core/storage/local_db.dart';
import '../core/storage/prefs.dart';
import '../domain/models.dart';

class WalletEntry {
  const WalletEntry(this.delta, this.reason, this.at);

  final int delta;
  final String reason;
  final DateTime at;
}

class Redemption {
  const Redemption(this.rewardTitle, this.status, this.code, this.points);

  final String rewardTitle;
  final String status;
  final String? code;
  final int points;
}

/// Everything the server publishes to the phone: the river boundary, inbox
/// messages, sponsored cards, the reward catalogue and the wallet. All of it
/// is cached, so every screen opens instantly and works offline.
class ContentController extends ChangeNotifier {
  ContentController(this._api, this._db, this._prefs, this._device);

  final ApiClient _api;
  final LocalDb _db;
  final Prefs _prefs;
  final DeviceProfile _device;

  RiverBoundary? boundary;
  List<InboxMessage> messages = [];
  List<SponsoredCard> ads = [];
  List<Reward> rewards = [];
  Map<String, int> pointsRules = const {};
  int balance = 0;
  List<WalletEntry> entries = [];
  List<Redemption> redemptions = [];
  final Set<String> _adsSeen = {};

  int get unread => messages.where((m) => !m.read).length;
  SponsoredCard? adFor(String placement) {
    for (final ad in ads) {
      if (ad.placement == placement) return ad;
    }
    return null;
  }

  Future<void> loadCached() async {
    final boot = await _db.getJson('bootstrap');
    if (boot is Map) _applyBootstrap(Map<String, dynamic>.from(boot));
    final wallet = await _db.getJson('wallet');
    if (wallet is Map) _applyWallet(Map<String, dynamic>.from(wallet));
    final catalogue = await _db.getJson('rewards');
    if (catalogue is List) _applyRewards(catalogue);
    messages = await _db.messages(limit: _device.inboxLimit);
    notifyListeners();
  }

  void _applyBootstrap(Map<String, dynamic> j) {
    final b = j['boundary'];
    boundary = b is Map ? RiverBoundary.fromJson(Map<String, dynamic>.from(b)) : null;
    ads = [for (final a in (j['ads'] as List? ?? const [])) SponsoredCard.fromJson(Map<String, dynamic>.from(a as Map))];
    pointsRules = {
      for (final e in ((j['points_rules'] as Map?) ?? const {}).entries) e.key as String: (e.value as num).toInt(),
    };
  }

  void _applyWallet(Map<String, dynamic> j) {
    balance = (j['balance'] as num?)?.toInt() ?? 0;
    entries = [
      for (final e in (j['entries'] as List? ?? const []))
        WalletEntry((e['delta'] as num).toInt(), e['reason'] as String, DateTime.parse(e['at'] as String).toLocal()),
    ];
    redemptions = [
      for (final r in (j['redemptions'] as List? ?? const []))
        Redemption((r['reward_title'] ?? '') as String, r['status'] as String, r['code'] as String?, (r['points'] as num).toInt()),
    ];
  }

  void _applyRewards(List<dynamic> list) {
    rewards = [for (final r in list) Reward.fromJson(Map<String, dynamic>.from(r as Map))];
  }

  /// One small request refreshes boundary, adverts and inbox. When nothing has
  /// changed the server answers "304" and almost no data is used.
  Future<void> refresh({required bool signedInReporter}) async {
    try {
      final cursor = _prefs.messagesCursor;
      final result = await _api.getIfChanged('/bootstrap',
          etag: _prefs.bootstrapEtag, query: cursor == null ? null : {'since': cursor});
      if (result != null) {
        final data = Map<String, dynamic>.from(result.data as Map);
        _applyBootstrap(data);
        final incoming = [
          for (final m in (data['messages'] as List? ?? const [])) InboxMessage.fromJson(Map<String, dynamic>.from(m as Map)),
        ];
        if (incoming.isNotEmpty) {
          await _db.addMessages(incoming);
          await _db.trimMessages(_device.inboxLimit);
          messages = await _db.messages(limit: _device.inboxLimit);
        }
        _prefs.messagesCursor = (data['server_time'] as String?) ?? cursor;
        _prefs.bootstrapEtag = result.etag;
        data.remove('messages');
        await _db.putJson('bootstrap', data);
      }
      final catalogue = await _api.get('/rewards');
      _applyRewards(catalogue['rewards'] as List);
      await _db.putJson('rewards', catalogue['rewards']);
      if (signedInReporter) await refreshWallet();
      notifyListeners();
    } on ApiFailure {
      // Offline: the cached copy stays on screen.
    }
  }

  Future<void> refreshWallet() async {
    final data = Map<String, dynamic>.from(await _api.get('/wallet') as Map);
    _applyWallet(data);
    await _db.putJson('wallet', data);
    notifyListeners();
  }

  /// Throws [ApiFailure] with a message for the user when it cannot be done.
  Future<void> redeem(Reward reward) async {
    await _api.post('/rewards/${reward.id}/redeem');
    await refreshWallet();
  }

  Future<void> markInboxRead() async {
    if (unread == 0) return;
    await _db.markAllRead();
    messages = await _db.messages(limit: _device.inboxLimit);
    notifyListeners();
  }

  void clearWallet() {
    balance = 0;
    entries = [];
    redemptions = [];
    notifyListeners();
  }

  /// Counts a sponsored card as seen once per app session; failures are ignored.
  void adSeen(SponsoredCard ad) {
    if (_adsSeen.add(ad.id)) _adEvent(ad, 'impression');
  }

  void adTapped(SponsoredCard ad) => _adEvent(ad, 'click');

  Future<void> _adEvent(SponsoredCard ad, String type) async {
    try {
      await _api.post('/ads/${ad.id}/event', {'type': type});
    } catch (_) {}
  }
}
