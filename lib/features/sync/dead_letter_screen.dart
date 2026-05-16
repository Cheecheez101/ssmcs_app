import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/app_theme.dart';
import '../../data/dead_letter_store.dart';
import '../../data/local_db.dart';
import '../../data/providers.dart';

final deadLetterEntriesProvider = FutureProvider<List<DeadLetterEntry>>((ref) async {
  return ref.watch(deadLetterStoreProvider).fetchAll(limit: 100);
});

class DeadLetterScreen extends ConsumerStatefulWidget {
  const DeadLetterScreen({super.key});

  @override
  ConsumerState<DeadLetterScreen> createState() => _DeadLetterScreenState();
}

class _DeadLetterScreenState extends ConsumerState<DeadLetterScreen> {
  final Set<int> _retrying = <int>{};

  Future<void> _retryEntry(DeadLetterEntry entry) async {
    if (entry.id == null) {
      return;
    }
    setState(() => _retrying.add(entry.id!));
    try {
      final sale = PendingSyncSale(
        clientRecordId: entry.clientRecordId,
        idempotencyKey: entry.idempotencyKey.isEmpty ? entry.clientRecordId : entry.idempotencyKey,
        shopId: entry.shopId,
        payloadJson: entry.payloadJson,
      );
      await ref.read(localDbProvider).savePendingSale(sale);
      await ref.read(deadLetterStoreProvider).delete(entry.id!);
      await ref.read(syncServiceProvider).runSyncLoop();
      ref.invalidate(deadLetterEntriesProvider);
      ref.invalidate(deadLetterCountProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Retry queued for ${_shortRef(entry.clientRecordId)}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _retrying.remove(entry.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final entriesAsync = ref.watch(deadLetterEntriesProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Dead Letter'),
        actions: [
          IconButton(
            onPressed: () {
              ref.invalidate(deadLetterEntriesProvider);
              ref.invalidate(deadLetterCountProvider);
            },
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: entriesAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(error.toString()),
          ),
        ),
        data: (entries) {
          if (entries.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_outline, size: 56, color: AppColors.shopGreen),
                    SizedBox(height: 12),
                    Text('All records synced', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            );
          }

          return ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: entries.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final entry = entries[index];
              final attemptedAt = DateTime.tryParse(entry.lastAttemptedAtUtc)?.toLocal();
              return Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.borderGrey),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Sale ${_shortRef(entry.clientRecordId)}',
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          'Attempt ${entry.retryCount}/5',
                          style: const TextStyle(color: AppColors.textGrey, fontSize: 11),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(entry.errorReason, style: const TextStyle(color: AppColors.alertRed)),
                    const SizedBox(height: 4),
                    Text(
                      attemptedAt == null ? 'Last attempted: unknown' : 'Last attempted: ${AppFormatters.dateLabel(attemptedAt)} ${AppFormatters.timeLabel(attemptedAt)}',
                      style: const TextStyle(color: AppColors.textGrey, fontSize: 11),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        onPressed: _retrying.contains(entry.id) ? null : () => _retryEntry(entry),
                        child: _retrying.contains(entry.id)
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Retry'),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  String _shortRef(String value) {
    if (value.length <= 6) {
      return value;
    }
    return '…${value.substring(value.length - 6)}';
  }
}
