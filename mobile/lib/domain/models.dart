import 'dart:convert';

/// Where a report is on its way from this phone to the officers.
/// The UI never says "sent" unless the server has confirmed it.
enum SyncState { queued, sending, sent, failed }

class TimelineEntry {
  const TimelineEntry(this.type, this.note, this.at);

  final String type;
  final String note;
  final DateTime at;

  factory TimelineEntry.fromJson(Map<String, dynamic> j) =>
      TimelineEntry(j['type'] as String, (j['note'] ?? '') as String, DateTime.parse(j['at'] as String).toLocal());

  Map<String, dynamic> toJson() => {'type': type, 'note': note, 'at': at.toUtc().toIso8601String()};
}

/// A report as stored on the phone. It exists locally first; the server copy
/// is merged in by [mergeServer] whenever the phone hears back.
class LocalReport {
  LocalReport({
    required this.id,
    required this.lat,
    required this.lng,
    required this.capturedAt,
    required this.photoPath,
    this.accuracyM,
    this.photoSha,
    this.voicePath,
    this.category,
    this.description = '',
    this.contactPhone,
    this.contactEmail,
    this.ownerId,
    this.trackingCode,
    this.status = 'saved',
    this.syncState = SyncState.queued,
    this.inBuffer,
    this.bufferDistanceM,
    this.aiCategory,
    this.aiConfidence,
    this.points = 0,
    this.timeline = const [],
    this.attempts = 0,
    this.lastError,
  });

  final String id;
  final double lat;
  final double lng;
  final double? accuracyM;
  final DateTime capturedAt;
  final String photoPath;
  final String? photoSha;
  final String? voicePath;
  String? category;
  String description;
  String? contactPhone;
  String? contactEmail;
  String? ownerId;
  String? trackingCode;
  String status;
  SyncState syncState;
  bool? inBuffer;
  double? bufferDistanceM;
  String? aiCategory;
  double? aiConfidence;
  int points;
  List<TimelineEntry> timeline;
  int attempts;
  String? lastError;

  bool get isOpen => status != 'resolved' && status != 'rejected';

  /// JSON sent to POST /reports alongside the photo.
  Map<String, dynamic> toPayload(String deviceId) => {
        'id': id,
        'lat': lat,
        'lng': lng,
        'accuracy_m': accuracyM,
        'captured_at': capturedAt.toUtc().toIso8601String(),
        'category': category,
        'description': description,
        'contact_phone': contactPhone,
        'contact_email': contactEmail,
        'device_id': deviceId,
        'photo_sha256': photoSha,
      };

  void mergeServer(Map<String, dynamic> j) {
    trackingCode = j['tracking_code'] as String? ?? trackingCode;
    status = j['status'] as String? ?? status;
    category = j['category'] as String? ?? category;
    inBuffer = j['in_buffer'] as bool? ?? inBuffer;
    aiCategory = j['ai_category'] as String?;
    aiConfidence = (j['ai_confidence'] as num?)?.toDouble();
    points = (j['points'] as num?)?.toInt() ?? points;
    final events = j['timeline'] as List?;
    if (events != null) {
      timeline = [for (final e in events) TimelineEntry.fromJson(Map<String, dynamic>.from(e as Map))];
    }
  }

  Map<String, Object?> toRow() => {
        'id': id,
        'lat': lat,
        'lng': lng,
        'accuracy_m': accuracyM,
        'captured_at': capturedAt.toUtc().toIso8601String(),
        'photo_path': photoPath,
        'photo_sha': photoSha,
        'voice_path': voicePath,
        'category': category,
        'description': description,
        'contact_phone': contactPhone,
        'contact_email': contactEmail,
        'owner_id': ownerId,
        'tracking_code': trackingCode,
        'status': status,
        'sync_state': syncState.name,
        'in_buffer': inBuffer == null ? null : (inBuffer! ? 1 : 0),
        'buffer_distance_m': bufferDistanceM,
        'ai_category': aiCategory,
        'ai_confidence': aiConfidence,
        'points': points,
        'timeline': jsonEncode([for (final e in timeline) e.toJson()]),
        'attempts': attempts,
        'last_error': lastError,
      };

