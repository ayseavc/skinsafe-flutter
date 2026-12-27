import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skinsafe/db/db_helper.dart';
import 'package:skinsafe/models/inventory_item.dart';
import 'package:skinsafe/models/product.dart';
import 'package:skinsafe/models/scan_history.dart';
import 'package:skinsafe/models/user_profile.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  group('Model toMap / fromMap serialization', () {
    test('UserProfile round-trips JSON allergies including commas', () {
      final profile = UserProfile(
        id: 1,
        skinType: 'sensitive',
        sensitivityLevel: 4,
        allergies: const [
          'Fragrance, Mix I',
          '1,2-Hexanediol',
          'Methylisothiazolinone',
        ],
      );

      final map = profile.toMap();
      expect(map['id'], 1);
      expect(map['skin_type'], 'sensitive');
      expect(map['sensitivity_level'], 4);
      expect(map['allergies'], isA<String>());
      expect(
        jsonDecode(map['allergies']! as String),
        equals(['Fragrance, Mix I', '1,2-Hexanediol', 'Methylisothiazolinone']),
      );

      final decoded = UserProfile.fromMap(map);
      expect(decoded, equals(profile));
    });

    test('UserProfile omits null id and enforces sensitivity range 1-5', () {
      final unsaved = UserProfile(
        skinType: 'dry',
        sensitivityLevel: 1,
        allergies: const [],
      );

      final map = unsaved.toMap();
      expect(map.containsKey('id'), isFalse);
      expect(UserProfile.fromMap(map), equals(unsaved));

      expect(
        () => UserProfile(
          skinType: 'dry',
          sensitivityLevel: 0,
          allergies: const [],
        ),
        throwsRangeError,
      );
      expect(
        () => UserProfile(
          skinType: 'dry',
          sensitivityLevel: 6,
          allergies: const [],
        ),
        throwsRangeError,
      );
    });

    test('Product round-trips ingredients containing commas as JSON', () {
      final product = Product(
        barcode: 'SAMPLE-COMMA-001',
        name: 'Barrier Test Serum',
        brand: 'SkinSafe Demo',
        category: 'Serum',
        ingredients: const [
          'Aqua, Purified',
          '1,2-Hexanediol',
          'PEG-100 Stearate, Glyceryl Stearate',
          'Niacinamide',
        ],
      );

      final map = product.toMap();
      expect(map['barcode'], 'SAMPLE-COMMA-001');
      expect(map['ingredients'], isA<String>());
      expect(
        jsonDecode(map['ingredients']! as String),
        equals([
          'Aqua, Purified',
          '1,2-Hexanediol',
          'PEG-100 Stearate, Glyceryl Stearate',
          'Niacinamide',
        ]),
      );

      final decoded = Product.fromMap(map);
      expect(decoded, equals(product));
      expect(decoded.ingredients.length, 4);
      expect(decoded.ingredients[0], 'Aqua, Purified');
      expect(decoded.ingredients[1], '1,2-Hexanediol');
      expect(decoded.ingredients[2], 'PEG-100 Stearate, Glyceryl Stearate');
    });

    test(
      'ScanHistory round-trips ISO 8601 date and validates score/verdict',
      () {
        final scannedAt = DateTime.utc(2026, 12, 27, 13, 45, 30, 123);
        for (final verdict in ScanHistory.validVerdicts) {
          final entry = ScanHistory(
            id: 7,
            productBarcode: 'SAMPLE-00000001',
            score: 88,
            verdict: verdict,
            scannedAt: scannedAt,
          );

          final map = entry.toMap();
          expect(map['scanned_at'], scannedAt.toIso8601String());
          expect(ScanHistory.fromMap(map), equals(entry));
        }

        expect(
          () => ScanHistory(
            productBarcode: 'SAMPLE-00000001',
            score: -1,
            verdict: 'safe',
            scannedAt: scannedAt,
          ),
          throwsRangeError,
        );
        expect(
          () => ScanHistory(
            productBarcode: 'SAMPLE-00000001',
            score: 101,
            verdict: 'safe',
            scannedAt: scannedAt,
          ),
          throwsRangeError,
        );
        expect(
          () => ScanHistory(
            productBarcode: 'SAMPLE-00000001',
            score: 50,
            verdict: 'unknown',
            scannedAt: scannedAt,
          ),
          throwsArgumentError,
        );
      },
    );

    test('InventoryItem round-trips null and non-null ISO 8601 dates', () {
      final openedAt = DateTime(2026, 10, 1, 9, 30);
      final expiryDate = DateTime(2027, 10, 1);

      final withBothDates = InventoryItem(
        id: 3,
        productBarcode: 'SAMPLE-00000001',
        openedAt: openedAt,
        expiryDate: expiryDate,
      );
      final bothMap = withBothDates.toMap();
      expect(bothMap['opened_at'], openedAt.toIso8601String());
      expect(bothMap['expiry_date'], expiryDate.toIso8601String());
      expect(InventoryItem.fromMap(bothMap), equals(withBothDates));

      final withNullDates = InventoryItem(
        id: 4,
        productBarcode: 'SAMPLE-00000002',
      );
      final nullMap = withNullDates.toMap();
      expect(nullMap.containsKey('opened_at'), isTrue);
      expect(nullMap.containsKey('expiry_date'), isTrue);
      expect(nullMap['opened_at'], isNull);
      expect(nullMap['expiry_date'], isNull);
      final decodedNulls = InventoryItem.fromMap(nullMap);
      expect(decodedNulls, equals(withNullDates));
      expect(decodedNulls.openedAt, isNull);
      expect(decodedNulls.expiryDate, isNull);

      final withOnlyOpened = InventoryItem(
        productBarcode: 'SAMPLE-00000003',
        openedAt: openedAt,
      );
      final decodedMixed = InventoryItem.fromMap(withOnlyOpened.toMap());
      expect(decodedMixed, equals(withOnlyOpened));
      expect(decodedMixed.openedAt, openedAt);
      expect(decodedMixed.expiryDate, isNull);
    });
  });

  group('DbHelper with sqflite_common_ffi', () {
    late DbHelper dbHelper;
    late Directory tempDir;
    var dbCounter = 0;

    setUp(() async {
      dbHelper = DbHelper.instance;
      tempDir = await Directory.systemTemp.createTemp('skinsafe_db_test_');
      dbCounter++;
      final dbPath = p.join(tempDir.path, 'test_$dbCounter.db');
      await dbHelper.resetForTesting(
        databasePath: dbPath,
        deleteExisting: true,
      );
    });

    tearDown(() async {
      await dbHelper.resetForTesting();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test(
      'DbHelper is a singleton named skinsafe.db with foreign keys on',
      () async {
        expect(DbHelper(), same(DbHelper.instance));
        expect(DbHelper.databaseName, 'skinsafe.db');

        final db = await dbHelper.database;
        final pragmaRows = await db.rawQuery('PRAGMA foreign_keys');
        expect(pragmaRows.single['foreign_keys'], 1);
      },
    );

    test('onCreate seeds at least 3 fictional sample products only once', () async {
      final seeded = await dbHelper.getAllProducts();
      expect(seeded.length, greaterThanOrEqualTo(3));
      for (final product in seeded) {
        expect(product.barcode, startsWith('SAMPLE-'));
      }

      // Delete one seed product, close, and reopen the same database file to
      // confirm seed data is inserted strictly in onCreate (not on every open).
      final deletedBarcode = seeded.first.barcode;
      final deletedRows = await dbHelper.deleteProduct(deletedBarcode);
      expect(deletedRows, 1);

      final dbPath = p.join(tempDir.path, 'test_$dbCounter.db');
      await dbHelper.resetForTesting(databasePath: dbPath);

      final afterReopen = await dbHelper.getAllProducts();
      expect(afterReopen.length, seeded.length - 1);
      expect(
        afterReopen.any((product) => product.barcode == deletedBarcode),
        isFalse,
      );
    });

    test('UserProfile CRUD operations work end-to-end', () async {
      expect(await dbHelper.getUserProfile(), isNull);

      final created = UserProfile(
        skinType: 'combination',
        sensitivityLevel: 3,
        allergies: const ['Parfum, Linalool', 'Alcohol Denat.'],
      );
      final insertedId = await dbHelper.insertUserProfile(created);
      expect(insertedId, greaterThan(0));

      final fetchedDefault = await dbHelper.getUserProfile();
      expect(fetchedDefault, isNotNull);
      expect(fetchedDefault!.id, insertedId);
      expect(fetchedDefault.allergies, ['Parfum, Linalool', 'Alcohol Denat.']);

      final fetchedById = await dbHelper.getUserProfile(insertedId);
      expect(fetchedById, equals(fetchedDefault));

      final updated = fetchedById!.copyWith(
        skinType: 'sensitive',
        sensitivityLevel: 5,
        allergies: const ['Parfum, Linalool'],
      );
      expect(await dbHelper.updateUserProfile(updated), 1);

      final fetchedAfterUpdate = await dbHelper.getUserProfile(insertedId);
      expect(fetchedAfterUpdate, equals(updated));

      final allProfiles = await dbHelper.getAllUserProfiles();
      expect(allProfiles, hasLength(1));

      expect(await dbHelper.deleteUserProfile(insertedId), 1);
      expect(await dbHelper.getUserProfile(insertedId), isNull);
    });

    test('Product CRUD operations preserve comma ingredients', () async {
      final product = Product(
        barcode: 'SAMPLE-CUSTOM-901',
        name: 'Custom Calm Emulsion',
        brand: 'SkinSafe Demo Lab',
        category: 'Moisturizer',
        ingredients: const [
          'Aqua, Distilled',
          '1,2-Hexanediol',
          'Centella Asiatica Extract',
        ],
      );

      await dbHelper.insertProduct(product);

      final fetched = await dbHelper.getProductByBarcode(product.barcode);
      expect(fetched, equals(product));

      final moisturizers = await dbHelper.getAllProducts(
        category: 'Moisturizer',
      );
      expect(
        moisturizers.any((item) => item.barcode == product.barcode),
        isTrue,
      );

      final updated = product.copyWith(
        name: 'Custom Calm Emulsion v2',
        ingredients: const ['Aqua, Distilled', 'Panthenol'],
      );
      expect(await dbHelper.updateProduct(updated), 1);
      expect(
        await dbHelper.getProductByBarcode(product.barcode),
        equals(updated),
      );

      expect(await dbHelper.deleteProduct(product.barcode), 1);
      expect(await dbHelper.getProductByBarcode(product.barcode), isNull);
    });

    test('ScanHistory CRUD and foreign key constraint enforcement', () async {
      final missingProductScan = ScanHistory(
        productBarcode: 'NON-EXISTENT-BARCODE',
        score: 70,
        verdict: ScanHistory.verdictCaution,
        scannedAt: DateTime.utc(2026, 12, 27, 10, 0),
      );

      await expectLater(
        dbHelper.insertScanHistory(missingProductScan),
        throwsA(isA<DatabaseException>()),
      );

      final seedBarcode = DbHelper.seedProducts.first.barcode;
      final firstTime = DateTime.utc(2026, 12, 27, 10, 0);
      final secondTime = DateTime.utc(2026, 12, 27, 12, 0);

      final id1 = await dbHelper.insertScanHistory(
        ScanHistory(
          productBarcode: seedBarcode,
          score: 92,
          verdict: ScanHistory.verdictSafe,
          scannedAt: firstTime,
        ),
      );
      final id2 = await dbHelper.insertScanHistory(
        ScanHistory(
          productBarcode: seedBarcode,
          score: 45,
          verdict: ScanHistory.verdictAvoid,
          scannedAt: secondTime,
        ),
      );

      final fetched1 = await dbHelper.getScanHistoryById(id1);
      expect(fetched1, isNotNull);
      expect(fetched1!.score, 92);
      expect(fetched1.verdict, 'safe');
      expect(fetched1.scannedAt, firstTime);

      final allHistory = await dbHelper.getAllScanHistory(
        productBarcode: seedBarcode,
      );
      expect(allHistory.map((e) => e.id), [id2, id1]);

      final updated1 = fetched1.copyWith(
        score: 68,
        verdict: ScanHistory.verdictCaution,
      );
      expect(await dbHelper.updateScanHistory(updated1), 1);
      expect(await dbHelper.getScanHistoryById(id1), equals(updated1));

      expect(await dbHelper.deleteScanHistory(id1), 1);
      expect(await dbHelper.getScanHistoryById(id1), isNull);
    });

    test('InventoryItem CRUD with null dates and foreign key cascade', () async {
      final invalidItem = InventoryItem(productBarcode: 'MISSING-BARCODE');
      await expectLater(
        dbHelper.insertInventoryItem(invalidItem),
        throwsA(isA<DatabaseException>()),
      );

      final seedBarcode = DbHelper.seedProducts.first.barcode;
      final openedAt = DateTime(2026, 11, 15, 8, 0);
      final expiryDate = DateTime(2027, 5, 15);

      final nullDateItem = InventoryItem(productBarcode: seedBarcode);
      final idNull = await dbHelper.insertInventoryItem(nullDateItem);

      final fetchedNull = await dbHelper.getInventoryItemById(idNull);
      expect(fetchedNull, isNotNull);
      expect(fetchedNull!.openedAt, isNull);
      expect(fetchedNull.expiryDate, isNull);

      // Update from null dates to concrete dates, then clear one back to null.
      final withDates = fetchedNull.copyWith(
        openedAt: openedAt,
        expiryDate: expiryDate,
      );
      expect(await dbHelper.updateInventoryItem(withDates), 1);
      expect(await dbHelper.getInventoryItemById(idNull), equals(withDates));

      final clearedOpened = withDates.copyWith(clearOpenedAt: true);
      expect(await dbHelper.updateInventoryItem(clearedOpened), 1);
      final fetchedCleared = await dbHelper.getInventoryItemById(idNull);
      expect(fetchedCleared!.openedAt, isNull);
      expect(fetchedCleared.expiryDate, expiryDate);

      final allItems = await dbHelper.getAllInventoryItems(
        productBarcode: seedBarcode,
      );
      expect(allItems, hasLength(1));

      // Verify deleting the parent product cascades to inventory_items & scan_history.
      await dbHelper.insertScanHistory(
        ScanHistory(
          productBarcode: seedBarcode,
          score: 80,
          verdict: ScanHistory.verdictSafe,
          scannedAt: DateTime.utc(2026, 12, 27),
        ),
      );
      expect(await dbHelper.deleteProduct(seedBarcode), 1);
      expect(await dbHelper.getInventoryItemById(idNull), isNull);
      expect(
        await dbHelper.getAllScanHistory(productBarcode: seedBarcode),
        isEmpty,
      );
    });
  });
}
