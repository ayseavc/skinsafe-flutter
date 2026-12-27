import 'dart:math' as math;

import '../models/analysis_result.dart';
import '../models/inventory_item.dart';
import '../models/product.dart';
import '../models/user_profile.dart';

enum _NormalizedSkinType { normal, dry, oily, combination, sensitive, acne }

class _IngredientRule {
  const _IngredientRule({
    required this.categoryTag,
    required this.keywords,
    required this.evaluate,
    this.excludedKeywords = const [],
  });

  final String categoryTag;
  final List<String> keywords;
  final List<String> excludedKeywords;
  final ({IngredientRiskLevel level, String reason}) Function(
    _NormalizedSkinType skinType,
    int sensitivityLevel,
  )
  evaluate;
}

/// Pure rule-based ingredient analysis and shelf-life/PAO calculation engine.
class AnalysisEngine {
  const AnalysisEngine();

  /// Default number of days before expiry when an item is flagged as
  /// [ExpiryStatus.expiringSoon].
  static const int defaultExpiringSoonDays = 30;

  // ---------------------------------------------------------------------------
  // Product & Ingredient Compatibility Analysis
  // ---------------------------------------------------------------------------

  /// Analyzes [product] ingredients against [profile] and returns a 0-100
  /// compatibility score, verdict, allergy warnings, and a Turkish summary.
  AnalysisResult analyzeProduct({
    required Product product,
    required UserProfile profile,
  }) {
    if (product.ingredients.isEmpty) {
      return AnalysisResult(
        score: 50,
        verdict: AnalysisVerdict.caution,
        ingredientAssessments: const [],
        allergyWarnings: const [],
        summary: 'Ürün içerik listesi boş olduğu için tam uyumluluk analizi yapılamadı.',
      );
    }

    final assessments = classifyIngredients(
      product.ingredients,
      profile: profile,
    );
    final allergyWarnings = <String>[];
    var riskCount = 0;
    var cautionCount = 0;
    var penalty = 0.0;

    final sensitivityMultiplier = _sensitivityMultiplier(
      profile.sensitivityLevel,
    );

    for (final assessment in assessments) {
      if (assessment.isAllergenMatch) {
        allergyWarnings.add(
          'Alerji uyarısı: "${assessment.ingredient}" içeriği profilinizdeki '
          '"${assessment.matchedAllergy}" alerjisiyle eşleşiyor.',
        );
        penalty += 45;
        riskCount++;
        continue;
      }

      switch (assessment.level) {
        case IngredientRiskLevel.risk:
          penalty += 18 * sensitivityMultiplier;
          riskCount++;
        case IngredientRiskLevel.caution:
          penalty += 6 * sensitivityMultiplier;
          cautionCount++;
        case IngredientRiskLevel.safe:
          break;
      }
    }

    var score = (100 - penalty).round().clamp(0, 100);
    if (allergyWarnings.isNotEmpty && score > 45) {
      // Keep numerical score aligned with an avoid decision on allergen hits.
      score = 45;
    }

    final verdict = _resolveVerdict(
      score: score,
      hasAllergies: allergyWarnings.isNotEmpty,
      riskCount: riskCount,
      cautionCount: cautionCount,
    );

    final summary = _buildTurkishSummary(
      profile: profile,
      score: score,
      verdict: verdict,
      totalCount: assessments.length,
      riskCount: riskCount,
      cautionCount: cautionCount,
      allergyMatches: assessments
          .where((item) => item.isAllergenMatch)
          .map((item) => item.ingredient)
          .toList(growable: false),
    );

    return AnalysisResult(
      score: score,
      verdict: verdict,
      ingredientAssessments: assessments,
      allergyWarnings: allergyWarnings,
      summary: summary,
    );
  }

  /// Classifies a full list of INCI/Turkish ingredient names.
  List<IngredientAssessment> classifyIngredients(
    List<String> ingredients, {
    UserProfile? profile,
  }) {
    final effectiveProfile =
        profile ??
        UserProfile(
          skinType: 'normal',
          sensitivityLevel: 3,
          allergies: const [],
        );
    return ingredients
        .map(
          (ingredient) =>
              classifyIngredient(ingredient, profile: effectiveProfile),
        )
        .toList(growable: false);
  }

