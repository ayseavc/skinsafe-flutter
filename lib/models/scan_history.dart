import 'model_serialization.dart';

/// Represents a recorded product safety scan in the user's history.
class ScanHistory {
  /// Creates a [ScanHistory] entry and validates [score] (0-100) and [verdict].
  ScanHistory({
    this.id,
    required this.productBarcode,
    required this.score,
    required this.verdict,
    required this.scannedAt,
  }) {
    if (productBarcode.trim().isEmpty) {
      throw ArgumentError.value(
        productBarcode,
        'productBarcode',
        'Product barcode cannot be empty.',
      );
    }
    RangeError.checkValueInInterval(score, minScore, maxScore, 'score');
    if (!validVerdicts.contains(verdict)) {
      throw ArgumentError.value(
        verdict,
        'verdict',
        'Verdict must be one of: ${validVerdicts.join(', ')}.',
      );
    }
  }

  static const int minScore = 0;
  static const int maxScore = 100;

  static const String verdictSafe = 'safe';
  static const String verdictCaution = 'caution';
  static const String verdictAvoid = 'avoid';
  static const Set<String> validVerdicts = {
    verdictSafe,
    verdictCaution,
    verdictAvoid,
  };

  final int? id;
  final String productBarcode;
  final int score;
  final String verdict;
  final DateTime scannedAt;

  /// Deserializes a [ScanHistory] entry from a SQLite row map.
  factory ScanHistory.fromMap(Map<String, Object?> map) {
    return ScanHistory(
      id: readOptionalInt(map, 'id'),
      productBarcode: readRequiredString(map, 'product_barcode'),
      score: readRequiredInt(map, 'score'),
      verdict: readRequiredString(map, 'verdict'),
      scannedAt: parseIsoDateTime(map['scanned_at'], fieldName: 'scanned_at'),
    );
  }

  /// Serializes this scan entry into a SQLite row map.
  Map<String, Object?> toMap() {
    return {
      if (id != null) 'id': id,
      'product_barcode': productBarcode,
      'score': score,
      'verdict': verdict,
      'scanned_at': scannedAt.toIso8601String(),
    };
  }

  /// Returns a copy of this scan entry with the given fields updated.
  ScanHistory copyWith({
    int? id,
    String? productBarcode,
    int? score,
    String? verdict,
    DateTime? scannedAt,
  }) {
    return ScanHistory(
      id: id ?? this.id,
      productBarcode: productBarcode ?? this.productBarcode,
      score: score ?? this.score,
      verdict: verdict ?? this.verdict,
      scannedAt: scannedAt ?? this.scannedAt,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ScanHistory &&
        other.id == id &&
        other.productBarcode == productBarcode &&
        other.score == score &&
        other.verdict == verdict &&
        other.scannedAt == scannedAt;
  }

  @override
  int get hashCode =>
      Object.hash(id, productBarcode, score, verdict, scannedAt);

  @override
  String toString() {
    return 'ScanHistory(id: $id, productBarcode: $productBarcode, '
        'score: $score, verdict: $verdict, scannedAt: $scannedAt)';
  }
}
