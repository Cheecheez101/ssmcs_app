import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'providers.dart';
import '../features/stock/stock_provider.dart';
import '../features/dashboard/dashboard_provider.dart';

class SyncCoordinator {
  SyncCoordinator(this._ref);

  final Ref _ref;
  Timer? _timer;
  bool _isSyncing = false;

  void start() {
    if (_timer != null) return;
    
    debugPrint('SyncCoordinator: Starting background sync');
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _performSync());
    // Trigger initial sync
    _performSync();
  }

  void stop() {
    debugPrint('SyncCoordinator: Stopping background sync');
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _performSync() async {
    if (_isSyncing) return;
    _isSyncing = true;

    try {
      debugPrint('SyncCoordinator: Beginning sync cycle...');
      
      // 1. Run Sale Sync (Local DB -> Server)
      await _ref.read(syncServiceProvider).runSyncLoop();

      // 2. Run Mutation Sync (Local changes -> Server)
      await _ref.read(mutationSyncServiceProvider).runSyncLoop();

      // 3. Run KRA Worker (Server sales -> KRA)
      await _ref.read(kraOutboxWorkerProvider).processOutbox();

      // 4. Refresh key data providers to keep UI updated
      debugPrint('SyncCoordinator: Refreshing providers');
      _ref.invalidate(stockItemsProvider);
      _ref.invalidate(categoriesProvider);
      _ref.invalidate(dashboardProvider);
      
      debugPrint('SyncCoordinator: Sync cycle complete');
    } catch (e) {
      debugPrint('SyncCoordinator: Error during background sync: $e');
    } finally {
      _isSyncing = false;
    }
  }
}

final syncCoordinatorProvider = Provider<SyncCoordinator>((ref) {
  final coordinator = SyncCoordinator(ref);
  ref.onDispose(() => coordinator.stop());
  return coordinator;
});
