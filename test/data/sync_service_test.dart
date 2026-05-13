import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../lib/data/dead_letter_store.dart';
import '../../lib/data/local_db.dart';
import '../../lib/data/sync_service.dart';

class FakeLocalDb implements LocalDb {
  final Map<String, PendingSyncSale> pending = <String, PendingSyncSale>{};
  final Map<String, SyncedSale> synced = <String, SyncedSale>{};
  final Map<String, String> conflicts = <String, String>{};
  final Set<String> deleted = <String>{};
  final List<KraOutboxEntry> kraOutbox = <KraOutboxEntry>[];
  int retryIncrements = 0;

  @override
  Future<void> deletePendingSale(String clientRecordId) async {
    pending.remove(clientRecordId);
    deleted.add(clientRecordId);
  }

  @override
  Future<void> savePendingSale(PendingSyncSale sale) async {
    pending[sale.clientRecordId] = sale;
  }

  @override
  Future<List<PendingSyncSale>> fetchPendingSales({int limit = 50}) async {
    return pending.values.take(limit).toList();
  }

  @override
  Future<void> moveToConflictQueue(String clientRecordId, String reason) async {
    conflicts[clientRecordId] = reason;
    pending.remove(clientRecordId); // Fix: Remove from pending to avoid infinite loop
  }

  @override
  Future<void> saveSyncedSale(SyncedSale sale) async {
    synced[sale.clientRecordId] = sale;
  }

  @override
  Future<void> incrementRetry(String clientRecordId) async {
    retryIncrements += 1;
    final current = pending[clientRecordId]!;
    pending[clientRecordId] = PendingSyncSale(
      clientRecordId: current.clientRecordId,
      idempotencyKey: current.idempotencyKey,
      shopId: current.shopId,
      payloadJson: current.payloadJson,
      retryCount: current.retryCount + 1,
    );
  }

  @override
  Future<int> countPending() async => pending.length;

  @override
  Future<int> countSynced() async => synced.length;

  @override
  Future<void> queueForKra(KraOutboxEntry entry) async {
    kraOutbox.add(entry);
  }

  @override
  Future<List<KraOutboxEntry>> fetchKraOutbox({int limit = 10}) async {
    return kraOutbox.take(limit).toList();
  }

  @override
  Future<void> updateKraStatus(String serverSaleId, String status, {String? error}) async {
    final index = kraOutbox.indexWhere((e) => e.serverSaleId == serverSaleId);
    if (index != -1) {
      if (status == 'completed') {
        kraOutbox.removeAt(index);
      }
    }
  }
}

class FakeDeadLetterStore implements DeadLetterStore {
  final List<DeadLetterEntry> entries = <DeadLetterEntry>[];

  @override
  Future<int> count() async => entries.length;

  @override
  Future<void> delete(int id) async {
    entries.removeWhere((entry) => entry.id == id);
  }

  @override
  Future<List<DeadLetterEntry>> fetchAll({int limit = 100}) async {
    return entries.take(limit).toList();
  }

  @override
  Future<void> insert(DeadLetterEntry entry) async {
    entries.add(entry);
  }
}

class FakeConflictStore implements ConflictQueueStore {
  final Map<String, String> entries = <String, String>{};

  @override
  Future<void> insert({
    required String clientRecordId,
    required String payloadJson,
    required String reason,
  }) async {
    entries[clientRecordId] = reason;
  }
}

class FakeApiClient implements SyncApiClient {
  FakeApiClient(this.handler);

  final Future<List<SyncAck>> Function(List<PendingSyncSale> records) handler;
  int uploadCalls = 0;

  @override
  Future<List<SyncAck>> uploadBatch(List<PendingSyncSale> records) async {
    uploadCalls += 1;
    return handler(records);
  }
}

/// Test version of SyncService that doesn't wait for backoff
class TestSyncService extends SyncService {
  TestSyncService({
    required super.apiClient,
    required super.localDb,
    required super.deadLetterStore,
    required super.conflictQueueStore,
  });

  @override
  Duration backoffForAttempt(int attempt) => Duration.zero;
}

PendingSyncSale _pending(String id) => PendingSyncSale(
      clientRecordId: id,
      idempotencyKey: 'idem-$id',
      shopId: 'shop-1',
      payloadJson: jsonEncode(<String, dynamic>{'client_record_id': id}),
    );

SyncAck _ack(String id, String status) => SyncAck(
      clientRecordId: id,
      status: status,
      serverSaleId: 'sale-$id',
      invoiceNumber: 'INV-$id',
      serverTimestamp: DateTime.now().toUtc().toIso8601String(),
      version: 2,
      error: status == 'rejected' ? 'invalid payload' : 'conflict detected',
    );

