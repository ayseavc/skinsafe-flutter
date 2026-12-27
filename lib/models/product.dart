import 'model_serialization.dart';

/// Represents a skincare or cosmetic product identified by its [barcode].
class Product {
  /// Creates a [Product] and validates that [barcode] is non-empty.
  Product({
    required this.barcode,
    required this.name,
    required this.brand,
    required this.category,
    required List<String> ingredients,
  }) : ingredients = List<String>.unmodifiable(ingredients) {
    if (barcode.trim().isEmpty) {
      throw ArgumentError.value(
        barcode,
        'barcode',
        'Product barcode cannot be empty.',
      );
    }
  }

  final String barcode;
  final String name;
  final String brand;
  final String category;
  final List<String> ingredients;

  /// Deserializes a [Product] from a SQLite row map.
  factory Product.fromMap(Map<String, Object?> map) {
    return Product(
      barcode: readRequiredString(map, 'barcode'),
      name: readRequiredString(map, 'name'),
      brand: readRequiredString(map, 'brand'),
      category: readRequiredString(map, 'category'),
      ingredients: decodeStringList(
        map['ingredients'],
        fieldName: 'ingredients',
      ),
    );
  }

  /// Serializes this product into a SQLite row map.
  Map<String, Object?> toMap() {
    return {
      'barcode': barcode,
      'name': name,
      'brand': brand,
      'category': category,
      'ingredients': encodeStringList(ingredients),
    };
  }

  /// Returns a copy of this product with the given fields updated.
  Product copyWith({
    String? barcode,
    String? name,
    String? brand,
    String? category,
    List<String>? ingredients,
  }) {
    return Product(
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      brand: brand ?? this.brand,
      category: category ?? this.category,
      ingredients: ingredients ?? this.ingredients,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is Product &&
        other.barcode == barcode &&
        other.name == name &&
        other.brand == brand &&
        other.category == category &&
        stringListsEqual(other.ingredients, ingredients);
  }

  @override
  int get hashCode =>
      Object.hash(barcode, name, brand, category, Object.hashAll(ingredients));

  @override
  String toString() {
    return 'Product(barcode: $barcode, name: $name, brand: $brand, '
        'category: $category, ingredients: $ingredients)';
  }
}
