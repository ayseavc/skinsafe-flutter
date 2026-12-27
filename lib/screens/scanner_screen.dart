import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/product.dart';
import '../state/skin_safe_controller.dart';
import 'analysis_result_screen.dart';

/// Optional builder hook for integrating a real camera scanner widget while
/// guaranteeing a safe fallback on unsupported platforms, emulators, and tests.
typedef CameraScannerBuilder = Widget Function(
  BuildContext context,
  ValueChanged<String> onBarcodeDetected,
);

/// Barcode scanning and manual/quick-pick product selection screen.
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({
    super.key,
    required this.controller,
    this.cameraBuilder,
  });

  final SkinSafeController controller;
  final CameraScannerBuilder? cameraBuilder;

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final TextEditingController _barcodeController = TextEditingController();
  bool _isSearching = false;
  bool _cameraFailed = false;

  bool get _supportsLiveCamera {
    if (widget.cameraBuilder == null || _cameraFailed || kIsWeb) {
      return false;
    }
    return defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS;
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    super.dispose();
  }

  Future<void> _analyzeBarcode(String rawBarcode) async {
    final barcode = rawBarcode.trim();
    if (barcode.isEmpty) {
      _showMessage('Lütfen bir barkod numarası girin veya örnek ürün seçin.');
      return;
    }

    setState(() => _isSearching = true);
    try {
      final product = await widget.controller.findProductByBarcode(barcode);
      if (!mounted) {
        return;
      }

      if (product != null) {
        _openAnalysisResult(product);
        return;
      }

      final createdProduct = await _promptCreateMissingProduct(barcode);
      if (createdProduct != null && mounted) {
        _openAnalysisResult(createdProduct);
      }
    } finally {
      if (mounted) {
        setState(() => _isSearching = false);
      }
    }
  }

  void _openAnalysisResult(Product product) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnalysisResultScreen(
          controller: widget.controller,
          product: product,
          recordScanOnOpen: true,
        ),
      ),
    );
  }

  Future<Product?> _promptCreateMissingProduct(String barcode) async {
    final nameController = TextEditingController();
    final brandController = TextEditingController();
    final categoryController = TextEditingController(text: 'Cilt Bakımı');
    final ingredientsController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final created = await showDialog<Product>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ürün Bulunamadı'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '"$barcode" barkodlu ürün veritabanında kayıtlı değil. '
                  'İçeriklerini girip hemen analiz edebilirsiniz.',
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Ürün Adı'),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Ürün adı zorunludur'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: brandController,
                  decoration: const InputDecoration(labelText: 'Marka'),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Marka zorunludur'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: categoryController,
                  decoration: const InputDecoration(labelText: 'Kategori'),
                  validator: (value) => (value == null || value.trim().isEmpty)
                      ? 'Kategori zorunludur'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: ingredientsController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'İçerikler (virgülle ayırın)',
                    hintText: 'Örn: Aqua, Glycerin, Niacinamide, Parfum',
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('İptal'),
          ),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) {
                return;
              }
              final parsedIngredients = ingredientsController.text
                  .split(',')
                  .map((e) => e.trim())
                  .where((e) => e.isNotEmpty)
                  .toList(growable: false);

              Navigator.of(dialogContext).pop(
                Product(
                  barcode: barcode,
                  name: nameController.text.trim(),
                  brand: brandController.text.trim(),
                  category: categoryController.text.trim(),
                  ingredients: parsedIngredients,
                ),
              );
            },
            child: const Text('Kaydet ve Analiz Et'),
          ),
        ],
      ),
    );

    nameController.dispose();
    brandController.dispose();
    categoryController.dispose();
    ingredientsController.dispose();

    if (created != null) {
      await widget.controller.saveProduct(created);
    }
    return created;
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Barkod Tara')),
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final products = widget.controller.products;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              _buildScannerArea(context),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Manuel Barkod Girişi',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('manual_barcode_field'),
                        controller: _barcodeController,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          labelText: 'Barkod Numarası',
                          hintText: 'Örn: SAMPLE-00000001',
                          prefixIcon: const Icon(Icons.qr_code),
                          suffixIcon: IconButton(
                            tooltip: 'Temizle',
                            onPressed: () => _barcodeController.clear(),
                            icon: const Icon(Icons.clear),
                          ),
                        ),
                        onSubmitted: _analyzeBarcode,
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        key: const Key('manual_barcode_analyze_button'),
                        onPressed: _isSearching
                            ? null
                            : () => _analyzeBarcode(_barcodeController.text),
                        icon: _isSearching
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.science_outlined),
                        label: const Text('Analiz Et'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Örnek Ürünlerle Hızlı Analiz',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Kayıtlı ürünlerden birini seçerek doğrudan analiz sonucuna geçebilirsiniz.',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              ...products.map(
                (product) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      leading: CircleAvatar(
                        backgroundColor: Theme.of(context)
                            .colorScheme
                            .primaryContainer,
                        child: Icon(
                          Icons.spa_outlined,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      title: Text(
                        product.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${product.brand} • ${product.category}\n${product.barcode}',
                      ),
                      isThreeLine: true,
                      trailing: FilledButton.tonal(
                        onPressed: () => _openAnalysisResult(product),
                        child: const Text('Seç'),
                      ),
                      onTap: () => _openAnalysisResult(product),
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildScannerArea(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (_supportsLiveCamera) {
      try {
        return ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: SizedBox(
            height: 200,
            child: widget.cameraBuilder!(context, (barcode) {
              _barcodeController.text = barcode;
              _analyzeBarcode(barcode);
            }),
          ),
        );
      } catch (_) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() => _cameraFailed = true);
          }
        });
      }
    }

    return Card(
      color: colorScheme.surfaceContainerHighest.withAlpha(110),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: colorScheme.primary.withAlpha(90),
                  width: 1.5,
                ),
              ),
              child: Icon(
                Icons.qr_code_scanner,
                size: 42,
                color: colorScheme.primary,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Kamera Önizlemesi Kullanılamıyor',
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 4),
            Text(
              'Masaüstü, emülatör veya kamerasız ortamlarda güvenli manuel barkod girişi ve örnek ürün seçimi aktiftir.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}
