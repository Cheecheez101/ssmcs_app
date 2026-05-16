import 'package:sqflite/sqflite.dart';
import 'sync_service.dart';

class PendingSyncSale {
  PendingSyncSale({
    required this.clientRecordId,
    required this.idempotencyKey,
    required this.shopId,
    required this.payloadJson,
    this.retryCount = 0,
  });

  final String clientRecordId;
  final String idempotencyKey;
  final String shopId;
  final String payloadJson;
  final int retryCount;

  Map<String, dynamic> toMap() => {
        'client_record_id': clientRecordId,
        'idempotency_key': idempotencyKey,
        'shop_id': shopId,
        'payload_json': payloadJson,
        'retry_count': retryCount,
      };

  factory PendingSyncSale.fromMap(Map<String, dynamic> map) => PendingSyncSale(
        clientRecordId: map['client_record_id'] as String,
        idempotencyKey: map['idempotency_key'] as String,
        shopId: map['shop_id'] as String,
        payloadJson: map['payload_json'] as String,
        retryCount: (map['retry_count'] ?? 0) as int,
      );
}

class SyncedSale {
  SyncedSale({
    required this.clientRecordId,
    required this.serverSaleId,
    required this.invoiceNumber,
    required this.serverTimestamp,
  });

  final String clientRecordId;
  final String serverSaleId;
  final String invoiceNumber;
  final String serverTimestamp;

  Map<String, dynamic> toMap() => {
        'client_record_id': clientRecordId,
        'server_sale_id': serverSaleId,
        'invoice_number': invoiceNumber,
        'server_timestamp': serverTimestamp,
      };
}

class KraOutboxEntry {
  KraOutboxEntry({
    required this.serverSaleId,
    required this.payloadJson,
    this.status = 'pending',
    this.retryCount = 0,
    this.lastError,
  });

  final String serverSaleId;
  final String payloadJson;
  final String status;
  final int retryCount;
  final String? lastError;

  Map<String, dynamic> toMap() => {
        'server_sale_id': serverSaleId,
        'payload_json': payloadJson,
        'status': status,
        'retry_count': retryCount,
        'last_error': lastError,
      };

  factory KraOutboxEntry.fromMap(Map<String, dynamic> map) => KraOutboxEntry(
        serverSaleId: map['server_sale_id'] as String,
        payloadJson: map['payload_json'] as String,
        status: map['status'] as String,
        retryCount: map['retry_count'] as int,
        lastError: map['last_error'] as String?,
      );
}

abstract class LocalDb {
  Future<void> savePendingSale(PendingSyncSale sale);
  Future<List<PendingSyncSale>> fetchPendingSales({int limit = 50});
  Future<void> deletePendingSale(String clientRecordId);
  Future<void> saveSyncedSale(SyncedSale sale);
  Future<void> moveToConflictQueue(String clientRecordId, String reason);
  Future<void> incrementRetry(String clientRecordId);
  Future<int> countPending();
  Future<int> countSynced();
  
  // KRA Outbox methods
  Future<void> queueForKra(KraOutboxEntry entry);
  Future<List<KraOutboxEntry>> fetchKraOutbox({int limit = 10});
  Future<void> updateKraStatus(String serverSaleId, String status, {String? error});
}

class SqfliteLocalDb implements LocalDb {
  SqfliteLocalDb(this._db);
  final Database _db;

  static const String pendingTable = 'pending_sales';
  static const String syncedTable = 'synced_sales';
  static const String kraTable = 'kra_outbox';

  static Future<void> createTables(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $pendingTable (
        client_record_id TEXT PRIMARY KEY,
        idempotency_key TEXT NOT NULL,
        shop_id TEXT NOT NULL,
        payload_json TEXT NOT NULL,
        retry_count INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $syncedTable (
        client_record_id TEXT PRIMARY KEY,
        server_sale_id TEXT NOT NULL,
        invoice_number TEXT NOT NULL,
        server_timestamp TEXT NOT NULL
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $kraTable (
        server_sale_id TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending',
        retry_count INTEGER NOT NULL DEFAULT 0,
        last_error TEXT
      )
    ''');
  }

  @override
  Future<void> savePendingSale(PendingSyncSale sale) async {
    await _db.insert(
      pendingTable,
      sale.toMap(),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  @override
  Future<List<PendingSyncSale>> fetchPendingSales({int limit = 50}) async {
    final List<Map<String, dynamic>> maps = await _db.query(
      pendingTable,
      limit: limit,
      orderBy: 'retry_count ASC',
    );
    return maps.map((m) => PendingSyncSale.fromMap(m)).toList();
  }

  @override
  Future<void> deletePendingSale(String clientRecordId) async {
    await _db.delete(
      pendingTable,
      where: 'client_record_id = ?',
      whereArgs: [clientRecordId],
    );
  }

  @override
  Future<void> saveSyncedSale(SyncedSale sale) async {
    await _db.insert(syncedTable, sale.toMap(),
        conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> incrementRetry(String clientRecordId) async {
    await _db.rawUpdate(
      'UPDATE $pendingTable SET retry_count = retry_count + 1 WHERE client_record_id = ?',
      [clientRecordId],
    );
  }

  @override
  Future<void> moveToConflictQueue(String clientRecordId, String reason) async {
    await deletePendingSale(clientRecordId);
  }

  @override
  Future<int> countPending() async {
    return Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM $pendingTable')) ?? 0;
  }

  @override
  Future<int> countSynced() async {
    return Sqflite.firstIntValue(await _db.rawQuery('SELECT COUNT(*) FROM $syncedTable')) ?? 0;
  }

  @override
  Future<void> queueForKra(KraOutboxEntry entry) async {
    await _db.insert(kraTable, entry.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<KraOutboxEntry>> fetchKraOutbox({int limit = 10}) async {
    final List<Map<String, dynamic>> maps = await _db.query(
      kraTable,
      where: 'status = ?',
      whereArgs: ['pending'],
      limit: limit,
      orderBy: 'retry_count ASC',
    );
    return maps.map((m) => KraOutboxEntry.fromMap(m)).toList();
  }

  @override
  Future<void> updateKraStatus(String serverSaleId, String status, {String? error}) async {
    if (status == 'completed') {
      await _db.delete(kraTable, where: 'server_sale_id = ?', whereArgs: [serverSaleId]);
    } else {
      await _db.update(
        kraTable,
        {
          'status': status,
          'last_error': error,
          'retry_count': status == 'failed' ? 0 : 1,
        },
        where: 'server_sale_id = ?',
        whereArgs: [serverSaleId],
      );
    }
  }
}

class SqfliteConflictQueueStore implements ConflictQueueStore {
  SqfliteConflictQueueStore(this._db);
  final Database _db;

  static const String table = 'conflict_queue';

  static Future<void> createTable(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $table (
        client_record_id TEXT PRIMARY KEY,
        payload_json TEXT NOT NULL,
        reason TEXT NOT NULL,
        created_at TEXT NOT NULL
      )
    ''');
  }

  @override
  Future<void> insert({
    required String clientRecordId,
    required String payloadJson,
    required String reason,
  }) async {
    await _db.insert(
      table,
      {
        'client_record_id': clientRecordId,
        'payload_json': payloadJson,
        'reason': reason,
        'created_at': DateTime.now().toUtc().toIso8601String(),
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
