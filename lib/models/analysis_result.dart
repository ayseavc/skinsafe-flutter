import 'model_serialization.dart';

/// Risk classification assigned to a single cosmetic ingredient.
enum IngredientRiskLevel {
  safe,
  caution,
  risk;

  /// Human-readable Turkish label for UI display.
  String get labelTr {
    switch (this) {
      case IngredientRiskLevel.safe:
        return 'Güvenli';
      case IngredientRiskLevel.caution:
        return 'Dikkat';
      case IngredientRiskLevel.risk:
        return 'Riskli';
    }
  }
}

/// Overall compatibility decision for a product against a user's profile.
enum AnalysisVerdict {
  suitable,
  caution,
  avoid;

  /// Maps this verdict to the database `ScanHistory.verdict` value.
  String get scanHistoryVerdict {
    switch (this) {
      case AnalysisVerdict.suitable:
        return 'safe';
      case AnalysisVerdict.caution:
        return 'caution';
      case AnalysisVerdict.avoid:
        return 'avoid';
    }
  }

  /// Human-readable Turkish label for UI display.
  String get labelTr {
    switch (this) {
      case AnalysisVerdict.suitable:
        return 'Uygun';
      case AnalysisVerdict.caution:
        return 'Dikkatli Kullanım';
      case AnalysisVerdict.avoid:
        return 'Kaçınılmalı';
    }
  }
}

/// Shelf-life / PAO warning status for an inventory item.
enum ExpiryStatus {
  ok,
  expiringSoon,
  expired;

  /// Human-readable Turkish label for UI display.
  String get labelTr {
    switch (this) {
      case ExpiryStatus.ok:
        return 'Uygun';
      case ExpiryStatus.expiringSoon:
        return 'SKT Yaklaşıyor';
      case ExpiryStatus.expired:
        return 'Süresi Dolmuş';
    }
  }
}

/// Per-ingredient classification details produced by the analysis engine.
class IngredientAssessment {
  const IngredientAssessment({
    required this.ingredient,
    required this.level,
    required this.reason,
    this.matchedAllergy,
    this.categoryTag,
  });

  final String ingredient;
  final IngredientRiskLevel level;
  final String reason;
  final String? matchedAllergy;
  final String? categoryTag;

  bool get isAllergenMatch => matchedAllergy != null;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is IngredientAssessment &&
        other.ingredient == ingredient &&
        other.level == level &&
        other.reason == reason &&
        other.matchedAllergy == matchedAllergy &&
        other.categoryTag == categoryTag;
  }

  @override
  int get hashCode =>
      Object.hash(ingredient, level, reason, matchedAllergy, categoryTag);

  @override
  String toString() {
    return 'IngredientAssessment(ingredient: $ingredient, level: ${level.name}, '
        'matchedAllergy: $matchedAllergy, categoryTag: $categoryTag)';
  }
}

/// Complete compatibility report for a product evaluated against a user profile.
class AnalysisResult {
  AnalysisResult({
    required this.score,
    required this.verdict,
    required List<IngredientAssessment> ingredientAssessments,
    required List<String> allergyWarnings,
    required this.summary,
  }) : ingredientAssessments = List<IngredientAssessment>.unmodifiable(
         ingredientAssessments,
       ),
       allergyWarnings = List<String>.unmodifiable(allergyWarnings) {
    RangeError.checkValueInInterval(score, 0, 100, 'score');
  }

  final int score;
  final AnalysisVerdict verdict;
  final List<IngredientAssessment> ingredientAssessments;
  final List<String> allergyWarnings;
  final String summary;

  bool get hasAllergyWarning => allergyWarnings.isNotEmpty;

  List<IngredientAssessment> get safeAssessments =>
      _filterByLevel(IngredientRiskLevel.safe);

  List<IngredientAssessment> get cautionAssessments =>
      _filterByLevel(IngredientRiskLevel.caution);

  List<IngredientAssessment> get riskAssessments =>
      _filterByLevel(IngredientRiskLevel.risk);

  List<String> get safeIngredients =>
      safeAssessments.map((item) => item.ingredient).toList(growable: false);

  List<String> get cautionIngredients =>
      cautionAssessments.map((item) => item.ingredient).toList(growable: false);

  List<String> get riskIngredients =>
      riskAssessments.map((item) => item.ingredient).toList(growable: false);

  List<IngredientAssessment> _filterByLevel(IngredientRiskLevel level) {
    return ingredientAssessments
        .where((item) => item.level == level)
        .toList(growable: false);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is AnalysisResult &&
        other.score == score &&
        other.verdict == verdict &&
        _assessmentsEqual(other.ingredientAssessments, ingredientAssessments) &&
        stringListsEqual(other.allergyWarnings, allergyWarnings) &&
        other.summary == summary;
  }

  @override
  int get hashCode => Object.hash(
    score,
    verdict,
    Object.hashAll(ingredientAssessments),
    Object.hashAll(allergyWarnings),
    summary,
  );

  @override
  String toString() {
    return 'AnalysisResult(score: $score, verdict: ${verdict.name}, '
        'allergyWarnings: ${allergyWarnings.length}, summary: $summary)';
  }
}

/// Expiry and PAO evaluation snapshot for an inventory item.
class ExpiryEvaluation {
  const ExpiryEvaluation({
    required this.effectiveExpiryDate,
    required this.paoExpiryDate,
    required this.remainingDays,
    required this.remainingMonths,
    required this.isExpired,
    required this.isOpened,
    required this.daysSinceOpened,
    required this.status,
    required this.summary,
  });

  final DateTime? effectiveExpiryDate;
  final DateTime? paoExpiryDate;
  final int? remainingDays;
  final int? remainingMonths;
  final bool isExpired;
  final bool isOpened;
  final int? daysSinceOpened;
  final ExpiryStatus status;
  final String summary;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    return other is ExpiryEvaluation &&
        other.effectiveExpiryDate == effectiveExpiryDate &&
        other.paoExpiryDate == paoExpiryDate &&
        other.remainingDays == remainingDays &&
        other.remainingMonths == remainingMonths &&
        other.isExpired == isExpired &&
        other.isOpened == isOpened &&
        other.daysSinceOpened == daysSinceOpened &&
        other.status == status &&
        other.summary == summary;
  }

  @override
  int get hashCode => Object.hash(
    effectiveExpiryDate,
    paoExpiryDate,
    remainingDays,
    remainingMonths,
    isExpired,
    isOpened,
    daysSinceOpened,
    status,
    summary,
  );

  @override
  String toString() {
    return 'ExpiryEvaluation(status: ${status.name}, isExpired: $isExpired, '
        'remainingDays: $remainingDays, remainingMonths: $remainingMonths)';
  }
}

bool _assessmentsEqual(
  List<IngredientAssessment> a,
  List<IngredientAssessment> b,
) {
  if (identical(a, b)) {
    return true;
  }
  if (a.length != b.length) {
    return false;
  }
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) {
      return false;
    }
  }
  return true;
}
