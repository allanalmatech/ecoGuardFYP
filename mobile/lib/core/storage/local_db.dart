import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../../domain/models.dart';

/// The phone's own copy of everything the user needs while offline:
/// their reports (the outbox), the inbox, and small cached documents.
class LocalDb {
  LocalDb._(this._db);

  final Database _db;

  static Future<LocalDb> open() async {
    final path = p.join(await getDatabasesPath(), 'ecoguard.db');
    final db = await openDatabase(
      path,
      version: 1,
      onCreate: (db, _) async {
        await db.execute('''
          CREATE TABLE reports (
            id TEXT PRIMARY KEY, lat REAL NOT NULL, lng REAL NOT NULL, accuracy_m REAL,
            captured_at TEXT NOT NULL, photo_path TEXT NOT NULL, photo_sha TEXT, voice_path TEXT,
            category TEXT, description TEXT, contact_phone TEXT, contact_email TEXT, owner_id TEXT,
            tracking_code TEXT, status TEXT, sync_state TEXT, in_buffer INTEGER, buffer_distance_m REAL,
            ai_category TEXT, ai_confidence REAL, points INTEGER DEFAULT 0, timeline TEXT,
            attempts INTEGER DEFAULT 0, last_error TEXT
          )''');
        await db.execute('''
          CREATE TABLE messages (
            id TEXT PRIMARY KEY, kind TEXT, title TEXT, body TEXT, at TEXT, report_id TEXT, read INTEGER DEFAULT 0
          )''');
        await db.execute('CREATE TABLE kv (key TEXT PRIMARY KEY, value TEXT)');
        await db.execute('CREATE INDEX idx_reports_sync ON reports (sync_state)');
        await db.execute('CREATE INDEX idx_messages_at ON messages (at)');
      },
    );
    return LocalDb._(db);
  }

  // ---- reports ----

  Future<void> saveReport(LocalReport report) =>
      _db.insert('reports', report.toRow(), conflictAlgorithm: ConflictAlgorithm.replace);

  Future<List<LocalReport>> reports() async {
    final rows = await _db.query('reports', orderBy: 'captured_at DESC');
    return rows.map(LocalReport.fromRow).toList();
  }

  // ---- inbox ----

  /// Adds new messages without disturbing the read flag of ones already here.
  Future<int> addMessages(List<InboxMessage> items) async {
    var added = 0;
    final batch = _db.batch();
    for (final m in items) {
      batch.insert('messages', m.toRow(), conflictAlgorithm: ConflictAlgorithm.ignore);
    }
    for (final result in await batch.commit()) {
      if (result is int && result > 0) added++;
    }
    return added;
  }

  Future<List<InboxMessage>> messages({int limit = 100}) async {
    final rows = await _db.query('messages', orderBy: 'at DESC', limit: limit);
    return rows.map(InboxMessage.fromRow).toList();
  }

  Future<void> markAllRead() => _db.update('messages', {'read': 1}, where: 'read = 0');

  /// Keeps the newest [keep] messages; older ones are dropped to save space.
  Future<void> trimMessages(int keep) => _db.execute(
      'DELETE FROM messages WHERE id NOT IN (SELECT id FROM messages ORDER BY at DESC LIMIT ?)', [keep]);

  // ---- cached documents ----

  Future<void> putJson(String key, Object? value) =>
      _db.insert('kv', {'key': key, 'value': jsonEncode(value)}, conflictAlgorithm: ConflictAlgorithm.replace);

  Future<dynamic> getJson(String key) async {
    final rows = await _db.query('kv', where: 'key = ?', whereArgs: [key], limit: 1);
    if (rows.isEmpty) return null;
    return jsonDecode(rows.first['value'] as String);
  }

  Future<void> remove(String key) => _db.delete('kv', where: 'key = ?', whereArgs: [key]);
}
