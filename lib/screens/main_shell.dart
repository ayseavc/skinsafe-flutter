import 'package:flutter/material.dart';

import '../db/db_helper.dart';
import '../services/analysis_engine.dart';
import '../state/skin_safe_controller.dart';
import 'home_screen.dart';
import 'inventory_screen.dart';
import 'profile_screen.dart';
import 'scanner_screen.dart';

/// Root 4-tab Material 3 navigation shell for SkinSafe.
class MainShell extends StatefulWidget {
  const MainShell({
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
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  late final SkinSafeController _controller;
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    _controller = SkinSafeController(
      dbHelper: widget.dbHelper,
      analysisEngine: widget.analysisEngine,
      nowProvider: widget.nowProvider,
    );
    _controller.loadAll();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _selectTab(int index) {
    setState(() => _selectedIndex = index);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _selectedIndex,
        children: [
          HomeScreen(controller: _controller, onSelectTab: _selectTab),
          ScannerScreen(
            controller: _controller,
            cameraBuilder: widget.cameraBuilder,
          ),
          InventoryScreen(controller: _controller),
          ProfileScreen(controller: _controller),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: _selectTab,
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Ana Sayfa',
          ),
          NavigationDestination(
            icon: Icon(Icons.qr_code_scanner_outlined),
            selectedIcon: Icon(Icons.qr_code_scanner),
            label: 'Tara',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Takvim',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Profil',
          ),
        ],
      ),
    );
  }
}
