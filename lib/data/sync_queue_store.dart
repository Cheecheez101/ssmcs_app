import 'dart:convert';

import 'package:sqflite/sqflite.dart';

class SyncQueueEntry {
  SyncQueueEntry({
    required this.id,
    required this.operation,
    required this.payloadJson,
    required this.createdAtUtc,
    this.retryCount = 0,
    this.lastError,
  });

  final int? id;
  final String operation;
  final String payloadJson;
  final String createdAtUtc;
  final int retryCount;
  final String? lastError;

  Map<String, Object?> toMap() => <String, Object?>{
        'operation': operation,
        'payload_json': payloadJson,
        'created_at_utc': createdAtUtc,
        'retry_count': retryCount,
        'last_error': lastError,
      };

  Map<String, dynamic> payloadAsJson() => jsonDecode(payloadJson) as Map<String, dynamic>;
}

abstract class SyncQueueStore {
  Future<void> enqueue({
    required String operation,
    required Map<String, dynamic> payload,
  });

  Future<List<SyncQueueEntry>> fetchPending({int limit = 25});

  Future<void> delete(int id);

  Future<void> incrementRetry(int id, {String? error});
}

class SqfliteSyncQueueStore implements SyncQueueStore {
  SqfliteSyncQueueStore(this._db);

  final Database _db;

  static const String table = 'sync_queue';

  static Future<void> createTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $table (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        operation TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        created_at_utc TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT
      )
    ''');
  }

  @override
  Future<void> enqueue({
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    await _db.insert(
      table,
      <String, Object?>{
        'operation': operation,
        'payload_json': jsonEncode(payload),
        'created_at_utc': DateTime.now().toUtc().toIso8601String(),
        'retry_count': 0,
        'last_error': null,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<SyncQueueEntry>> fetchPending({int limit = 25}) async {
    final rows = await _db.query(
      table,
      orderBy: 'retry_count ASC, id ASC',
      limit: limit,
    );
    return rows
        .map(
          (row) => SyncQueueEntry(
            id: row['id'] as int?,
            operation: row['operation'] as String,
            payloadJson: row['payload_json'] as String,
            createdAtUtc: row['created_at_utc'] as String,
            retryCount: row['retry_count'] as int? ?? 0,
            lastError: row['last_error'] as String?,
          ),
        )
        .toList(growable: false);
  }

  @override
  Future<void> delete(int id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: [id]);
  }

  @override
  Future<void> incrementRetry(int id, {String? error}) async {
    await _db.rawUpdate(
      'UPDATE $table SET retry_count = retry_count + 1, last_error = ? WHERE id = ?',
      [error, id],
    );
  }
}
