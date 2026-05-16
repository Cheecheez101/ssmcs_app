import 'package:sqflite/sqflite.dart';

class DeadLetterEntry {
  DeadLetterEntry({
    this.id,
    required this.clientRecordId,
    required this.idempotencyKey,
    required this.shopId,
    required this.payloadJson,
    required this.errorReason,
    required this.retryCount,
    required this.createdAtUtc,
    required this.lastAttemptedAtUtc,
  });

  final int? id;
  final String clientRecordId;
  final String idempotencyKey;
  final String shopId;
  final String payloadJson;
  final String errorReason;
  final int retryCount;
  final String createdAtUtc;
  final String lastAttemptedAtUtc;

  Map<String, Object?> toMap() {
    return <String, Object?>{
      if (id != null) 'id': id,
      'client_record_id': clientRecordId,
      'idempotency_key': idempotencyKey,
      'shop_id': shopId,
      'payload_json': payloadJson,
      'error_reason': errorReason,
      'retry_count': retryCount,
      'created_at': createdAtUtc,
      'last_attempted_at': lastAttemptedAtUtc,
    };
  }
}

abstract class DeadLetterStore {
  Future<void> insert(DeadLetterEntry entry);
  Future<int> count();
  Future<List<DeadLetterEntry>> fetchAll({int limit = 50});
  Future<void> delete(int id);
}

class SqfliteDeadLetterStore implements DeadLetterStore {
  SqfliteDeadLetterStore(this._db);

  final Database _db;

  static const String table = 'dead_letter';

  static Future<void> createTable(DatabaseExecutor executor) async {
    await executor.execute('''
      CREATE TABLE IF NOT EXISTS $table (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        client_record_id TEXT NOT NULL UNIQUE,
        idempotency_key TEXT NOT NULL,
        shop_id TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        error_reason TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0,
        created_at TEXT NOT NULL,
        last_attempted_at TEXT NOT NULL
      )
    ''');
  }

  @override
  Future<void> insert(DeadLetterEntry entry) async {
    await _db.insert(
      table,
      entry.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<int> count() async {
    final result = Sqflite.firstIntValue(
      await _db.rawQuery('SELECT COUNT(*) FROM $table'),
    );
    return result ?? 0;
  }

  @override
  Future<List<DeadLetterEntry>> fetchAll({int limit = 50}) async {
    final maps = await _db.query(
      table,
      orderBy: 'last_attempted_at DESC',
      limit: limit,
    );
    return maps
        .map(
          (map) => DeadLetterEntry(
            id: map['id'] as int?,
            clientRecordId: map['client_record_id'] as String,
            idempotencyKey: map['idempotency_key'] as String? ?? map['client_record_id'] as String,
            shopId: map['shop_id'] as String? ?? '',
            payloadJson: map['payload_json'] as String,
            errorReason: map['error_reason'] as String,
            retryCount: map['retry_count'] as int? ?? 0,
            createdAtUtc: map['created_at'] as String,
            lastAttemptedAtUtc: map['last_attempted_at'] as String,
          ),
        )
        .toList();
  }

  @override
  Future<void> delete(int id) async {
    await _db.delete(table, where: 'id = ?', whereArgs: [id]);
  }
}
