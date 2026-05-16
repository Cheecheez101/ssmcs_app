import 'dart:convert';

import 'dead_letter_store.dart';
import 'local_db.dart';
import 'sync_service.dart';
import 'sync_queue_store.dart';

class InMemoryLocalDb implements LocalDb {
  final Map<String, PendingSyncSale> _pending = <String, PendingSyncSale>{};
  final Map<String, SyncedSale> _synced = <String, SyncedSale>{};
  final Map<String, KraOutboxEntry> _kraOutbox = <String, KraOutboxEntry>{};

  @override
  Future<void> savePendingSale(PendingSyncSale sale) async {
    _pending[sale.clientRecordId] = sale;
  }

  @override
  Future<List<PendingSyncSale>> fetchPendingSales({int limit = 50}) async {
    final values = _pending.values.toList(growable: false)
      ..sort((a, b) => a.retryCount.compareTo(b.retryCount));
    return values.take(limit).toList(growable: false);
  }

  @override
  Future<void> deletePendingSale(String clientRecordId) async {
    _pending.remove(clientRecordId);
  }

  @override
  Future<void> saveSyncedSale(SyncedSale sale) async {
    _synced[sale.clientRecordId] = sale;
  }

  @override
  Future<void> moveToConflictQueue(String clientRecordId, String reason) async {
    _pending.remove(clientRecordId);
  }

  @override
  Future<void> incrementRetry(String clientRecordId) async {
    final existing = _pending[clientRecordId];
    if (existing == null) return;
    _pending[clientRecordId] = PendingSyncSale(
      clientRecordId: existing.clientRecordId,
      idempotencyKey: existing.idempotencyKey,
      shopId: existing.shopId,
      payloadJson: existing.payloadJson,
      retryCount: existing.retryCount + 1,
    );
  }

  @override
  Future<int> countPending() async => _pending.length;

  @override
  Future<int> countSynced() async => _synced.length;

  @override
  Future<void> queueForKra(KraOutboxEntry entry) async {
    _kraOutbox[entry.serverSaleId] = entry;
  }

  @override
  Future<List<KraOutboxEntry>> fetchKraOutbox({int limit = 10}) async {
    final pending = _kraOutbox.values
        .where((entry) => entry.status == 'pending')
        .toList(growable: false)
      ..sort((a, b) => a.retryCount.compareTo(b.retryCount));
    return pending.take(limit).toList(growable: false);
  }

  @override
  Future<void> updateKraStatus(String serverSaleId, String status,
      {String? error}) async {
    final existing = _kraOutbox[serverSaleId];
    if (existing == null) return;
    if (status == 'completed') {
      _kraOutbox.remove(serverSaleId);
      return;
    }
    _kraOutbox[serverSaleId] = KraOutboxEntry(
      serverSaleId: existing.serverSaleId,
      payloadJson: existing.payloadJson,
      status: status,
      retryCount: status == 'failed' ? 0 : existing.retryCount + 1,
      lastError: error,
    );
  }
}

class InMemoryDeadLetterStore implements DeadLetterStore {
  final List<DeadLetterEntry> _entries = <DeadLetterEntry>[];
  int _idCounter = 1;

  @override
  Future<void> insert(DeadLetterEntry entry) async {
    _entries.removeWhere((e) => e.clientRecordId == entry.clientRecordId);
    _entries.add(
      DeadLetterEntry(
        id: _idCounter++,
        clientRecordId: entry.clientRecordId,
        idempotencyKey: entry.idempotencyKey,
        shopId: entry.shopId,
        payloadJson: entry.payloadJson,
        errorReason: entry.errorReason,
        retryCount: entry.retryCount,
        createdAtUtc: entry.createdAtUtc,
        lastAttemptedAtUtc: entry.lastAttemptedAtUtc,
      ),
    );
  }

  @override
  Future<int> count() async => _entries.length;

  @override
  Future<List<DeadLetterEntry>> fetchAll({int limit = 50}) async {
    final copy = [..._entries]
      ..sort((a, b) => b.lastAttemptedAtUtc.compareTo(a.lastAttemptedAtUtc));
    return copy.take(limit).toList(growable: false);
  }

  @override
  Future<void> delete(int id) async {
    _entries.removeWhere((entry) => entry.id == id);
  }
}

class InMemoryConflictQueueStore implements ConflictQueueStore {
  final Map<String, Map<String, String>> _records =
      <String, Map<String, String>>{};

  @override
  Future<void> insert({
    required String clientRecordId,
    required String payloadJson,
    required String reason,
  }) async {
    _records[clientRecordId] = <String, String>{
      'payload_json': payloadJson,
      'reason': reason,
    };
  }
}

class InMemorySyncQueueStore implements SyncQueueStore {
  final List<SyncQueueEntry> _entries = <SyncQueueEntry>[];
  int _idCounter = 1;

  @override
  Future<void> enqueue({
    required String operation,
    required Map<String, dynamic> payload,
  }) async {
    _entries.add(
      SyncQueueEntry(
        id: _idCounter++,
        operation: operation,
        payloadJson: jsonEncode(payload),
        createdAtUtc: DateTime.now().toUtc().toIso8601String(),
        retryCount: 0,
      ),
    );
  }

  @override
  Future<List<SyncQueueEntry>> fetchPending({int limit = 25}) async {
    final copy = [..._entries]..sort((a, b) {
        final retries = a.retryCount.compareTo(b.retryCount);
        if (retries != 0) return retries;
        return (a.id ?? 0).compareTo(b.id ?? 0);
      });
    return copy.take(limit).toList(growable: false);
  }

  @override
  Future<void> delete(int id) async {
    _entries.removeWhere((entry) => entry.id == id);
  }

  @override
  Future<void> incrementRetry(int id, {String? error}) async {
    final index = _entries.indexWhere((entry) => entry.id == id);
    if (index == -1) return;
    final existing = _entries[index];
    _entries[index] = SyncQueueEntry(
      id: existing.id,
      operation: existing.operation,
      payloadJson: existing.payloadJson,
      createdAtUtc: existing.createdAtUtc,
      retryCount: existing.retryCount + 1,
      lastError: error,
    );
  }
}
