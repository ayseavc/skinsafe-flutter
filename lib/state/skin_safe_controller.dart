import 'package:flutter/foundation.dart';

import '../db/db_helper.dart';
import '../models/analysis_result.dart';
import '../models/inventory_item.dart';
import '../models/product.dart';
import '../models/scan_history.dart';
import '../models/user_profile.dart';
import '../services/analysis_engine.dart';

/// Shared application controller coordinating SQLite persistence and
/// [AnalysisEngine] evaluations across all tabs.
class SkinSafeController extends ChangeNotifier {
  SkinSafeController({
    DbHelper? dbHelper,
    AnalysisEngine? analysisEngine,
    DateTime Function()? nowProvider,
  }) : _dbHelper = dbHelper ?? DbHelper.instance,
       _analysisEngine = analysisEngine ?? const AnalysisEngine(),
       _nowProvider = nowProvider ?? DateTime.now;

  final DbHelper _dbHelper;
  final AnalysisEngine _analysisEngine;
  final DateTime Function() _nowProvider;

  static final UserProfile defaultProfile = UserProfile(
    skinType: 'Normal',
    sensitivityLevel: 3,
    allergies: const [],
  );

  bool _isLoading = false;
  bool _hasSavedProfile = false;
  String? _errorMessage;

  UserProfile _profile = defaultProfile;
  List<Product> _products = const [];
  List<ScanHistory> _scanHistory = const [];
  List<InventoryItem> _inventoryItems = const [];

  bool get isLoading => _isLoading;
  bool get hasSavedProfile => _hasSavedProfile;
  String? get errorMessage => _errorMessage;

  UserProfile get profile => _profile;
  List<Product> get products => _products;
  List<ScanHistory> get scanHistory => _scanHistory;
  List<InventoryItem> get inventoryItems => _inventoryItems;

  AnalysisEngine get analysisEngine => _analysisEngine;
  DateTime get now => _nowProvider();

  /// Looks up a loaded product by [barcode], or returns `null`.
  Product? findCachedProduct(String barcode) {
    for (final product in _products) {
      if (product.barcode == barcode) {
        return product;
      }
    }
    return null;
  }

  /// Loads profile, products, scan history, and inventory items from SQLite.
  Future<void> loadAll() async {
    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    try {
      final results = await Future.wait([
        _dbHelper.getUserProfile(),
        _dbHelper.getAllProducts(),
        _dbHelper.getAllScanHistory(),
        _dbHelper.getAllInventoryItems(),
      ]);

      final loadedProfile = results[0] as UserProfile?;
      _hasSavedProfile = loadedProfile != null;
      _profile = loadedProfile ?? defaultProfile;
      _products = List<Product>.unmodifiable(results[1] as List<Product>);
      _scanHistory = List<ScanHistory>.unmodifiable(
        results[2] as List<ScanHistory>,
      );
      _inventoryItems = List<InventoryItem>.unmodifiable(
        results[3] as List<InventoryItem>,
      );
    } catch (error) {
      _errorMessage = 'Veriler yüklenirken hata oluştu: $error';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Runs [AnalysisEngine.analyzeProduct] using the active [profile].
  AnalysisResult analyzeProduct(Product product) {
    return _analysisEngine.analyzeProduct(product: product, profile: _profile);
  }

  /// Evaluates shelf-life status for [item] at the controller's current time.
  ExpiryEvaluation evaluateInventoryItem(InventoryItem item, {int? paoMonths}) {
    return _analysisEngine.evaluateInventoryItem(
      item,
      now: _nowProvider(),
      paoMonths: paoMonths,
    );
  }

  /// Looks up a product in SQLite by [barcode], trimming surrounding spaces.
  Future<Product?> findProductByBarcode(String barcode) async {
    final trimmed = barcode.trim();
    if (trimmed.isEmpty) {
      return null;
    }
    final cached = findCachedProduct(trimmed);
    if (cached != null) {
      return cached;
    }
    return _dbHelper.getProductByBarcode(trimmed);
  }

  /// Inserts or replaces a product in SQLite and refreshes cached products.
  Future<void> saveProduct(Product product) async {
    await _dbHelper.upsertProduct(product);
    _products = List<Product>.unmodifiable(await _dbHelper.getAllProducts());
    notifyListeners();
  }

  /// Saves [profile] to SQLite (inserting on first save, updating afterwards).
  Future<UserProfile> saveProfile(UserProfile nextProfile) async {
    final existingId = _profile.id;
    final UserProfile saved;
    if (existingId != null) {
      final toUpdate = nextProfile.copyWith(id: existingId);
      await _dbHelper.updateUserProfile(toUpdate);
      saved = toUpdate;
    } else {
      final insertedId = await _dbHelper.insertUserProfile(nextProfile);
      saved = nextProfile.copyWith(id: insertedId);
    }

    _profile = saved;
    _hasSavedProfile = true;
    notifyListeners();
    return saved;
  }

  /// Inserts a [ScanHistory] record for [product] and [result].
  Future<ScanHistory> recordScan({
    required Product product,
    required AnalysisResult result,
  }) async {
    final entry = ScanHistory(
      productBarcode: product.barcode,
      score: result.score,
      verdict: result.verdict.scanHistoryVerdict,
      scannedAt: _nowProvider(),
    );
    final insertedId = await _dbHelper.insertScanHistory(entry);
    final savedEntry = entry.copyWith(id: insertedId);
    _scanHistory = List<ScanHistory>.unmodifiable(
      await _dbHelper.getAllScanHistory(),
    );
    notifyListeners();
    return savedEntry;
  }

  /// Deletes a [ScanHistory] entry by [id].
  Future<void> deleteScanHistory(int id) async {
    await _dbHelper.deleteScanHistory(id);
    _scanHistory = List<ScanHistory>.unmodifiable(
      await _dbHelper.getAllScanHistory(),
    );
    notifyListeners();
  }

  /// Adds an [InventoryItem] to SQLite and refreshes cached items.
  Future<InventoryItem> addInventoryItem({
    required String productBarcode,
    DateTime? openedAt,
    DateTime? expiryDate,
  }) async {
    final item = InventoryItem(
      productBarcode: productBarcode,
      openedAt: openedAt,
      expiryDate: expiryDate,
    );
    final id = await _dbHelper.insertInventoryItem(item);
    final saved = item.copyWith(id: id);
    _inventoryItems = List<InventoryItem>.unmodifiable(
      await _dbHelper.getAllInventoryItems(),
    );
    notifyListeners();
    return saved;
  }

  /// Updates an existing [InventoryItem] in SQLite and refreshes cached items.
  Future<void> updateInventoryItem(InventoryItem item) async {
    await _dbHelper.updateInventoryItem(item);
    _inventoryItems = List<InventoryItem>.unmodifiable(
      await _dbHelper.getAllInventoryItems(),
    );
    notifyListeners();
  }

  /// Deletes an [InventoryItem] by [id] and refreshes cached items.
  Future<void> deleteInventoryItem(int id) async {
    await _dbHelper.deleteInventoryItem(id);
    _inventoryItems = List<InventoryItem>.unmodifiable(
      await _dbHelper.getAllInventoryItems(),
    );
    notifyListeners();
  }
}
