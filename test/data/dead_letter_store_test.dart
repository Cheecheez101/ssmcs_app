import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:ssmcs_app/data/dead_letter_store.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('SqfliteDeadLetterStore', () {
    late Database db;
    late SqfliteDeadLetterStore store;

    setUp(() async {
      db = await openDatabase(inMemoryDatabasePath);
      await SqfliteDeadLetterStore.createTable(db);
      store = SqfliteDeadLetterStore(db);
    });

    tearDown(() async {
      await db.close();
    });

    test('insert and count works', () async {
      expect(await store.count(), 0);

      final entry = DeadLetterEntry(
        clientRecordId: 'c1',
        idempotencyKey: 'idem-c1',
        shopId: 'shop-1',
        payloadJson: '{}',
        errorReason: 'test error',
        retryCount: 3,
        createdAtUtc: DateTime.now().toUtc().toIso8601String(),
        lastAttemptedAtUtc: DateTime.now().toUtc().toIso8601String(),
      );

      await store.insert(entry);
      expect(await store.count(), 1);
    });

    test('insert replaces duplicate clientRecordId', () async {
      final entry1 = DeadLetterEntry(
        clientRecordId: 'c1',
        idempotencyKey: 'idem-c1',
        shopId: 'shop-1',
        payloadJson: '{}',
        errorReason: 'error 1',
        retryCount: 1,
        createdAtUtc: DateTime.now().toUtc().toIso8601String(),
        lastAttemptedAtUtc: DateTime.now().toUtc().toIso8601String(),
      );

      final entry2 = DeadLetterEntry(
        clientRecordId: 'c1',
        idempotencyKey: 'idem-c1',
        shopId: 'shop-1',
        payloadJson: '{}',
        errorReason: 'error 2',
        retryCount: 2,
        createdAtUtc: DateTime.now().toUtc().toIso8601String(),
        lastAttemptedAtUtc: DateTime.now().toUtc().toIso8601String(),
      );

      await store.insert(entry1);
      await store.insert(entry2);

      expect(await store.count(), 1);
    });
  });
}
