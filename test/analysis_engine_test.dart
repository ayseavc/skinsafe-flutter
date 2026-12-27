import 'package:flutter_test/flutter_test.dart';
import 'package:skinsafe/models/analysis_result.dart';
import 'package:skinsafe/models/inventory_item.dart';
import 'package:skinsafe/models/product.dart';
import 'package:skinsafe/models/user_profile.dart';
import 'package:skinsafe/services/analysis_engine.dart';

void main() {
  const engine = AnalysisEngine();

  group('AnalysisEngine product & ingredient analysis', () {
    test(
      '1. Safe product yields high score, suitable verdict, and safe levels',
      () {
        final profile = UserProfile(
          skinType: 'kuru',
          sensitivityLevel: 4,
          allergies: const ['Parfüm'],
        );
        final product = Product(
          barcode: 'SAMPLE-SAFE-001',
          name: 'Gentle Hydrating Barrier Cleanser',
          brand: 'SkinSafe Demo Lab',
          category: 'Cleanser',
          ingredients: const [
            'Aqua',
            'Glycerin',
            '1,2-Hexanediol',
            'Panthenol',
            'Ceramide NP',
            'Cetyl Alcohol',
            'Allantoin',
          ],
        );

        final result = engine.analyzeProduct(
          product: product,
          profile: profile,
        );

        expect(result.score, 100);
        expect(result.verdict, AnalysisVerdict.suitable);
        expect(result.verdict.scanHistoryVerdict, 'safe');
        expect(result.hasAllergyWarning, isFalse);
        expect(result.allergyWarnings, isEmpty);
        expect(result.riskIngredients, isEmpty);
        expect(result.cautionIngredients, isEmpty);
        expect(result.safeIngredients, equals(product.ingredients));
        expect(result.summary, contains('%100'));
      },
    );

    test(
      '2. Allergen match flags risk, emits allergy warning, and returns avoid',
      () {
        final profile = UserProfile(
          skinType: 'normal',
          sensitivityLevel: 2,
          allergies: const ['Parfüm', 'Alkol'],
        );
        final product = Product(
          barcode: 'SAMPLE-ALLERGY-002',
          name: 'Scented Botanical Mist',
          brand: 'Botanica Example Co.',
          category: 'Toner',
          ingredients: const [
            'Aqua',
            'Glycerin',
            'Cetyl Alcohol',
            'Fragrance (Parfum)',
          ],
        );

        final result = engine.analyzeProduct(
          product: product,
          profile: profile,
        );

        expect(result.verdict, AnalysisVerdict.avoid);
        expect(result.verdict.scanHistoryVerdict, 'avoid');
        expect(result.score, lessThanOrEqualTo(45));
        expect(result.hasAllergyWarning, isTrue);
        expect(result.allergyWarnings, hasLength(1));
        expect(result.allergyWarnings.single, contains('Fragrance (Parfum)'));
        expect(result.allergyWarnings.single, contains('Parfüm'));

        // Fatty alcohol must not be falsely flagged by "Alkol" allergy.
        final cetylAssessment = result.ingredientAssessments.firstWhere(
          (item) => item.ingredient == 'Cetyl Alcohol',
        );
        expect(cetylAssessment.level, IngredientRiskLevel.safe);
        expect(cetylAssessment.isAllergenMatch, isFalse);
      },
    );

    test(
      '3. Higher sensitivityLevel decreases compatibility score monotonically',
      () {
        final product = Product(
          barcode: 'SAMPLE-SENS-003',
          name: 'Exfoliating Refresh Toner',
          brand: 'Demo Brand',
          category: 'Toner',
          ingredients: const [
            'Aqua',
            'Alcohol Denat.',
            'Parfum',
            'Propylparaben',
          ],
        );

        final lowSensitivityProfile = UserProfile(
          skinType: 'normal',
          sensitivityLevel: 1,
          allergies: const [],
        );
        final mediumSensitivityProfile = lowSensitivityProfile.copyWith(
          sensitivityLevel: 3,
        );
        final highSensitivityProfile = lowSensitivityProfile.copyWith(
          sensitivityLevel: 5,
        );

        final lowResult = engine.analyzeProduct(
          product: product,
          profile: lowSensitivityProfile,
        );
        final mediumResult = engine.analyzeProduct(
          product: product,
          profile: mediumSensitivityProfile,
        );
        final highResult = engine.analyzeProduct(
          product: product,
          profile: highSensitivityProfile,
        );

        expect(lowResult.score, greaterThan(mediumResult.score));
        expect(mediumResult.score, greaterThan(highResult.score));
        expect(highResult.verdict, AnalysisVerdict.avoid);
        expect(highResult.summary, contains('5/5'));
      },
    );

    test(
      'Adapts comedogenic, paraben, and Turkish ingredients to skin type',
      () {
        final oilyProfile = UserProfile(
          skinType: 'yağlı',
          sensitivityLevel: 2,
          allergies: const [],
        );
        final dryProfile = UserProfile(
          skinType: 'dry',
          sensitivityLevel: 2,
          allergies: const [],
        );

        final coconutAssessmentOily = engine.classifyIngredient(
          'Hindistan Cevizi Yağı',
          profile: oilyProfile,
        );
        final coconutAssessmentDry = engine.classifyIngredient(
          'Cocos Nucifera Oil',
          profile: dryProfile,
        );
        final parabenAssessment = engine.classifyIngredient(
          'Methylparaben',
          profile: oilyProfile,
        );

        expect(coconutAssessmentOily.level, IngredientRiskLevel.risk);
        expect(coconutAssessmentDry.level, IngredientRiskLevel.caution);
        expect(parabenAssessment.level, IngredientRiskLevel.caution);
      },
    );
  });

  group('AnalysisEngine date & PAO helpers', () {
    test('4. Expiring soon item returns expiringSoon, remainingDays/Months, not expired', () {
      final now = DateTime(2026, 12, 27, 16, 30);
      final item = InventoryItem(
        id: 1,
        productBarcode: 'SAMPLE-00000001',
        openedAt: DateTime(2026, 6, 1),
        expiryDate: DateTime(2027, 1, 10),
      );

      final evaluation = engine.evaluateInventoryItem(item, now: now);

      expect(evaluation.isExpired, isFalse);
      expect(evaluation.status, ExpiryStatus.expiringSoon);
      expect(evaluation.remainingDays, 14);
      expect(evaluation.remainingMonths, 0);
      expect(engine.isExpired(item, now: now), isFalse);
      expect(engine.remainingDays(item, now: now), 14);
      expect(engine.remainingMonths(item, now: now), 0);
      expect(engine.expiryStatus(item, now: now), ExpiryStatus.expiringSoon);
    });

    test('5. Expired item returns expired status, isExpired true, and negative remainingDays', () {
      final now = DateTime(2026, 12, 27);
      final item = InventoryItem(
        id: 2,
        productBarcode: 'SAMPLE-00000002',
        openedAt: DateTime(2025, 11, 1),
        expiryDate: DateTime(2026, 12, 20),
      );

      final evaluation = engine.evaluateInventoryItem(item, now: now);

      expect(evaluation.isExpired, isTrue);
      expect(evaluation.status, ExpiryStatus.expired);
      expect(evaluation.remainingDays, -7);
      expect(evaluation.remainingMonths, 0);
      expect(engine.isExpired(item, now: now), isTrue);
      expect(engine.expiryStatus(item, now: now), ExpiryStatus.expired);
    });

    test('6. Null openedAt handles expiryDate cleanly without starting PAO countdown', () {
      final now = DateTime(2026, 12, 27);

      final unopenedWithFutureExpiry = InventoryItem(
        id: 3,
        productBarcode: 'SAMPLE-00000003',
        openedAt: null,
        expiryDate: DateTime(2027, 4, 27),
      );

      // Even when paoMonths is provided, PAO must not apply when openedAt is null.
      final futureEval = engine.evaluateInventoryItem(
        unopenedWithFutureExpiry,
        now: now,
        paoMonths: 6,
      );
      expect(futureEval.isOpened, isFalse);
      expect(futureEval.daysSinceOpened, isNull);
      expect(futureEval.paoExpiryDate, isNull);
      expect(futureEval.effectiveExpiryDate, DateTime(2027, 4, 27));
      expect(futureEval.isExpired, isFalse);
      expect(futureEval.status, ExpiryStatus.ok);
      expect(futureEval.remainingMonths, 4);
      expect(futureEval.remainingDays, 121);

      final unopenedWithoutDates = InventoryItem(
        id: 4,
        productBarcode: 'SAMPLE-00000004',
        openedAt: null,
        expiryDate: null,
      );
      final emptyEval = engine.evaluateInventoryItem(
        unopenedWithoutDates,
        now: now,
        paoMonths: 12,
      );
      expect(emptyEval.isOpened, isFalse);
      expect(emptyEval.isExpired, isFalse);
      expect(emptyEval.status, ExpiryStatus.ok);
      expect(emptyEval.remainingDays, isNull);
      expect(emptyEval.remainingMonths, isNull);
    });

    test('Opened item uses earlier PAO deadline when paoMonths precedes expiryDate', () {
      final now = DateTime(2026, 12, 27);
      final item = InventoryItem(
        id: 5,
        productBarcode: 'SAMPLE-00000001',
        openedAt: DateTime(2026, 7, 15),
        expiryDate: DateTime(2028, 12, 31),
      );

      final eval = engine.evaluateInventoryItem(item, now: now, paoMonths: 6);
      expect(eval.paoExpiryDate, DateTime(2027, 1, 15));
      expect(eval.effectiveExpiryDate, DateTime(2027, 1, 15));
      expect(eval.remainingDays, 19);
      expect(eval.remainingMonths, 0);
      expect(eval.status, ExpiryStatus.expiringSoon);
      expect(eval.isExpired, isFalse);

      // Month-end clamping: Jan 31 + 1 month -> Feb 28 (non-leap year).
      expect(
        engine.addCalendarMonths(DateTime(2026, 1, 31), 1),
        DateTime(2026, 2, 28),
      );
    });
  });
}
