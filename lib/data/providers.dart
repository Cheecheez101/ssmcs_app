import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/shop_repository.dart';
import '../features/auth/auth_provider.dart';
import 'backend_api_client.dart';
import 'dead_letter_store.dart';
import 'in_memory_stores.dart';
import 'local_db.dart';
import 'remote_shop_repository.dart';
import 'sync_service.dart';
import 'sync_queue_store.dart';
import 'kra_outbox_worker.dart';

final deadLetterStoreProvider = Provider<DeadLetterStore>((ref) {
  return InMemoryDeadLetterStore();
});

final localDbProvider = Provider<LocalDb>((ref) {
  return InMemoryLocalDb();
});

final conflictStoreProvider = Provider<ConflictQueueStore>((ref) {
  return InMemoryConflictQueueStore();
});

final syncQueueStoreProvider = Provider<SyncQueueStore>((ref) {
  return InMemorySyncQueueStore();
});

final authSessionProvider = Provider<AuthSession?>((ref) {
  return ref.watch(authControllerProvider.select((state) => state.session));
});

final backendApiClientProvider = Provider<BackendApiClient>((ref) {
  final session = ref.watch(authSessionProvider);
  return BackendApiClient(
    token: session?.accessToken,
    shopId: session?.shopId,
    role: session?.role.toJson(),
  );
});

final shopRepositoryProvider = Provider<ShopRepository>((ref) {
  return RemoteShopRepository(client: ref.watch(backendApiClientProvider));
});

final remoteMutationClientProvider = Provider<ShopMutationSyncClient>((ref) {
  return RemoteShopRepository(client: ref.watch(backendApiClientProvider));
});

final categoriesProvider = FutureProvider<List<String>>((ref) async {
  return ref.watch(shopRepositoryProvider).loadCategories();
});

final deadLetterCountProvider = StreamProvider<int>((ref) async* {
  final store = ref.watch(deadLetterStoreProvider);
  while (true) {
    yield await store.count();
    await Future.delayed(const Duration(seconds: 10));
  }
});

final pendingSalesCountProvider = StreamProvider<int>((ref) async* {
  final db = ref.watch(localDbProvider);
  while (true) {
    yield await db.countPending();
    await Future.delayed(const Duration(seconds: 5));
  }
});

final syncedSalesCountProvider = StreamProvider<int>((ref) async* {
  final db = ref.watch(localDbProvider);
  while (true) {
    yield await db.countSynced();
    await Future.delayed(const Duration(seconds: 30));
  }
});

class HttpSyncApiClient implements SyncApiClient {
  HttpSyncApiClient(this._client);

  final BackendApiClient _client;

  @override
  Future<List<SyncAck>> uploadBatch(List<PendingSyncSale> records) async {
    final response = await _client.postJson(
      '/sales/sync',
      data: <String, dynamic>{
        'records': records.map(_recordToJson).toList(),
      },
    );
    final list = (response['records'] as List<dynamic>? ?? const <dynamic>[]);
    return list
        .map((entry) => _ackFromJson(entry as Map<String, dynamic>))
        .toList();
  }

  Map<String, dynamic> _recordToJson(PendingSyncSale record) {
    final payload = jsonDecode(record.payloadJson) as Map<String, dynamic>;
    final items = (payload['items'] as List<dynamic>? ?? const <dynamic>[])
        .map((entry) => Map<String, dynamic>.from(entry as Map))
        .toList();
    return <String, dynamic>{
      'client_record_id': record.clientRecordId,
      'idempotency_key': record.idempotencyKey,
      'shop_id': record.shopId,
      'payment_method':
          (payload['payment_method'] as String?)?.toLowerCase() ?? 'cash',
      'timestamp':
          payload['timestamp'] ?? DateTime.now().toUtc().toIso8601String(),
      'items': items,
      'customer_id': payload['customer_id'],
      'version': payload['version'] ?? 1,
      'stock_count': payload['stock_count'],
    };
  }

  SyncAck _ackFromJson(Map<String, dynamic> json) {
    return SyncAck(
      clientRecordId: json['client_record_id'] as String,
      status: json['status'] as String,
      serverSaleId: json['server_sale_id'] as String?,
      invoiceNumber: json['invoice_number'] as String?,
      serverTimestamp: json['server_timestamp'] as String?,
      version: json['version'] as int?,
      error: json['error'] as String?,
    );
  }
}

final syncServiceProvider = Provider<SyncService>((ref) {
  return SyncService(
    apiClient: HttpSyncApiClient(ref.watch(backendApiClientProvider)),
    localDb: ref.watch(localDbProvider),
    deadLetterStore: ref.watch(deadLetterStoreProvider),
    conflictQueueStore: ref.watch(conflictStoreProvider),
  );
});

final mutationSyncServiceProvider = Provider<MutationSyncService>((ref) {
  return MutationSyncService(
    queueStore: ref.watch(syncQueueStoreProvider),
    client: ref.watch(remoteMutationClientProvider),
  );
});

final kraApiClientProvider =
    Provider<KraApiClient>((ref) => MockKraApiClient());

final kraOutboxWorkerProvider = Provider<KraOutboxWorker>((ref) {
  return KraOutboxWorker(
    localDb: ref.watch(localDbProvider),
    kraClient: ref.watch(kraApiClientProvider),
  );
});