  /// Classifies a single INCI/Turkish [ingredient] for [profile].
  IngredientAssessment classifyIngredient(
    String ingredient, {
    required UserProfile profile,
  }) {
    final normalizedIngredient = _normalizeText(ingredient);
    if (normalizedIngredient.isEmpty) {
      return IngredientAssessment(
        ingredient: ingredient,
        level: IngredientRiskLevel.caution,
        reason: 'Boş veya okunamayan içerik kaydı.',
        categoryTag: 'unknown',
      );
    }

    final matchedAllergy = _findMatchingAllergy(
      normalizedIngredient,
      profile.allergies,
    );
    if (matchedAllergy != null) {
      return IngredientAssessment(
        ingredient: ingredient,
        level: IngredientRiskLevel.risk,
        reason:
            'Profilinizde kayıtlı "$matchedAllergy" alerjisiyle eşleştiği için riskli olarak işaretlendi.',
        matchedAllergy: matchedAllergy,
        categoryTag: 'allergy',
      );
    }

    final skinType = _normalizeSkinType(profile.skinType);
    final sensitivity = profile.sensitivityLevel;

    for (final rule in _ingredientRules) {
      if (_matchesRule(normalizedIngredient, rule)) {
        final evaluation = rule.evaluate(skinType, sensitivity);
        return IngredientAssessment(
          ingredient: ingredient,
          level: evaluation.level,
          reason: evaluation.reason,
          categoryTag: rule.categoryTag,
        );
      }
    }

    if (_matchesAnyKeyword(normalizedIngredient, _beneficialKeywords)) {
      return IngredientAssessment(
        ingredient: ingredient,
        level: IngredientRiskLevel.safe,
        reason: 'Cilt bariyerini destekleyen güvenli/uyumlu içerik.',
        categoryTag: 'beneficial',
      );
    }

    return IngredientAssessment(
      ingredient: ingredient,
      level: IngredientRiskLevel.safe,
      reason: 'Bilinen bir risk veya hassasiyet tetikleyicisi tespit edilmedi.',
      categoryTag: 'standard',
    );
  }

  // ---------------------------------------------------------------------------
  // Inventory Date & PAO Helpers
  // ---------------------------------------------------------------------------

  /// Evaluates expiration and PAO timing for [item] against [now].
  ///
  /// If [paoMonths] is provided and [InventoryItem.openedAt] is non-null, the
  /// PAO deadline (`openedAt + paoMonths`) is compared with
  /// [InventoryItem.expiryDate] and the earlier date becomes the effective
  /// expiry date. When [InventoryItem.openedAt] is `null`, PAO does not start
  /// and only [InventoryItem.expiryDate] is evaluated.
  ExpiryEvaluation evaluateInventoryItem(
    InventoryItem item, {
    DateTime? now,
    int? paoMonths,
    int expiringSoonDays = defaultExpiringSoonDays,
  }) {
    if (paoMonths != null && paoMonths <= 0) {
      throw RangeError.value(
        paoMonths,
        'paoMonths',
        'PAO months must be positive.',
      );
    }
    if (expiringSoonDays < 0) {
      throw RangeError.value(
        expiringSoonDays,
        'expiringSoonDays',
        'expiringSoonDays cannot be negative.',
      );
    }

    final referenceDay = _toUtcDay(now ?? DateTime.now());
    final openedAt = item.openedAt;
    final paoExpiryDate = (openedAt != null && paoMonths != null)
        ? addCalendarMonths(openedAt, paoMonths)
        : null;
    final effectiveExpiryDate = _earlierDate(item.expiryDate, paoExpiryDate);
    final daysSinceOpened = openedAt != null
        ? referenceDay.difference(_toUtcDay(openedAt)).inDays
        : null;

    if (effectiveExpiryDate == null) {
      return ExpiryEvaluation(
        effectiveExpiryDate: null,
        paoExpiryDate: paoExpiryDate,
        remainingDays: null,
        remainingMonths: null,
        isExpired: false,
        isOpened: openedAt != null,
        daysSinceOpened: daysSinceOpened,
        status: ExpiryStatus.ok,
        summary: openedAt == null
            ? 'Ürün henüz açılmamış ve son kullanma tarihi tanımlı değil.'
            : 'Son kullanma tarihi tanımlı değil.',
      );
    }

    final effectiveDay = _toUtcDay(effectiveExpiryDate);
    final daysLeft = effectiveDay.difference(referenceDay).inDays;
    final expired = daysLeft < 0;
    final monthsLeft = expired
        ? 0
        : _fullCalendarMonthsBetween(referenceDay, effectiveDay);

    final ExpiryStatus status;
    if (expired) {
      status = ExpiryStatus.expired;
    } else if (daysLeft <= expiringSoonDays) {
      status = ExpiryStatus.expiringSoon;
    } else {
      status = ExpiryStatus.ok;
    }

    final summary = _buildExpirySummary(
      status: status,
      remainingDays: daysLeft,
      remainingMonths: monthsLeft,
      isOpened: openedAt != null,
    );

    return ExpiryEvaluation(
      effectiveExpiryDate: effectiveExpiryDate,
      paoExpiryDate: paoExpiryDate,
      remainingDays: daysLeft,
      remainingMonths: monthsLeft,
      isExpired: expired,
      isOpened: openedAt != null,
      daysSinceOpened: daysSinceOpened,
      status: status,
      summary: summary,
    );
  }

