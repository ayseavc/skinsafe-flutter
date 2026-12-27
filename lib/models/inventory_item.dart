import 'model_serialization.dart';

/// Represents a product item tracked in the user's personal inventory.
class InventoryItem {
  /// Creates an [InventoryItem] linked to a product by [productBarcode].
  InventoryItem({
    this.id,
    required this.productBarcode,
    this.openedAt,
    this.expiryDate,
  }) {
    if (productBarcode.trim().isEmpty) {
      throw ArgumentError.value(
        productBarcode,
        'productBarcode',
        'Product barcode cannot be empty.',
      );
    }
  }

  final int? id;
  final String productBarcode;
  final DateTime? openedAt;
  final DateTime? expiryDate;

  /// Deserializes an [InventoryItem] from a SQLite row map.
  factory InventoryItem.fromMap(Map<String, Object?> map) {
    return InventoryItem(
      id: readOptionalInt(map, 'id'),
      productBarcode: readRequiredString(map, 'product_barcode'),
      openedAt: parseNullableIsoDateTime(
        map['opened_at'],
        fieldName: 'opened_at',
      ),
      expiryDate: parseNullableIsoDateTime(
        map['expiry_date'],
        fieldName: 'expiry_date',
      ),
    );
  }

  /// Serializes this inventory item into a SQLite row map.
  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'product_barcode': productBarcode,
      'opened_at': openedAt?.toIso8601String(),
      'expiry_date': expiryDate?.toIso8601String(),
    };
  }

  /// Returns a copy of this inventory item with the given fields updated.
  ///
  /// Pass [clearOpenedAt] or [clearExpiryDate] as `true` to reset nullable
  /// date fields to `null`.
  InventoryItem copyWith({
    int? id,
    String? productBarcode,
    DateTime? openedAt,
    DateTime? expiryDate,
    bool clearOpenedAt = false,
    bool clearExpiryDate = false,
  }) {
    return InventoryItem(
      id: id ?? this.id,
      productBarcode: productBarcode ?? this.productBarcode,
      openedAt: clearOpenedAt ? null : (openedAt ?? this.openedAt),
      expiryDate: clearExpiryDate ? null : (expiryDate ?? this.expiryDate),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is InventoryItem &&
        other.id == id &&
        other.productBarcode == productBarcode &&
        other.openedAt == openedAt &&
        other.expiryDate == expiryDate;
  }

  @override
  int get hashCode => Object.hash(id, productBarcode, openedAt, expiryDate);

  @override
  String toString() {
    return 'InventoryItem(id: $id, productBarcode: $productBarcode, '
        'openedAt: $openedAt, expiryDate: $expiryDate)';
  }
}
