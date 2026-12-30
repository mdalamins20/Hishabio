import 'package:flutter_test/flutter_test.dart';
import 'package:hishabio/services/shared_merge_engine.dart';
import 'package:hishabio/services/shared_profile_service.dart';
import 'package:hishabio/services/shared_sync_metadata.dart';

Map<String, Map<String, Map<String, dynamic>>> _emptyCols() => {
      for (final k in SharedMergeEngine.allCollectionKeys) k: {},
    };

void main() {
  group('SharedMergeEngine — Zero Data Loss & Conflict-Free Merge', () {
    test('1. Concurrent offline adds on two devices keep 100% of items with authors', () {
      final phoneA = _emptyCols();
      phoneA['transactions']!['tx_a'] = {'id': 'tx_a', 'title': 'Bazar', 'amount': 500.0};
      final metaA = SharedSyncMetadata();
      SharedMergeEngine.stampLocalChanges(
        localCollections: phoneA,
        meta: metaA,
        authorName: 'Al-amin',
        authorEmail: 'alamin@gmail.com',
        nowMs: 1000,
      );

      final phoneB = _emptyCols();
      phoneB['transactions']!['tx_b'] = {'id': 'tx_b', 'title': 'Rent', 'amount': 300.0};
      final metaB = SharedSyncMetadata();
      SharedMergeEngine.stampLocalChanges(
        localCollections: phoneB,
        meta: metaB,
        authorName: 'Hasan',
        authorEmail: 'hasan@gmail.com',
        nowMs: 1005,
      );

      final merged = SharedMergeEngine.merge(
        localCollections: phoneA,
        localMeta: metaA,
        remoteCollections: phoneB,
        remoteMeta: metaB,
        role: 'editor',
        authorName: 'Al-amin',
        authorEmail: 'alamin@gmail.com',
        fallbackRemoteAuthor: 'Hasan',
        nowMs: 1010,
      );

      expect(merged.collections['transactions']!.length, 2);
      expect(merged.collections['transactions']!.containsKey('tx_a'), isTrue);
      expect(merged.collections['transactions']!.containsKey('tx_b'), isTrue);
      expect(merged.meta.itemMeta['transactions']!['tx_a']!['updatedBy'], 'Al-amin');
      expect(merged.meta.itemMeta['transactions']!['tx_b']!['updatedBy'], 'Hasan');
    });

    test('2. Delta-Safe Wallet Balance Merge combines concurrent offline expenses accurately', () {
      // Initial baseline synced on both phones: Cash = 5000
      final baseline = _emptyCols();
      baseline['accounts']!['acc_cash'] = {'id': 'acc_cash', 'name': 'Cash', 'balance': 5000.0};

      final metaA = SharedSyncMetadata();
      SharedMergeEngine.updateSnapshotsAndBalances(baseline, metaA);

      // Phone A (offline) spends 500 -> Cash = 4500 (delta = -500)
      final localA = _emptyCols();
      localA['accounts']!['acc_cash'] = {'id': 'acc_cash', 'name': 'Cash', 'balance': 4500.0};
      SharedMergeEngine.stampLocalChanges(
        localCollections: localA,
        meta: metaA,
        authorName: 'Al-amin',
        authorEmail: 'alamin@gmail.com',
        nowMs: 2000,
      );

      // Phone B (online) spends 300 -> pushes Cash = 4700 (delta = -300)
      final remoteB = _emptyCols();
      remoteB['accounts']!['acc_cash'] = {'id': 'acc_cash', 'name': 'Cash', 'balance': 4700.0};
      final metaB = SharedSyncMetadata();
      SharedMergeEngine.stampLocalChanges(
        localCollections: remoteB,
        meta: metaB,
        authorName: 'Hasan',
        authorEmail: 'hasan@gmail.com',
        nowMs: 2100,
      );

      final merged = SharedMergeEngine.merge(
        localCollections: localA,
        localMeta: metaA,
        remoteCollections: remoteB,
        remoteMeta: metaB,
        role: 'editor',
        authorName: 'Al-amin',
        authorEmail: 'alamin@gmail.com',
        fallbackRemoteAuthor: 'Hasan',
        nowMs: 2200,
      );

      // Expected exact balance: 5000 - 500 - 300 = 4200 (neither expense lost!)
      expect(merged.collections['accounts']!['acc_cash']!['balance'], 4200.0);
    });

    test('3. Conflict resolution uses Last-Write-Wins (newest timestamp wins)', () {
      final local = _emptyCols();
      local['notes']!['n1'] = {'id': 'n1', 'title': 'Old Title'};
      final localMeta = SharedSyncMetadata(
        itemMeta: {
          'notes': {
            'n1': {'updatedAt': 1000, 'updatedBy': 'Al-amin'},
          },
        },
      );

      final remote = _emptyCols();
      remote['notes']!['n1'] = {'id': 'n1', 'title': 'Newer Remote Title'};
      final remoteMeta = SharedSyncMetadata(
        itemMeta: {
          'notes': {
            'n1': {'updatedAt': 2000, 'updatedBy': 'Hasan'},
          },
        },
      );

      final merged = SharedMergeEngine.merge(
        localCollections: local,
        localMeta: localMeta,
        remoteCollections: remote,
        remoteMeta: remoteMeta,
        role: 'editor',
        authorName: 'Al-amin',
        authorEmail: 'alamin@gmail.com',
        fallbackRemoteAuthor: 'Hasan',
        nowMs: 3000,
      );

      expect(merged.collections['notes']!['n1']!['title'], 'Newer Remote Title');
      expect(merged.meta.itemMeta['notes']!['n1']!['updatedBy'], 'Hasan');
    });

    test('4. Intentional single delete propagates via Tombstone and does NOT resurrect', () {
      final initial = _emptyCols();
      initial['transactions']!['tx_1'] = {'id': 'tx_1', 'title': 'Coffee', 'amount': 100.0};
      initial['transactions']!['tx_2'] = {'id': 'tx_2', 'title': 'Lunch', 'amount': 250.0};

      final metaA = SharedSyncMetadata(
        itemMeta: {
          'transactions': {
            'tx_1': {'updatedAt': 1000, 'updatedBy': 'Al-amin'},
            'tx_2': {'updatedAt': 1000, 'updatedBy': 'Al-amin'},
          },
        },
      );
      SharedMergeEngine.updateSnapshotsAndBalances(initial, metaA);

      // Phone A deletes tx_1
      final localAfterDelete = _emptyCols();
      localAfterDelete['transactions']!['tx_2'] = {'id': 'tx_2', 'title': 'Lunch', 'amount': 250.0};
      final changed = SharedMergeEngine.stampLocalChanges(
        localCollections: localAfterDelete,
        meta: metaA,
        authorName: 'Al-amin',
        authorEmail: 'alamin@gmail.com',
        nowMs: 2000,
      );
      expect(changed, isTrue);
      expect(metaA.deletedIds['transactions']!['tx_1'], 2000);

      // Remote still has both tx_1 & tx_2 with older timestamp 1000
      final remoteMeta = SharedSyncMetadata(
        itemMeta: {
          'transactions': {
            'tx_1': {'updatedAt': 1000, 'updatedBy': 'Al-amin'},
            'tx_2': {'updatedAt': 1000, 'updatedBy': 'Al-amin'},
          },
        },
      );

      final merged = SharedMergeEngine.merge(
        localCollections: localAfterDelete,
        localMeta: metaA,
        remoteCollections: initial,
        remoteMeta: remoteMeta,
        role: 'owner',
        authorName: 'Al-amin',
        authorEmail: 'alamin@gmail.com',
        fallbackRemoteAuthor: 'Owner',
        nowMs: 2000,
      );

      expect(merged.collections['transactions']!.containsKey('tx_1'), isFalse);
      expect(merged.collections['transactions']!.containsKey('tx_2'), isTrue);
    });

    test('5. MASS-DELETE SAFEGUARD blocks wiping cloud if local box unexpectedly drops to 0', () {
      final initial = _emptyCols();
      for (int i = 1; i <= 10; i++) {
        initial['transactions']!['tx_$i'] = {'id': 'tx_$i', 'title': 'Item $i', 'amount': i * 10.0};
      }
      final metaA = SharedSyncMetadata();
      SharedMergeEngine.updateSnapshotsAndBalances(initial, metaA);

      // Simulate storage glitch where local transactions box suddenly reads 0 items
      final emptyLocal = _emptyCols();
      final changed = SharedMergeEngine.stampLocalChanges(
        localCollections: emptyLocal,
        meta: metaA,
        authorName: 'Al-amin',
        authorEmail: 'alamin@gmail.com',
        nowMs: 5000,
      );

      expect(changed, isFalse);
      expect(metaA.deletedIds['transactions'] ?? {}, isEmpty);

      // Merging restores all 10 transactions cleanly from remote!
      final merged = SharedMergeEngine.merge(
        localCollections: emptyLocal,
        localMeta: metaA,
        remoteCollections: initial,
        remoteMeta: SharedSyncMetadata(),
        role: 'editor',
        authorName: 'Al-amin',
        authorEmail: 'alamin@gmail.com',
        fallbackRemoteAuthor: 'Owner',
        nowMs: 5000,
      );
      expect(merged.collections['transactions']!.length, 10);
    });

    test('6. Viewer (Read-Only) role strictly mirrors remote and discards local edits', () {
      final local = _emptyCols();
      local['transactions']!['hacked_tx'] = {'id': 'hacked_tx', 'title': 'Unauthorized', 'amount': 99999.0};

      final remote = _emptyCols();
      remote['transactions']!['real_tx'] = {'id': 'real_tx', 'title': 'Family Rent', 'amount': 12000.0};

      final merged = SharedMergeEngine.merge(
        localCollections: local,
        localMeta: SharedSyncMetadata(),
        remoteCollections: remote,
        remoteMeta: SharedSyncMetadata(),
        role: 'viewer',
        authorName: 'Viewer',
        authorEmail: 'viewer@gmail.com',
        fallbackRemoteAuthor: 'Owner',
        nowMs: 4000,
      );

      expect(merged.collections['transactions']!.containsKey('hacked_tx'), isFalse);
      expect(merged.collections['transactions']!.containsKey('real_tx'), isTrue);
    });

    test('7. AES-256 Envelope Encryption round-trips Bengali/English data & rejects wrong key', () {
      final key = SharedMergeEngine.generateEncryptionKey();
      final wrongKey = SharedMergeEngine.generateEncryptionKey();

      final payload = {
        'schemaVersion': 1,
        'profileName': 'ফ্যামিলি হিসাব',
        'collections': {
          'transactions': [
            {'id': 'tx_bn', 'title': 'বাজার খরচ', 'amount': 1550.5},
          ],
        },
        'meta': {},
      };

      final encrypted = SharedMergeEngine.encryptEnvelope(
        innerPayload: payload,
        base64Key: key,
        profileName: 'ফ্যামিলি হিসাব',
        ownerEmail: 'alamin@gmail.com',
        ownerName: 'Al-amin',
      );

      // Verify raw ciphertext does not expose plaintext financial terms
      expect(encrypted.contains('বাজার খরচ'), isFalse);
      expect(encrypted.contains('1550.5'), isFalse);

      // Valid key decrypts 100% accurately
      final decrypted = SharedMergeEngine.decryptEnvelope(encrypted, key);
      expect(decrypted['profileName'], 'ফ্যামিলি হিসাব');
      expect((decrypted['collections']['transactions'] as List).first['title'], 'বাজার খরচ');

      // Wrong / rotated key MUST fail decryption
      expect(() => SharedMergeEngine.decryptEnvelope(encrypted, wrongKey), throwsA(anything));
    });

    test('8. Share Code / QR payload parses even inside WhatsApp text and rejects invalid codes', () {
      final key = SharedMergeEngine.generateEncryptionKey();
      final invite = SharedInvitePayload(
        fileId: '1AbCdEfGhIjKlMnOpQrStUvWxYz',
        encryptionKey: key,
        profileName: 'Family Expense',
        ownerName: 'Al-amin',
        role: 'editor',
      );

      final code = invite.encode();
      expect(code.startsWith('HSB1:'), isTrue);

      // Simulate user copying entire WhatsApp message containing Bengali + Share Code
      final whatsappMsg = 'আমার ফ্যামিলি প্রোফাইলে জয়েন করুন:\n$code\nধন্যবাদ!';
      final parsed = SharedInvitePayload.tryParse(whatsappMsg);
      expect(parsed, isNotNull);
      expect(parsed!.fileId, invite.fileId);
      expect(parsed.encryptionKey, invite.encryptionKey);
      expect(parsed.profileName, 'Family Expense');
      expect(parsed.ownerName, 'Al-amin');
      expect(parsed.role, 'editor');

      // Corrupted or non-Hishabio codes safely return null
      expect(SharedInvitePayload.tryParse('https://google.com'), isNull);
      expect(SharedInvitePayload.tryParse('HSB1:invalid_base64!!!'), isNull);
    });

    test('9. Schema validation rejects corrupted/empty cloud payload before touching local Hive', () {
      final key = SharedMergeEngine.generateEncryptionKey();
      final badPayload = {'hello': 'world'}; // missing schemaVersion & collections
      final encryptedBad = SharedMergeEngine.encryptEnvelope(
        innerPayload: badPayload,
        base64Key: key,
        profileName: 'Bad',
        ownerEmail: 'a@b.com',
        ownerName: 'A',
      );

      expect(
        () => SharedMergeEngine.decryptEnvelope(encryptedBad, key),
        throwsA(isA<FormatException>()),
      );
    });

    test('10. GZip + AES-256 Single-Doc compression shrinks payload & verifies joinTokenHash', () {
      final key = SharedMergeEngine.generateEncryptionKey();
      final wrongKey = SharedMergeEngine.generateEncryptionKey();

      final largePayload = {
        'schemaVersion': 1,
        'profileName': 'Family Real-Time',
        'collections': {
          'transactions': List.generate(
            200,
            (i) => {
              'id': 'tx_$i',
              'title': 'দৈনিক বাজার খরচ #$i',
              'amount': 250.0 + i,
              'category': 'Food',
              'type': 'EXPENSE',
              'account': 'Cash',
            },
          ),
        },
        'meta': {},
      };

      final packed = SharedMergeEngine.encryptCompressedPayload(
        innerPayload: largePayload,
        base64Key: key,
      );

      expect(packed.compression, 'gzip');
      // 200 transactions (~26 KB JSON) compressed with GZip + AES-256 should be tiny (< 6 KB!)
      expect(packed.encryptedPayload.length, lessThan(6000));
      expect(packed.encryptedPayload.contains('বাজার'), isFalse);

      final decoded = SharedMergeEngine.decryptCompressedPayload(
        encryptedPayload: packed.encryptedPayload,
        ivBase64: packed.iv,
        base64Key: key,
        compression: packed.compression,
      );
      expect((decoded['collections']['transactions'] as List).length, 200);
      expect((decoded['collections']['transactions'] as List)[50]['title'], 'দৈনিক বাজার খরচ #50');

      // Wrong key must fail
      expect(
        () => SharedMergeEngine.decryptCompressedPayload(
          encryptedPayload: packed.encryptedPayload,
          ivBase64: packed.iv,
          base64Key: wrongKey,
          compression: packed.compression,
        ),
        throwsA(anything),
      );

      // Join token hash determinism
      final h1 = SharedMergeEngine.computeJoinTokenHash(key);
      final h2 = SharedMergeEngine.computeJoinTokenHash(key);
      final h3 = SharedMergeEngine.computeJoinTokenHash(wrongKey);
      expect(h1, equals(h2));
      expect(h1.length, 64); // SHA-256 hex length
      expect(h1, isNot(equals(h3)));
    });
  });
}
