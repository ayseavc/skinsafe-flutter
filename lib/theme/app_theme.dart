import 'package:flutter/material.dart';

import '../models/analysis_result.dart';

/// Material 3 theme and semantic color tokens for SkinSafe.
class AppTheme {
  AppTheme._();

  static const Color seedColor = Color(0xFF1D6F6B);
  static const Color surfaceBackground = Color(0xFFF5F8F7);
  static const Color safeColor = Color(0xFF1E7E52);
  static const Color safeContainer = Color(0xFFE3F5EC);
  static const Color cautionColor = Color(0xFFB26A00);
  static const Color cautionContainer = Color(0xFFFFF3DC);
  static const Color riskColor = Color(0xFFB92B27);
  static const Color riskContainer = Color(0xFFFCE6E6);

  /// Light Material 3 theme configured with Turkish-friendly typography spacing.
  static ThemeData get lightTheme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: seedColor,
      brightness: Brightness.light,
      surface: surfaceBackground,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: surfaceBackground,
      appBarTheme: AppBarTheme(
        backgroundColor: surfaceBackground,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: Colors.white,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colorScheme.outlineVariant.withAlpha(140)),
        ),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colorScheme.outlineVariant),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: colorScheme.primaryContainer,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      ),
    );
  }

  /// Foreground & container colors for an [AnalysisVerdict].
  static ({Color foreground, Color background}) verdictColors(
    AnalysisVerdict verdict,
  ) {
    switch (verdict) {
      case AnalysisVerdict.suitable:
        return (foreground: safeColor, background: safeContainer);
      case AnalysisVerdict.caution:
        return (foreground: cautionColor, background: cautionContainer);
      case AnalysisVerdict.avoid:
        return (foreground: riskColor, background: riskContainer);
    }
  }

  /// Foreground & container colors for a stored `ScanHistory.verdict` string.
  static ({Color foreground, Color background}) scanVerdictColors(
    String verdict,
  ) {
    switch (verdict) {
      case 'safe':
        return (foreground: safeColor, background: safeContainer);
      case 'caution':
        return (foreground: cautionColor, background: cautionContainer);
      default:
        return (foreground: riskColor, background: riskContainer);
    }
  }

  /// Turkish label for a stored `ScanHistory.verdict` string.
  static String scanVerdictLabel(String verdict) {
    switch (verdict) {
      case 'safe':
        return 'Uygun';
      case 'caution':
        return 'Dikkat';
      case 'avoid':
        return 'Kaçınılmalı';
      default:
        return verdict;
    }
  }

  /// Foreground & container colors for an [IngredientRiskLevel].
  static ({Color foreground, Color background}) riskLevelColors(
    IngredientRiskLevel level,
  ) {
    switch (level) {
      case IngredientRiskLevel.safe:
        return (foreground: safeColor, background: safeContainer);
      case IngredientRiskLevel.caution:
        return (foreground: cautionColor, background: cautionContainer);
      case IngredientRiskLevel.risk:
        return (foreground: riskColor, background: riskContainer);
    }
  }

  /// Foreground & container colors for an [ExpiryStatus].
  static ({Color foreground, Color background}) expiryStatusColors(
    ExpiryStatus status,
  ) {
    switch (status) {
      case ExpiryStatus.ok:
        return (foreground: safeColor, background: safeContainer);
      case ExpiryStatus.expiringSoon:
        return (foreground: cautionColor, background: cautionContainer);
      case ExpiryStatus.expired:
        return (foreground: riskColor, background: riskContainer);
    }
  }
}