  /// Returns the effective expiration date combining [InventoryItem.expiryDate]
  /// and optional PAO deadline (only when [InventoryItem.openedAt] is set).
  DateTime? calculateEffectiveExpiryDate(InventoryItem item, {int? paoMonths}) {
    if (paoMonths != null && paoMonths <= 0) {
      throw RangeError.value(
        paoMonths,
        'paoMonths',
        'PAO months must be positive.',
      );
    }
    final paoDeadline = (item.openedAt != null && paoMonths != null)
        ? addCalendarMonths(item.openedAt!, paoMonths)
        : null;
    return _earlierDate(item.expiryDate, paoDeadline);
  }

  /// Returns remaining calendar days until expiry (negative if overdue), or
  /// `null` when no expiry or active PAO date applies.
  int? remainingDays(InventoryItem item, {DateTime? now, int? paoMonths}) {
    return evaluateInventoryItem(
      item,
      now: now,
      paoMonths: paoMonths,
    ).remainingDays;
  }

  /// Returns full remaining calendar months until expiry (`0` when expired or
  /// less than a month remains), or `null` when no expiry date applies.
  int? remainingMonths(InventoryItem item, {DateTime? now, int? paoMonths}) {
    return evaluateInventoryItem(
      item,
      now: now,
      paoMonths: paoMonths,
    ).remainingMonths;
  }

  /// Returns `true` when the item's effective expiration date is before [now].
  bool isExpired(InventoryItem item, {DateTime? now, int? paoMonths}) {
    return evaluateInventoryItem(
      item,
      now: now,
      paoMonths: paoMonths,
    ).isExpired;
  }

  /// Returns the warning status (`ok`, `expiringSoon`, or `expired`) for [item].
  ExpiryStatus expiryStatus(
    InventoryItem item, {
    DateTime? now,
    int? paoMonths,
    int expiringSoonDays = defaultExpiringSoonDays,
  }) {
    return evaluateInventoryItem(
      item,
      now: now,
      paoMonths: paoMonths,
      expiringSoonDays: expiringSoonDays,
    ).status;
  }

  /// Adds [months] calendar months to [date], clamping days to the target
  /// month's length (e.g. Jan 31 + 1 month -> Feb 28/29).
  DateTime addCalendarMonths(DateTime date, int months) =>
      _shiftCalendarMonths(date, months);

  // ---------------------------------------------------------------------------
  // Internal scoring & text helpers
  // ---------------------------------------------------------------------------

  double _sensitivityMultiplier(int sensitivityLevel) {
    return 0.75 + (sensitivityLevel - 1) * 0.175;
  }

  AnalysisVerdict _resolveVerdict({
    required int score,
    required bool hasAllergies,
    required int riskCount,
    required int cautionCount,
  }) {
    if (hasAllergies || score < 50) {
      return AnalysisVerdict.avoid;
    }
    if (score < 80 || riskCount > 0 || cautionCount > 0) {
      return AnalysisVerdict.caution;
    }
    return AnalysisVerdict.suitable;
  }

