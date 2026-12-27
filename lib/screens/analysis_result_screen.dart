import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../models/product.dart';
import '../state/skin_safe_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/inventory_item_dialog.dart';
import '../widgets/status_badge.dart';

/// Displays product compatibility score, verdict, allergy warnings,
/// safe/caution/risk ingredient tabs, and scan/inventory actions.
class AnalysisResultScreen extends StatefulWidget {
  const AnalysisResultScreen({
    super.key,
    required this.controller,
    required this.product,
    this.recordScanOnOpen = true,
  });

  final SkinSafeController controller;
  final Product product;
  final bool recordScanOnOpen;

  @override
  State<AnalysisResultScreen> createState() => _AnalysisResultScreenState();
}

class _AnalysisResultScreenState extends State<AnalysisResultScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late AnalysisResult _result;
  bool _scanSaved = false;
  bool _isSavingScan = false;
  bool _isAddingInventory = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this)
      ..addListener(_handleTabChanged);
    _result = widget.controller.analyzeProduct(widget.product);

    if (widget.recordScanOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _saveScanToHistory(silent: true);
        }
      });
    }
  }

  @override
  void dispose() {
    _tabController
      ..removeListener(_handleTabChanged)
      ..dispose();
    super.dispose();
  }

  void _handleTabChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _saveScanToHistory({bool silent = false}) async {
    if (_isSavingScan || _scanSaved) {
      return;
    }
    setState(() => _isSavingScan = true);
    try {
      await widget.controller.recordScan(
        product: widget.product,
        result: _result,
      );
      if (!mounted) {
        return;
      }
      setState(() => _scanSaved = true);
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tarama geçmişine kaydedildi.')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingScan = false);
      }
    }
  }

  Future<void> _addToInventory() async {
    if (_isAddingInventory) {
      return;
    }
    final formResult = await showInventoryItemDialog(
      context,
      products: [widget.product],
      initialReferenceDate: widget.controller.now,
      lockedProductBarcode: widget.product.barcode,
    );
    if (formResult == null || !mounted) {
      return;
    }

    setState(() => _isAddingInventory = true);
    try {
      await widget.controller.addInventoryItem(
        productBarcode: formResult.productBarcode,
        openedAt: formResult.openedAt,
        expiryDate: formResult.expiryDate,
      );
      if (!mounted) {
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ürün, Ürünlerim takvimine eklendi.')),
      );
    } finally {
      if (mounted) {
        setState(() => _isAddingInventory = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final verdictColors = AppTheme.verdictColors(_result.verdict);
    final safeItems = _result.safeAssessments;
    final cautionItems = _result.cautionAssessments;
    final riskItems = _result.riskAssessments;

    final activeItems = switch (_tabController.index) {
      0 => safeItems,
      1 => cautionItems,
      _ => riskItems,
    };

    final emptyTabMessage = switch (_tabController.index) {
      0 => 'Güvenli sınıfta yer alan içerik bulunamadı.',
      1 => 'Dikkat gerektiren içerik bulunamadı.',
      _ => 'Riskli içerik tespit edilmedi.',
    };

    return Scaffold(
      appBar: AppBar(title: const Text('Analiz Sonucu')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _ScoreGauge(
                        score: _result.score,
                        foreground: verdictColors.foreground,
                        background: verdictColors.background,
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            StatusBadge(
                              label: _result.verdict.labelTr,
                              foregroundColor: verdictColors.foreground,
                              backgroundColor: verdictColors.background,
                            ),
                            const SizedBox(height: 8),
                            Text(
                              widget.product.name,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${widget.product.brand} • ${widget.product.category}',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Barkod: ${widget.product.barcode}',
                              style: Theme.of(context).textTheme.labelSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    _result.summary,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Icon(
                        _scanSaved ? Icons.check_circle : Icons.history,
                        size: 16,
                        color: _scanSaved
                            ? AppTheme.safeColor
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        _scanSaved
                            ? 'Tarama geçmişine kaydedildi'
                            : 'Geçmiş kaydı isteğe bağlıdır',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: _scanSaved
                              ? AppTheme.safeColor
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                          fontWeight: _scanSaved
                              ? FontWeight.w600
                              : FontWeight.w400,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (_result.hasAllergyWarning) ...[
            const SizedBox(height: 12),
            Card(
              color: AppTheme.riskContainer,
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: AppTheme.riskColor,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Alerji Uyarıları',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: AppTheme.riskColor,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ..._result.allergyWarnings.map(
                      (warning) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• $warning',
                          style: const TextStyle(
                            color: AppTheme.riskColor,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Card(
            child: TabBar(
              controller: _tabController,
              tabs: [
                Tab(text: 'Güvenli (${safeItems.length})'),
                Tab(text: 'Dikkat (${cautionItems.length})'),
                Tab(text: 'Riskli (${riskItems.length})'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (activeItems.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Text(
                  emptyTabMessage,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            ...activeItems.map((assessment) {
              final levelColors = AppTheme.riskLevelColors(assessment.level);
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                assessment.ingredient,
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                            StatusBadge(
                              label: assessment.isAllergenMatch
                                  ? 'Alerjen'
                                  : assessment.level.labelTr,
                              foregroundColor: levelColors.foreground,
                              backgroundColor: levelColors.background,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          assessment.reason,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border(
              top: BorderSide(
                color: Theme.of(context).colorScheme.outlineVariant
                    .withAlpha(140),
              ),
            ),
          ),
          child: Row(
            children: [
              if (!_scanSaved) ...[
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _isSavingScan ? null : _saveScanToHistory,
                    icon: const Icon(Icons.bookmark_add_outlined),
                    label: const Text('Geçmişe Kaydet'),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: FilledButton.icon(
                  key: const Key('add_to_inventory_button'),
                  onPressed: _isAddingInventory ? null : _addToInventory,
                  icon: const Icon(Icons.inventory_2_outlined),
                  label: const Text('Ürünlerime Ekle'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreGauge extends StatelessWidget {
  const _ScoreGauge({
    required this.score,
    required this.foreground,
    required this.background,
  });

  final int score;
  final Color foreground;
  final Color background;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 76,
      height: 76,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: score / 100,
            strokeWidth: 7,
            backgroundColor: background,
            color: foreground,
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$score',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: foreground,
                    height: 1.0,
                  ),
                ),
                Text(
                  '/100',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: foreground,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
