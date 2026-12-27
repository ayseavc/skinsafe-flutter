import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';

import '../models/inventory_item.dart';
import '../models/product.dart';
import '../models/scan_history.dart';
import '../models/user_profile.dart';

/// Singleton SQLite helper managing the `skinsafe.db` schema and CRUD access.
class DbHelper {
  DbHelper._internal();

  /// Shared singleton instance of [DbHelper].
  static final DbHelper instance = DbHelper._internal();

  /// Returns the shared singleton instance of [DbHelper].
  factory DbHelper() => instance;

  static const String databaseName = 'skinsafe.db';
  static const int databaseVersion = 1;

  static const String tableUserProfiles = 'user_profiles';
  static const String tableProducts = 'products';
  static const String tableScanHistory = 'scan_history';
  static const String tableInventoryItems = 'inventory_items';

  /// Sample fictional products seeded strictly when the database is created.
  static final List<Product> seedProducts = List<Product>.unmodifiable([
    Product(
      barcode: 'SAMPLE-00000001',
      name: 'Sample Gentle Cloud Cleanser',
      brand: 'SkinSafe Demo Lab',
      category: 'Cleanser',
      ingredients: [
        'Aqua',
        'Glycerin',
        '1,2-Hexanediol',
        'Panthenol',
        'Allantoin',
      ],
    ),
    Product(
      barcode: 'SAMPLE-00000002',
      name: 'Sample Barrier Repair Cream',
      brand: 'SkinSafe Demo Lab',
      category: 'Moisturizer',
      ingredients: [
        'Aqua',
        'Butyrospermum Parkii Butter',
        'Ceramide NP',
        'Niacinamide',
        'Squalane',
      ],
    ),
    Product(
      barcode: 'SAMPLE-00000003',
      name: 'Sample Botanical Glow Serum',
      brand: 'Botanica Example Co.',
      category: 'Serum',
      ingredients: [
        'Aqua',
        'Ascorbic Acid',
        'Propylene Glycol',
        'Citrus Aurantium Dulcis Peel Oil',
        'Parfum',
      ],
    ),
    Product(
      barcode: 'SAMPLE-00000004',
      name: 'Sample Daily Mineral Shield SPF 50',
      brand: 'Solara Test Studio',
      category: 'Sunscreen',
      ingredients: [
        'Aqua',
        'Zinc Oxide',
        'Caprylic/Capric Triglyceride',
        'Tocopherol',
        'Bisabolol',
      ],
    ),
  ]);

  Database? _database;
  Future<Database>? _initFuture;
  String? _databasePathOverride;

  /// Returns the lazily initialized SQLite [Database] instance.
  Future<Database> get database {
    final existing = _database;
    if (existing != null && existing.isOpen) {
      return Future<Database>.value(existing);
    }
    return _initFuture ??= _openDatabase();
  }

  Future<Database> _openDatabase() async {
    try {
      final path =
          _databasePathOverride ?? join(await getDatabasesPath(), databaseName);
      final db = await openDatabase(
        path,
        version: databaseVersion,
        onConfigure: _onConfigure,
        onCreate: _onCreate,
      );
      _database = db;
      return db;
    } finally {
      _initFuture = null;
    }
  }