  factory LocalReport.fromRow(Map<String, Object?> r) => LocalReport(
        id: r['id'] as String,
        lat: (r['lat'] as num).toDouble(),
        lng: (r['lng'] as num).toDouble(),
        accuracyM: (r['accuracy_m'] as num?)?.toDouble(),
        capturedAt: DateTime.parse(r['captured_at'] as String).toLocal(),
        photoPath: r['photo_path'] as String,
        photoSha: r['photo_sha'] as String?,
        voicePath: r['voice_path'] as String?,
        category: r['category'] as String?,
        description: (r['description'] as String?) ?? '',
        contactPhone: r['contact_phone'] as String?,
        contactEmail: r['contact_email'] as String?,
        ownerId: r['owner_id'] as String?,
        trackingCode: r['tracking_code'] as String?,
        status: (r['status'] as String?) ?? 'saved',
        syncState: SyncState.values.firstWhere((s) => s.name == r['sync_state'], orElse: () => SyncState.queued),
        inBuffer: r['in_buffer'] == null ? null : r['in_buffer'] == 1,
        bufferDistanceM: (r['buffer_distance_m'] as num?)?.toDouble(),
        aiCategory: r['ai_category'] as String?,
        aiConfidence: (r['ai_confidence'] as num?)?.toDouble(),
        points: (r['points'] as num?)?.toInt() ?? 0,
        timeline: [
          for (final e in (jsonDecode((r['timeline'] as String?) ?? '[]') as List))
            TimelineEntry.fromJson(Map<String, dynamic>.from(e as Map)),
        ],
        attempts: (r['attempts'] as num?)?.toInt() ?? 0,
        lastError: r['last_error'] as String?,
      );
}

class InboxMessage {
  const InboxMessage({required this.id, required this.kind, required this.title, required this.body, required this.at, this.reportId, this.read = false});

  final String id;
  final String kind; // news | alert | update | case
  final String title;
  final String body;
  final DateTime at;
  final String? reportId;
  final bool read;

  factory InboxMessage.fromJson(Map<String, dynamic> j) => InboxMessage(
        id: j['id'] as String,
        kind: (j['kind'] ?? 'news') as String,
        title: j['title'] as String,
        body: j['body'] as String,
        at: DateTime.parse(j['at'] as String).toLocal(),
        reportId: j['report_id'] as String?,
      );

  factory InboxMessage.fromRow(Map<String, Object?> r) => InboxMessage(
        id: r['id'] as String,
        kind: r['kind'] as String,
        title: r['title'] as String,
        body: r['body'] as String,
        at: DateTime.parse(r['at'] as String).toLocal(),
        reportId: r['report_id'] as String?,
        read: r['read'] == 1,
      );

  Map<String, Object?> toRow() => {
        'id': id,
        'kind': kind,
        'title': title,
        'body': body,
        'at': at.toUtc().toIso8601String(),
        'report_id': reportId,
        'read': read ? 1 : 0,
      };
}

class AppUser {
  const AppUser({required this.id, required this.name, required this.role, required this.roleLabel, required this.permissions, this.email, this.phone, this.contactVerified = false});

  final String id;
  final String name;
  final String role;
  final String roleLabel;
  final List<String> permissions;
  final String? email;
  final String? phone;

  /// True once a code sent to the phone or e-mail was confirmed.
  final bool contactVerified;

  bool get isStaff => role != 'reporter';
  bool can(String permission) => permissions.contains(permission);

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: j['id'] as String,
        name: j['name'] as String,
        role: j['role'] as String,
        roleLabel: (j['role_label'] ?? j['role']) as String,
        permissions: [for (final p in (j['permissions'] as List? ?? const [])) p as String],
        email: j['email'] as String?,
        phone: j['phone'] as String?,
        contactVerified: j['contact_verified'] == true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'role': role,
        'role_label': roleLabel,
        'permissions': permissions,
        'email': email,
        'phone': phone,
        'contact_verified': contactVerified,
      };
}

class Reward {
  const Reward({required this.id, required this.title, required this.description, required this.kind, required this.partner, required this.cost, required this.stock});

  final String id;
  final String title;
  final String description;
  final String kind; // voucher | green_tech
  final String partner;
  final int cost;
  final int stock;

  factory Reward.fromJson(Map<String, dynamic> j) => Reward(
        id: j['id'] as String,
        title: j['title'] as String,
        description: (j['description'] ?? '') as String,
        kind: j['kind'] as String,
        partner: (j['partner'] ?? '') as String,
        cost: (j['cost_points'] as num).toInt(),
        stock: (j['stock'] as num).toInt(),
      );
}

class SponsoredCard {
  const SponsoredCard({required this.id, required this.sponsor, required this.title, required this.body, required this.ctaLabel, required this.ctaUrl, required this.placement});

  final String id;
  final String sponsor;
  final String title;
  final String body;
  final String ctaLabel;
  final String ctaUrl;
  final String placement; // home | wallet | inbox

  factory SponsoredCard.fromJson(Map<String, dynamic> j) => SponsoredCard(
        id: j['id'] as String,
        sponsor: j['sponsor'] as String,
        title: j['title'] as String,
        body: (j['body'] ?? '') as String,
        ctaLabel: (j['cta_label'] ?? '') as String,
        ctaUrl: (j['cta_url'] ?? '') as String,
        placement: (j['placement'] ?? 'home') as String,
      );
}