  String _buildTurkishSummary({
    required UserProfile profile,
    required int score,
    required AnalysisVerdict verdict,
    required int totalCount,
    required int riskCount,
    required int cautionCount,
    required List<String> allergyMatches,
  }) {
    final parts = <String>[];

    switch (verdict) {
      case AnalysisVerdict.suitable:
        parts.add('Cilt profilinizle yüksek uyumluluk (%$score).');
      case AnalysisVerdict.caution:
        parts.add('Cilt profiliniz için dikkatli kullanım önerilir (%$score).');
      case AnalysisVerdict.avoid:
        parts.add('Cilt profiliniz için önerilmiyor (%$score).');
    }

    if (allergyMatches.isNotEmpty) {
      parts.add(
        'Alerjen eşleşmesi tespit edildi: ${allergyMatches.join(', ')}.',
      );
    }

    if (riskCount == 0 && cautionCount == 0) {
      parts.add(
        'İncelenen $totalCount içerik güvenli sınıfta yer alıyor '
        '(hassasiyet: ${profile.sensitivityLevel}/5).',
      );
    } else {
      final breakdown = <String>[];
      if (riskCount > 0) {
        breakdown.add('$riskCount riskli');
      }
      if (cautionCount > 0) {
        breakdown.add('$cautionCount dikkat gerektiren');
      }
      parts.add(
        'Toplam $totalCount içerikte ${breakdown.join(' ve ')} bileşen saptandı '
        '(cilt tipi: ${profile.skinType}, hassasiyet: ${profile.sensitivityLevel}/5).',
      );
    }

    return parts.join(' ');
  }

  String _buildExpirySummary({
    required ExpiryStatus status,
    required int remainingDays,
    required int remainingMonths,
    required bool isOpened,
  }) {
    final openPrefix = isOpened ? 'Açılmış ürün: ' : 'Açılmamış ürün: ';
    switch (status) {
      case ExpiryStatus.expired:
        final overdue = remainingDays.abs();
        return '${openPrefix}Kullanım süresi $overdue gün önce dolmuş.';
      case ExpiryStatus.expiringSoon:
        if (remainingDays == 0) {
          return '${openPrefix}Son kullanım tarihi bugün doluyor.';
        }
        return '${openPrefix}Son kullanım tarihine $remainingDays gün kaldı.';
      case ExpiryStatus.ok:
        return '${openPrefix}Son kullanım tarihine $remainingDays gün '
            '(yaklaşık $remainingMonths ay) kaldı.';
    }
  }

  static DateTime? _earlierDate(DateTime? a, DateTime? b) {
    if (a == null) {
      return b;
    }
    if (b == null) {
      return a;
    }
    final aDay = _toUtcDay(a);
    final bDay = _toUtcDay(b);
    return aDay.isBefore(bDay) ? a : b;
  }

  static DateTime _toUtcDay(DateTime date) {
    return DateTime.utc(date.year, date.month, date.day);
  }

  static int _fullCalendarMonthsBetween(DateTime startUtc, DateTime endUtc) {
    var months =
        (endUtc.year - startUtc.year) * 12 + (endUtc.month - startUtc.month);
    if (months <= 0) {
      return 0;
    }
    if (_toUtcDay(_shiftCalendarMonths(startUtc, months)).isAfter(endUtc)) {
      months--;
    }
    return math.max(0, months);
  }

  static DateTime _shiftCalendarMonths(DateTime date, int months) {
    final zeroBasedMonth = (date.month - 1) + months;
    final targetYear = date.year + (zeroBasedMonth ~/ 12);
    final targetMonth = (zeroBasedMonth % 12) + 1;
    final targetDay = math.min(date.day, _daysInMonth(targetYear, targetMonth));

    return date.isUtc
        ? DateTime.utc(
            targetYear,
            targetMonth,
            targetDay,
            date.hour,
            date.minute,
            date.second,
            date.millisecond,
            date.microsecond,
          )
        : DateTime(
            targetYear,
            targetMonth,
            targetDay,
            date.hour,
            date.minute,
            date.second,
            date.millisecond,
            date.microsecond,
          );
  }

  static int _daysInMonth(int year, int month) {
    return DateTime.utc(year, month + 1, 0).day;
  }

  // ---------------------------------------------------------------------------
  // Normalization & INCI/Turkish Knowledge Base
  // ---------------------------------------------------------------------------