void main() {
  test('test_ack_accepted_clears_sqlite_row', () async {
    final db = FakeLocalDb()..pending['a1'] = _pending('a1');
    final service = TestSyncService(
      apiClient: FakeApiClient((records) async => <SyncAck>[_ack(records.first.clientRecordId, 'accepted')]),
      localDb: db,
      deadLetterStore: FakeDeadLetterStore(),
      conflictQueueStore: FakeConflictStore(),
    );

    await service.runSyncLoop();
    expect(db.pending.containsKey('a1'), isFalse);
    expect(db.synced.containsKey('a1'), isTrue);
    // Verify it was queued for KRA
    expect(db.kraOutbox.any((e) => e.serverSaleId == 'sale-a1'), isTrue);
  });

  test('test_ack_duplicate_clears_sqlite_row', () async {
    final db = FakeLocalDb()..pending['d1'] = _pending('d1');
    final service = TestSyncService(
      apiClient: FakeApiClient((records) async => <SyncAck>[_ack(records.first.clientRecordId, 'duplicate')]),
      localDb: db,
      deadLetterStore: FakeDeadLetterStore(),
      conflictQueueStore: FakeConflictStore(),
    );

    await service.runSyncLoop();
    expect(db.pending.containsKey('d1'), isFalse);
    expect(db.synced.containsKey('d1'), isTrue);
  });

  test('test_ack_conflict_moves_to_conflict_queue', () async {
    final db = FakeLocalDb()..pending['c1'] = _pending('c1');
    final conflict = FakeConflictStore();
    final service = TestSyncService(
      apiClient: FakeApiClient((records) async => <SyncAck>[_ack(records.first.clientRecordId, 'conflict')]),
      localDb: db,
      deadLetterStore: FakeDeadLetterStore(),
      conflictQueueStore: conflict,
    );

    await service.runSyncLoop();
    expect(conflict.entries.containsKey('c1'), isTrue);
    expect(db.pending.containsKey('c1'), isFalse); // Conflict should be removed from pending
  });

  test('test_ack_rejected_moves_to_dead_letter', () async {
    final db = FakeLocalDb()..pending['r1'] = _pending('r1');
    final dead = FakeDeadLetterStore();
    final service = TestSyncService(
      apiClient: FakeApiClient((records) async => <SyncAck>[_ack(records.first.clientRecordId, 'rejected')]),
      localDb: db,
      deadLetterStore: dead,
      conflictQueueStore: FakeConflictStore(),
    );

    await service.runSyncLoop();
    expect(dead.entries.length, 1);
    expect(dead.entries.first.clientRecordId, 'r1');
    expect(db.pending.containsKey('r1'), isFalse);
  });

  test('test_network_failure_does_not_clear_row', () async {
    final db = FakeLocalDb()..pending['n1'] = _pending('n1');
    final service = TestSyncService(
      apiClient: FakeApiClient((_) async => throw Exception('timeout')),
      localDb: db,
      deadLetterStore: FakeDeadLetterStore(),
      conflictQueueStore: FakeConflictStore(),
    );

    await service.runSyncLoop();
    expect(db.pending.containsKey('n1'), isTrue);
    expect(db.deleted.contains('n1'), isFalse);
  });

  test('test_concurrent_sync_mutex_prevents_double_upload', () async {
    final db = FakeLocalDb()..pending['m1'] = _pending('m1');
    final api = FakeApiClient((records) async {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      return <SyncAck>[_ack(records.first.clientRecordId, 'accepted')];
    });
    final service = TestSyncService(
      apiClient: api,
      localDb: db,
      deadLetterStore: FakeDeadLetterStore(),
      conflictQueueStore: FakeConflictStore(),
    );

    await Future.wait(<Future<void>>[service.runSyncLoop(), service.runSyncLoop()]);
    expect(api.uploadCalls, 1);
  });

  test('test_backoff_respects_max_retries', () async {
    final db = FakeLocalDb()..pending['b1'] = _pending('b1');
    final api = FakeApiClient((_) async => throw Exception('network down'));
    final service = TestSyncService(
      apiClient: api,
      localDb: db,
      deadLetterStore: FakeDeadLetterStore(),
      conflictQueueStore: FakeConflictStore(),
    );

    await service.runSyncLoop();
    expect(api.uploadCalls, 9); // initial call + 8 retries
    expect(db.pending.containsKey('b1'), isTrue);
  });
}
