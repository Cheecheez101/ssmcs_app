import 'dart:async';
import 'local_db.dart';

abstract class KraApiClient {
  Future<bool> submitSale(Map<String, dynamic> payload);
}

class KraOutboxWorker {
  KraOutboxWorker({
    required LocalDb localDb,
    required KraApiClient kraClient,
  })  : _localDb = localDb,
        _kraClient = kraClient;

  final LocalDb _localDb;
  final KraApiClient _kraClient;
  
  bool _isProcessing = false;

  Future<void> processOutbox() async {
    if (_isProcessing) return;
    _isProcessing = true;

    try {
      while (true) {
        final batch = await _localDb.fetchKraOutbox(limit: 10);
        if (batch.isEmpty) break;

        for (final entry in batch) {
          try {
            // In a real app, this payload would be formatted for KRA eTIMS spec
            final ok = await _kraClient.submitSale({'sale_id': entry.serverSaleId});
            
            if (ok) {
              await _localDb.updateKraStatus(entry.serverSaleId, 'completed');
            } else {
              await _localDb.updateKraStatus(
                entry.serverSaleId, 
                'failed', 
                error: 'Rejected by KRA'
              );
            }
          } catch (e) {
            await _localDb.updateKraStatus(
              entry.serverSaleId, 
              'retry', 
              error: e.toString()
            );
            // Break inner loop to trigger backoff/stop if network is down
            rethrow; 
          }
        }
      }
    } finally {
      _isProcessing = false;
    }
  }
}

class MockKraApiClient implements KraApiClient {
  @override
  Future<bool> submitSale(Map<String, dynamic> payload) async {
    // Simulate network delay
    await Future.delayed(const Duration(milliseconds: 500));
    return true;
  }
}