  static String _normalizeText(String input) {
    final lower = input
        .replaceAll('İ', 'i')
        .replaceAll('I', 'i')
        .toLowerCase()
        .replaceAll('\u0307', '')
        .replaceAll('ı', 'i')
        .replaceAll('ş', 's')
        .replaceAll('ğ', 'g')
        .replaceAll('ü', 'u')
        .replaceAll('ö', 'o')
        .replaceAll('ç', 'c');

    return lower
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .trim()
        .replaceAll(RegExp(r'\s+'), ' ');
  }

  static _NormalizedSkinType _normalizeSkinType(String skinType) {
    final norm = _normalizeText(skinType);
    if (norm.contains('sensitive') || norm.contains('hassas')) {
      return _NormalizedSkinType.sensitive;
    }
    if (norm.contains('acne') || norm.contains('akne')) {
      return _NormalizedSkinType.acne;
    }
    if (norm.contains('oily') || norm.contains('yagli')) {
      return _NormalizedSkinType.oily;
    }
    if (norm.contains('combination') || norm.contains('karma')) {
      return _NormalizedSkinType.combination;
    }
    if (norm.contains('dry') || norm.contains('kuru')) {
      return _NormalizedSkinType.dry;
    }
    return _NormalizedSkinType.normal;
  }

  static String? _findMatchingAllergy(
    String normalizedIngredient,
    List<String> allergies,
  ) {
    for (final allergy in allergies) {
      final normalizedAllergy = _normalizeText(allergy);
      if (normalizedAllergy.isEmpty) {
        continue;
      }

      if (_matchesAsPhrase(normalizedIngredient, normalizedAllergy)) {
        return allergy;
      }

      final allergyGroup = _findSynonymGroup(normalizedAllergy);
      if (allergyGroup != null &&
          _matchesAnyKeyword(normalizedIngredient, allergyGroup.terms) &&
          !_matchesAnyKeyword(normalizedIngredient, allergyGroup.excluded)) {
        return allergy;
      }
    }
    return null;
  }

  static ({List<String> terms, List<String> excluded})? _findSynonymGroup(
    String normalizedTerm,
  ) {
    for (final group in _allergySynonymGroups) {
      if (_matchesAnyKeyword(normalizedTerm, group.terms)) {
        return group;
      }
    }
    return null;
  }

  static bool _matchesRule(String normalizedIngredient, _IngredientRule rule) {
    if (rule.excludedKeywords.isNotEmpty &&
        _matchesAnyKeyword(normalizedIngredient, rule.excludedKeywords)) {
      return false;
    }
    return _matchesAnyKeyword(normalizedIngredient, rule.keywords);
  }

  static bool _matchesAnyKeyword(
    String normalizedIngredient,
    List<String> keywords,
  ) {
    for (final keyword in keywords) {
      if (_matchesAsPhrase(normalizedIngredient, keyword)) {
        return true;
      }
    }
    return false;
  }

  static bool _matchesAsPhrase(String haystack, String needle) {
    if (haystack == needle) {
      return true;
    }
    return ' $haystack '.contains(' $needle ');
  }

  static const List<String> _fattyAndAromaticAlcohols = [
    'cetyl alcohol',
    'cetearyl alcohol',
    'stearyl alcohol',
    'behenyl alcohol',
    'myristyl alcohol',
    'arachidyl alcohol',
    'benzyl alcohol',
    'benzil alkol',
  ];

  static const List<({List<String> terms, List<String> excluded})>
  _allergySynonymGroups = [
    (terms: ['parfum', 'fragrance', 'aroma', 'esans'], excluded: []),
    (
      terms: [
        'paraben',
        'parabenler',
        'methylparaben',
        'metilparaben',
        'ethylparaben',
        'etilparaben',
        'propylparaben',
        'propilparaben',
        'butylparaben',
        'butilparaben',
        'isobutylparaben',
      ],
      excluded: [],
    ),
    (
      terms: [
        'alkol',
        'alcohol',
        'alcohol denat',
        'denature alkol',
        'ethanol',
        'etanol',
        'isopropyl alcohol',
        'izopropil alkol',
        'sd alcohol',
      ],
      excluded: _fattyAndAromaticAlcohols,
    ),
    (
      terms: ['cocos nucifera oil', 'coconut oil', 'hindistan cevizi yagi'],
      excluded: [],
    ),
    (terms: ['salicylic acid', 'salisilik asit', 'bha'], excluded: []),
    (terms: ['glycolic acid', 'glikolik asit'], excluded: []),
    (
      terms: ['retinol', 'retinal', 'retinyl palmitate', 'retinoid'],
      excluded: [],
    ),
    (terms: ['niacinamide', 'niasinamid'], excluded: []),
    (
      terms: [
        'sulfat',
        'sulfate',
        'sls',
        'sles',
        'sodium lauryl sulfate',
        'sodium laureth sulfate',
        'sodyum lauril sulfat',
      ],
      excluded: [],
    ),
    (terms: ['linalool'], excluded: []),
    (terms: ['limonene', 'limonen'], excluded: []),
    (terms: ['citronellol'], excluded: []),
    (terms: ['geraniol'], excluded: []),
    (terms: ['eugenol'], excluded: []),
    (
      terms: ['lavender oil', 'lavanta yagi', 'lavandula angustifolia oil'],
      excluded: [],
    ),
  ];

