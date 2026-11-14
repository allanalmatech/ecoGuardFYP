import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../core/geo/buffer.dart';
import '../core/net/api_client.dart';
import '../core/storage/local_db.dart';
import '../core/storage/prefs.dart';
import '../domain/models.dart';

/// What the reporter has gathered before pressing send.
class ReportDraft {
  ReportDraft({required this.photoPath, required this.capturedAt});

  final String photoPath;
  final DateTime capturedAt;
  double? lat;
  double? lng;
  double? accuracyM;
  String? category;
  String description = '';
  String? voicePath;
  String? contactPhone;
  String? contactEmail;

  bool get hasLocation => lat != null && lng != null;
}

/// The outbox. A report is written to the phone first and uploaded when a
/// connection exists, the way a chat app queues messages. Uploads are
/// idempotent (the id is made here), so retrying can never duplicate a case.
class ReportsController extends ChangeNotifier {
  ReportsController(this._api, this._db, this._prefs);

  final ApiClient _api;
  final LocalDb _db;
  final Prefs _prefs;
  List<LocalReport> _reports = [];
  bool _pushing = false;

  List<LocalReport> get reports => _reports;
  int get waiting => _reports.where((r) => r.syncState != SyncState.sent).length;

  /// Reports that will upload by themselves once there is a connection
  /// (failed ones need the person to look at them, so they are not counted).
  int get waitingToSend => _reports.where((r) => r.syncState == SyncState.queued || r.syncState == SyncState.sending).length;
  List<String> get anonymousCodes =>
      [for (final r in _reports) if (r.ownerId == null && r.trackingCode != null) r.trackingCode!];

  LocalReport? byId(String id) {
    for (final r in _reports) {
      if (r.id == id) return r;
    }
    return null;
  }

  Future<void> load() async {
    _reports = await _db.reports();
    // An upload interrupted by the app closing goes back in the queue.
    for (final r in _reports.where((r) => r.syncState == SyncState.sending)) {
      r.syncState = SyncState.queued;
      await _db.saveReport(r);
    }
    notifyListeners();
  }

  /// Moves the photo into app storage, fingerprints it and queues the report.
  Future<LocalReport> submit(ReportDraft draft, {RiverBoundary? boundary, String? ownerId}) async {
    final id = const Uuid().v4();
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'evidence'));
    await dir.create(recursive: true);
    final photo = await File(draft.photoPath).copy(p.join(dir.path, '$id.jpg'));
    // The fingerprint is taken before anything else touches the file. The server
    // compares it on arrival: a match shows the photo was not altered in between.
    final sha = sha256.convert(await photo.readAsBytes()).toString();
    String? voicePath;
    if (draft.voicePath != null && await File(draft.voicePath!).exists()) {
      voicePath = (await File(draft.voicePath!).copy(p.join(dir.path, '$id.m4a'))).path;
    }
    final check = boundary?.check(draft.lat!, draft.lng!);
    final report = LocalReport(
      id: id,
      lat: draft.lat!,
      lng: draft.lng!,
      accuracyM: draft.accuracyM,
      capturedAt: draft.capturedAt,
      photoPath: photo.path,
      photoSha: sha,
      voicePath: voicePath,
      category: draft.category,
      description: draft.description.trim(),
      contactPhone: draft.contactPhone,
      contactEmail: draft.contactEmail,
      ownerId: ownerId,
      inBuffer: check?.inside,
      bufferDistanceM: check?.distanceM,
      timeline: [TimelineEntry('saved', '', DateTime.now())],
    );
    await _db.saveReport(report);
    _reports = [report, ..._reports];
    notifyListeners();
    return report;
  }

  /// Uploads everything waiting. Safe to call at any time and from anywhere.
  Future<void> pushQueue({bool includeFailed = false}) async {
    if (_pushing) return;
    _pushing = true;
    try {
      final pending = _reports.where((r) =>
          r.syncState == SyncState.queued || (includeFailed && r.syncState == SyncState.failed)).toList().reversed;
      for (final report in pending) {
        final keepGoing = await _upload(report);
        if (!keepGoing) break; // offline: stop and wait for the next trigger
      }
    } finally {
      _pushing = false;
    }
  }

  Future<bool> _upload(LocalReport report) async {
    report
      ..syncState = SyncState.sending
      ..attempts += 1
      ..lastError = null;
    notifyListeners();
    try {
      final data = await _api.postForm('/reports', () async {
        final form = FormData.fromMap({
          'payload': jsonEncode(report.toPayload(_prefs.deviceId)),
          'photo': await MultipartFile.fromFile(report.photoPath, filename: 'photo.jpg', contentType: DioMediaType('image', 'jpeg')),
        });
        if (report.voicePath != null && await File(report.voicePath!).exists()) {
          form.files.add(MapEntry('voice',
              await MultipartFile.fromFile(report.voicePath!, filename: 'voice.m4a', contentType: DioMediaType('audio', 'mp4'))));
        }
        return form;
      });
      report
        ..mergeServer(Map<String, dynamic>.from(data['report'] as Map))
        ..syncState = SyncState.sent;
      await _db.saveReport(report);
      notifyListeners();
      return true;
    } on ApiFailure catch (failure) {
      // Offline is not an error: the report simply stays queued.
      report.syncState = failure.offline ? SyncState.queued : SyncState.failed;
      report.lastError = failure.offline ? null : failure.message;
      await _db.saveReport(report);
      notifyListeners();
      return !failure.offline;
    } catch (_) {
      report
        ..syncState = SyncState.failed
        ..lastError = 'error_generic';
      await _db.saveReport(report);
      notifyListeners();
      return true;
    }
  }

  /// Asks the server how the phone's open reports are doing, in one request.
  Future<void> pullStatuses() async {
    final open = [for (final r in _reports) if (r.trackingCode != null && r.isOpen) r];
    if (open.isEmpty) return;
    try {
      final data = await _api.post('/reports/track', {'codes': [for (final r in open.take(100)) r.trackingCode]});
      final byCode = {for (final j in data['reports'] as List) (j as Map)['tracking_code']: Map<String, dynamic>.from(j)};
      var changed = false;
      for (final report in open) {
        final fresh = byCode[report.trackingCode];
        if (fresh == null) continue;
        final before = '${report.status}|${report.points}|${report.timeline.length}|${report.aiConfidence}';
        report.mergeServer(fresh);
        if (before != '${report.status}|${report.points}|${report.timeline.length}|${report.aiConfidence}') {
          await _db.saveReport(report);
          changed = true;
        }
      }
      if (changed) notifyListeners();
    } on ApiFailure {
      // Stay with what the phone already knows.
    }
  }

  /// After sign-in the server attaches earlier reports to the account;
  /// reflect that locally so they show as "mine".
  Future<void> adoptAll(String userId) async {
    for (final r in _reports.where((r) => r.ownerId == null)) {
      r.ownerId = userId;
      await _db.saveReport(r);
    }
    notifyListeners();
  }

  Future<void> retry(LocalReport report) async {
    report.syncState = SyncState.queued;
    await pushQueue();
  }
}
