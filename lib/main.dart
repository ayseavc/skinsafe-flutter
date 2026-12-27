import 'package:flutter/material.dart';

import 'db/db_helper.dart';
import 'screens/main_shell.dart';
import 'screens/scanner_screen.dart';
import 'services/analysis_engine.dart';
import 'theme/app_theme.dart';

void main() {
  runApp(const SkinSafeApp());
}

/// Root Material 3 widget for SkinSafe.
class SkinSafeApp extends StatelessWidget {
  const SkinSafeApp({
    super.key,
    this.dbHelper,
    this.analysisEngine,
    this.nowProvider,
    this.cameraBuilder,
  });

  final DbHelper? dbHelper;
  final AnalysisEngine? analysisEngine;
  final DateTime Function()? nowProvider;
  final CameraScannerBuilder? cameraBuilder;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SkinSafe',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: MainShell(
        dbHelper: dbHelper,
        analysisEngine: analysisEngine,
        nowProvider: nowProvider,
        cameraBuilder: cameraBuilder,
      ),
    );
  }
}