  static final List<_IngredientRule> _ingredientRules = [
    _IngredientRule(
      categoryTag: 'high_risk_preservative',
      keywords: const [
        'methylisothiazolinone',
        'methylchloroisothiazolinone',
        'dmdm hydantoin',
        'imidazolidinyl urea',
        'diazolidinyl urea',
        'quaternium 15',
        'bronopol',
        'formaldehyde',
        'formaldehit',
        'triclosan',
        'hydroquinone',
        'hidrokinon',
      ],
      evaluate: (_, _) => (
        level: IngredientRiskLevel.risk,
        reason: 'Yüksek tahriş veya hassasiyet potansiyeli taşıyan koruyucu/aktif bileşen.',
      ),
    ),
    _IngredientRule(
      categoryTag: 'fragrance',
      keywords: const ['parfum', 'fragrance', 'aroma', 'esans'],
      evaluate: (skinType, sensitivity) {
        if (skinType == _NormalizedSkinType.sensitive || sensitivity >= 3) {
          return (
            level: IngredientRiskLevel.risk,
            reason: 'Parfüm/koku bileşenleri hassas veya reaktif ciltlerde tahriş riskini artırır.',
          );
        }
        return (
          level: IngredientRiskLevel.caution,
          reason: 'Koku verici içerik zamanla cilt hassasiyetine yol açabilir.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'drying_alcohol',
      keywords: const [
        'alcohol denat',
        'denatured alcohol',
        'denature alkol',
        'ethanol',
        'etanol',
        'isopropyl alcohol',
        'izopropil alkol',
        'sd alcohol',
        'alcohol',
        'alkol',
      ],
      excludedKeywords: _fattyAndAromaticAlcohols,
      evaluate: (skinType, sensitivity) {
        if (skinType == _NormalizedSkinType.dry ||
            skinType == _NormalizedSkinType.sensitive ||
            sensitivity >= 3) {
          return (
            level: IngredientRiskLevel.risk,
            reason: 'Kurutucu alkol cilt bariyerini zayıflatarak kuruluk ve iritasyona yol açabilir.',
          );
        }
        return (
          level: IngredientRiskLevel.caution,
          reason: 'Yüksek oranda bulunması halinde cildi kurutabilir.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'paraben',
      keywords: const [
        'propylparaben',
        'propilparaben',
        'butylparaben',
        'butilparaben',
        'isobutylparaben',
      ],
      evaluate: (_, _) => (
        level: IngredientRiskLevel.risk,
        reason: 'Uzun zincirli paraben koruyucu; hassas ciltlerde kaçınılması önerilir.',
      ),
    ),
    _IngredientRule(
      categoryTag: 'paraben',
      keywords: const [
        'paraben',
        'parabenler',
        'methylparaben',
        'metilparaben',
        'ethylparaben',
        'etilparaben',
      ],
      evaluate: (skinType, sensitivity) {
        if (skinType == _NormalizedSkinType.sensitive || sensitivity >= 4) {
          return (
            level: IngredientRiskLevel.risk,
            reason: 'Paraben sınıfı koruyucu; yüksek hassasiyet profilinde riskli kabul edilir.',
          );
        }
        return (
          level: IngredientRiskLevel.caution,
          reason: 'Tartışmalı paraben grubu koruyucu içerik.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'comedogenic',
      keywords: const [
        'cocos nucifera oil',
        'coconut oil',
        'hindistan cevizi yagi',
        'isopropyl myristate',
        'isopropyl palmitate',
        'myristyl myristate',
        'theobroma cacao seed butter',
        'cocoa butter',
        'kakao yagi',
        'wheat germ oil',
        'bugday tohumu yagi',
        'lanolin',
        'oleic acid',
        'oleik asit',
        'lauric acid',
        'laurik asit',
      ],
      evaluate: (skinType, _) {
        if (skinType == _NormalizedSkinType.oily ||
            skinType == _NormalizedSkinType.combination ||
            skinType == _NormalizedSkinType.acne) {
          return (
            level: IngredientRiskLevel.risk,
            reason: 'Komedojenik yapısı yağlı/karma veya akneye meyilli ciltlerde gözenekleri tıkayabilir.',
          );
        }
        return (
          level: IngredientRiskLevel.caution,
          reason:
              'Orta-yüksek komedojenik potansiyel taşıyan yağ/ester bileşeni.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'harsh_surfactant',
      keywords: const [
        'sodium lauryl sulfate',
        'sodyum lauril sulfat',
        'sls',
        'sodium laureth sulfate',
        'sles',
        'ammonium lauryl sulfate',
      ],
      evaluate: (skinType, sensitivity) {
        if (skinType == _NormalizedSkinType.dry ||
            skinType == _NormalizedSkinType.sensitive ||
            sensitivity >= 3) {
          return (
            level: IngredientRiskLevel.risk,
            reason: 'Güçlü sülfat yüzey aktif madde kuruluk ve bariyer hassasiyetine neden olabilir.',
          );
        }
        return (
          level: IngredientRiskLevel.caution,
          reason: 'Sık kullanımda cildi kurutabilecek sülfat temizleyici.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'essential_oil_allergen',
      keywords: const [
        'linalool',
        'limonene',
        'limonen',
        'citronellol',
        'geraniol',
        'eugenol',
        'citral',
        'coumarin',
        'cinnamal',
        'citrus aurantium dulcis peel oil',
        'lavandula angustifolia oil',
        'lavanta yagi',
        'limon kabugu yagi',
        'mentha piperita oil',
        'nane yagi',
        'cay agaci yagi',
        'tea tree oil',
        'essential oil',
        'esansiyel yag',
      ],
      evaluate: (skinType, sensitivity) {
        if (skinType == _NormalizedSkinType.sensitive || sensitivity >= 4) {
          return (
            level: IngredientRiskLevel.risk,
            reason: 'Uçucu yağ / koku alerjeni hassas ciltlerde kızarıklık ve tahriş tetikleyebilir.',
          );
        }
        return (
          level: IngredientRiskLevel.caution,
          reason: 'Hassasiyet oluşturabilecek koku bileşeni veya uçucu yağ.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'retinoid',
      keywords: const ['retinol', 'retinal', 'retinyl palmitate'],
      evaluate: (skinType, sensitivity) {
        if (skinType == _NormalizedSkinType.sensitive && sensitivity >= 4) {
          return (
            level: IngredientRiskLevel.risk,
            reason: 'Yüksek hassasiyet seviyesinde retinoid türevleri yoğun tahriş yapabilir.',
          );
        }
        return (
          level: IngredientRiskLevel.caution,
          reason: 'Güçlü aktif içerik; kademeli başlanması ve güneş koruyucu ile desteklenmesi gerekir.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'exfoliant_bha',
      keywords: const ['salicylic acid', 'salisilik asit'],
      evaluate: (skinType, sensitivity) {
        if ((skinType == _NormalizedSkinType.oily ||
                skinType == _NormalizedSkinType.combination ||
                skinType == _NormalizedSkinType.acne) &&
            sensitivity <= 3) {
          return (
            level: IngredientRiskLevel.safe,
            reason: 'Yağlı ve akneye meyilli ciltlerde gözenek bakımını destekleyen BHA.',
          );
        }
        if (skinType == _NormalizedSkinType.sensitive && sensitivity >= 4) {
          return (
            level: IngredientRiskLevel.risk,
            reason: 'Yüksek hassasiyetli ciltlerde soyucu asit kuruluk ve yanma oluşturabilir.',
          );
        }
        return (
          level: IngredientRiskLevel.caution,
          reason: 'Eksfoliyan asit; kuru veya hassas ciltlerde kontrollü kullanılmalıdır.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'exfoliant_aha',
      keywords: const [
        'glycolic acid',
        'glikolik asit',
        'lactic acid',
        'laktik asit',
        'mandelic acid',
      ],
      evaluate: (skinType, sensitivity) {
        if (skinType == _NormalizedSkinType.sensitive && sensitivity >= 4) {
          return (
            level: IngredientRiskLevel.risk,
            reason: 'Yüksek hassasiyette AHA asitleri bariyer iritasyonuna yol açabilir.',
          );
        }
        return (
          level: IngredientRiskLevel.caution,
          reason: 'AHA grubu soyucu asit; güneşe duyarlılığı artırabilir.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'heavy_occlusive',
      keywords: const [
        'paraffinum liquidum',
        'mineral oil',
        'mineral yag',
        'petrolatum',
        'vazelin',
      ],
      evaluate: (skinType, _) {
        if (skinType == _NormalizedSkinType.oily ||
            skinType == _NormalizedSkinType.acne) {
          return (
            level: IngredientRiskLevel.caution,
            reason: 'Yoğun oklüzif yapısı yağlı veya akneye meyilli ciltlerde ağırlık yapabilir.',
          );
        }
        return (
          level: IngredientRiskLevel.safe,
          reason: 'Nem kaybını önleyen koruyucu oklüzif bileşen.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'shea_emollient',
      keywords: const [
        'butyrospermum parkii butter',
        'shea butter',
        'shea yagi',
      ],
      evaluate: (skinType, _) {
        if (skinType == _NormalizedSkinType.oily ||
            skinType == _NormalizedSkinType.acne) {
          return (
            level: IngredientRiskLevel.caution,
            reason: 'Yoğun yağ dokusu akneye meyilli ciltlerde komedojenik etki gösterebilir.',
          );
        }
        return (
          level: IngredientRiskLevel.safe,
          reason: 'Kuru ve hassas ciltleri besleyen güvenli yumuşatıcı.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'vitamin_c',
      keywords: const ['ascorbic acid', 'askorbik asit'],
      evaluate: (skinType, sensitivity) {
        if (skinType == _NormalizedSkinType.sensitive && sensitivity >= 4) {
          return (
            level: IngredientRiskLevel.caution,
            reason: 'Saf C vitamini düşük pH nedeniyle çok hassas ciltlerde karıncalanma yapabilir.',
          );
        }
        return (
          level: IngredientRiskLevel.safe,
          reason: 'Antioksidan bakım sağlayan güvenli aktif bileşen.',
        );
      },
    ),
    _IngredientRule(
      categoryTag: 'mild_preservative',
      keywords: const ['benzyl alcohol', 'benzil alkol'],
      evaluate: (skinType, sensitivity) {
        if (skinType == _NormalizedSkinType.sensitive && sensitivity >= 4) {
          return (
            level: IngredientRiskLevel.caution,
            reason: 'Aromatik koruyucu yüksek hassasiyetli ciltlerde hafif hassasiyet oluşturabilir.',
          );
        }
        return (
          level: IngredientRiskLevel.safe,
          reason: 'Standart konsantrasyonlarda güvenli kabul edilen koruyucu.',
        );
      },
    ),
  ];

  static const List<String> _beneficialKeywords = [
    'aqua',
    'water',
    'su',
    'glycerin',
    'gliserin',
    'panthenol',
    'pantenol',
    'niacinamide',
    'niasinamid',
    'sodium hyaluronate',
    'hyaluronic acid',
    'hyaluronik asit',
    'allantoin',
    'ceramide',
    'seramid',
    'squalane',
    'skualen',
    'centella asiatica',
    'madecassoside',
    'tocopherol',
    'bisabolol',
    '1 2 hexanediol',
    'butylene glycol',
    'propanediol',
    'caprylic capric triglyceride',
    'zinc oxide',
    'cinko oksit',
    'titanium dioxide',
    'aloe barbadensis',
    'aloe vera',
    'cetyl alcohol',
    'cetearyl alcohol',
    'stearyl alcohol',
    'behenyl alcohol',
    'urea',
    'ure',
    'ectoin',
    'betaine',
    'dimethicone',
  ];
}