  Future<void> _onConfigure(Database db) async {
    // SQLite disables foreign key enforcement per connection unless enabled here.
    await db.execute('PRAGMA foreign_keys = ON');
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $tableUserProfiles (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        skin_type TEXT NOT NULL,
        sensitivity_level INTEGER NOT NULL
          CHECK (sensitivity_level BETWEEN ${UserProfile.minSensitivityLevel} AND ${UserProfile.maxSensitivityLevel}),
        allergies TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableProducts (
        barcode TEXT PRIMARY KEY,
        name TEXT NOT NULL,
        brand TEXT NOT NULL,
        category TEXT NOT NULL,
        ingredients TEXT NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableScanHistory (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_barcode TEXT NOT NULL,
        score INTEGER NOT NULL
          CHECK (score BETWEEN ${ScanHistory.minScore} AND ${ScanHistory.maxScore}),
        verdict TEXT NOT NULL
          CHECK (verdict IN ('${ScanHistory.verdictSafe}', '${ScanHistory.verdictCaution}', '${ScanHistory.verdictAvoid}')),
        scanned_at TEXT NOT NULL,
        FOREIGN KEY (product_barcode)
          REFERENCES $tableProducts (barcode)
          ON DELETE CASCADE
          ON UPDATE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE $tableInventoryItems (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        product_barcode TEXT NOT NULL,
        opened_at TEXT,
        expiry_date TEXT,
        FOREIGN KEY (product_barcode)
          REFERENCES $tableProducts (barcode)
          ON DELETE CASCADE
          ON UPDATE CASCADE
      )
    ''');

    await db.execute(
      'CREATE INDEX idx_scan_history_barcode ON $tableScanHistory (product_barcode)',
    );
    await db.execute(
      'CREATE INDEX idx_inventory_items_barcode ON $tableInventoryItems (product_barcode)',
    );

    final batch = db.batch();
    for (final product in seedProducts) {
      batch.insert(tableProducts, product.toMap());
    }
    await batch.commit(noResult: true);
  }

  /// Closes the open database connection if present.
  Future<void> close() async {
    final pending = _initFuture;
    if (pending != null) {
      final db = await pending;
      if (db.isOpen) {
        await db.close();
      }
    } else {
      final db = _database;
      if (db != null && db.isOpen) {
        await db.close();
      }
    }
    _database = null;
    _initFuture = null;
  }

  /// Resets the singleton connection and optionally overrides the database path
  /// for isolated tests.
  @visibleForTesting
  Future<void> resetForTesting({
    String? databasePath,
    bool deleteExisting = false,
  }) async {
    await close();
    _databasePathOverride = databasePath;
    if (deleteExisting &&
        databasePath != null &&
        databasePath != inMemoryDatabasePath) {
      await deleteDatabase(databasePath);
    }
  }

  // ---------------------------------------------------------------------------
  // UserProfile CRUD
  // ---------------------------------------------------------------------------

  /// Inserts a [UserProfile] and returns the generated row id.
  Future<int> insertUserProfile(UserProfile profile) async {
    final db = await database;
    return db.insert(tableUserProfiles, profile.toMap());
  }

  /// Returns a [UserProfile] by [id], or the first stored profile if [id] is
  /// omitted.
  Future<UserProfile?> getUserProfile([int? id]) async {
    final db = await database;
    final rows = await db.query(
      tableUserProfiles,
      where: id != null ? 'id = ?' : null,
      whereArgs: id != null ? [id] : null,
      orderBy: 'id ASC',
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return UserProfile.fromMap(rows.first);
  }

  /// Returns all stored [UserProfile] records ordered by id ascending.
  Future<List<UserProfile>> getAllUserProfiles() {
    return _queryAll(tableUserProfiles, UserProfile.fromMap, orderBy: 'id ASC');
  }

  /// Updates an existing [UserProfile] matched by [UserProfile.id].
  Future<int> updateUserProfile(UserProfile profile) {
    return _updateByKey(
      tableUserProfiles,
      'id',
      profile.id,
      profile.toMap(),
      missingKeyMessage: 'UserProfile.id is required for update.',
    );
  }

  /// Deletes the [UserProfile] with the given [id].
  Future<int> deleteUserProfile(int id) {
    return _deleteByKey(tableUserProfiles, 'id', id);
  }

  // ---------------------------------------------------------------------------
  // Product CRUD
  // ---------------------------------------------------------------------------

  /// Inserts a [Product] and returns its SQLite rowid.
  Future<int> insertProduct(
    Product product, {
    ConflictAlgorithm conflictAlgorithm = ConflictAlgorithm.abort,
  }) async {
    final db = await database;
    return db.insert(
      tableProducts,
      product.toMap(),
      conflictAlgorithm: conflictAlgorithm,
    );
  }

  /// Inserts or replaces a [Product] keyed by [Product.barcode].
  Future<int> upsertProduct(Product product) {
    return insertProduct(product, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Returns the [Product] matching [barcode], or `null` if not found.
  Future<Product?> getProductByBarcode(String barcode) {
    return _querySingle(tableProducts, 'barcode', barcode, Product.fromMap);
  }

  /// Returns all products, optionally filtered by [category].
  Future<List<Product>> getAllProducts({String? category}) {
    return _queryAll(
      tableProducts,
      Product.fromMap,
      where: category != null ? 'category = ?' : null,
      whereArgs: category != null ? [category] : null,
      orderBy: 'name ASC',
    );
  }

  /// Updates an existing [Product] matched by [Product.barcode].
  Future<int> updateProduct(Product product) {
    return _updateByKey(
      tableProducts,
      'barcode',
      product.barcode,
      product.toMap(),
      missingKeyMessage: 'Product.barcode is required for update.',
    );
  }

  /// Deletes the [Product] matching [barcode] (and cascaded child rows).
  Future<int> deleteProduct(String barcode) {
    return _deleteByKey(tableProducts, 'barcode', barcode);
  }

  // ---------------------------------------------------------------------------
  // ScanHistory CRUD
  // ---------------------------------------------------------------------------

  /// Inserts a [ScanHistory] entry and returns the generated row id.
  Future<int> insertScanHistory(ScanHistory entry) async {
    final db = await database;
    return db.insert(tableScanHistory, entry.toMap());
  }

  /// Returns the [ScanHistory] entry matching [id], or `null` if not found.
  Future<ScanHistory?> getScanHistoryById(int id) {
    return _querySingle(tableScanHistory, 'id', id, ScanHistory.fromMap);
  }

  /// Returns all [ScanHistory] entries ordered newest first, optionally
  /// filtered by [productBarcode].
  Future<List<ScanHistory>> getAllScanHistory({String? productBarcode}) {
    return _queryAll(
      tableScanHistory,
      ScanHistory.fromMap,
      where: productBarcode != null ? 'product_barcode = ?' : null,
      whereArgs: productBarcode != null ? [productBarcode] : null,
      orderBy: 'scanned_at DESC, id DESC',
    );
  }

  /// Updates an existing [ScanHistory] entry matched by [ScanHistory.id].
  Future<int> updateScanHistory(ScanHistory entry) {
    return _updateByKey(
      tableScanHistory,
      'id',
      entry.id,
      entry.toMap(),
      missingKeyMessage: 'ScanHistory.id is required for update.',
    );
  }

  /// Deletes the [ScanHistory] entry with the given [id].
  Future<int> deleteScanHistory(int id) {
    return _deleteByKey(tableScanHistory, 'id', id);
  }

  // ---------------------------------------------------------------------------
  // InventoryItem CRUD
  // ---------------------------------------------------------------------------

  /// Inserts an [InventoryItem] and returns the generated row id.
  Future<int> insertInventoryItem(InventoryItem item) async {
    final db = await database;
    return db.insert(tableInventoryItems, item.toMap());
  }

  /// Returns the [InventoryItem] matching [id], or `null` if not found.
  Future<InventoryItem?> getInventoryItemById(int id) {
    return _querySingle(tableInventoryItems, 'id', id, InventoryItem.fromMap);
  }

  /// Returns all [InventoryItem] records, optionally filtered by
  /// [productBarcode].
  Future<List<InventoryItem>> getAllInventoryItems({String? productBarcode}) {
    return _queryAll(
      tableInventoryItems,
      InventoryItem.fromMap,
      where: productBarcode != null ? 'product_barcode = ?' : null,
      whereArgs: productBarcode != null ? [productBarcode] : null,
      orderBy: 'id DESC',
    );
  }

  /// Updates an existing [InventoryItem] matched by [InventoryItem.id].
  Future<int> updateInventoryItem(InventoryItem item) {
    return _updateByKey(
      tableInventoryItems,
      'id',
      item.id,
      item.toMap(),
      missingKeyMessage: 'InventoryItem.id is required for update.',
    );
  }

  /// Deletes the [InventoryItem] with the given [id].
  Future<int> deleteInventoryItem(int id) {
    return _deleteByKey(tableInventoryItems, 'id', id);
  }

  // ---------------------------------------------------------------------------
  // Shared internal query/mutation helpers
  // ---------------------------------------------------------------------------

  Future<T?> _querySingle<T>(
    String table,
    String keyColumn,
    Object keyValue,
    T Function(Map<String, Object?>) fromMap,
  ) async {
    final db = await database;
    final rows = await db.query(
      table,
      where: '$keyColumn = ?',
      whereArgs: [keyValue],
      limit: 1,
    );
    if (rows.isEmpty) {
      return null;
    }
    return fromMap(rows.first);
  }

  Future<List<T>> _queryAll<T>(
    String table,
    T Function(Map<String, Object?>) fromMap, {
    String? where,
    List<Object?>? whereArgs,
    String? orderBy,
  }) async {
    final db = await database;
    final rows = await db.query(
      table,
      where: where,
      whereArgs: whereArgs,
      orderBy: orderBy,
    );
    return rows.map(fromMap).toList();
  }

  Future<int> _updateByKey(
    String table,
    String keyColumn,
    Object? keyValue,
    Map<String, Object?> values, {
    required String missingKeyMessage,
  }) async {
    if (keyValue == null) {
      throw ArgumentError(missingKeyMessage);
    }
    final db = await database;
    return db.update(
      table,
      values,
      where: '$keyColumn = ?',
      whereArgs: [keyValue],
    );
  }

  Future<int> _deleteByKey(
    String table,
    String keyColumn,
    Object keyValue,
  ) async {
    final db = await database;
    return db.delete(table, where: '$keyColumn = ?', whereArgs: [keyValue]);
  }
}
