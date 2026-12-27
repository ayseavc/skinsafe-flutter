import 'package:flutter/material.dart';

import '../models/inventory_item.dart';
import '../models/product.dart';
import 'status_badge.dart';

/// Result returned by [showInventoryItemDialog].
class InventoryItemFormResult {
  const InventoryItemFormResult({
    required this.productBarcode,
    required this.openedAt,
    required this.expiryDate,
  });

  final String productBarcode;
  final DateTime? openedAt;
  final DateTime? expiryDate;
}

/// Opens a Material 3 dialog to create or edit an [InventoryItem] with
/// nullable opening and expiry dates.
Future<InventoryItemFormResult?> showInventoryItemDialog(
  BuildContext context, {
  required List<Product> products,
  required DateTime initialReferenceDate,
  String? lockedProductBarcode,
  InventoryItem? existingItem,
}) {
  return showDialog<InventoryItemFormResult>(
    context: context,
    builder: (dialogContext) => _InventoryItemDialog(
      products: products,
      initialReferenceDate: initialReferenceDate,
      lockedProductBarcode: lockedProductBarcode,
      existingItem: existingItem,
    ),
  );
}

class _InventoryItemDialog extends StatefulWidget {
  const _InventoryItemDialog({
    required this.products,
    required this.initialReferenceDate,
    this.lockedProductBarcode,
    this.existingItem,
  });

  final List<Product> products;
  final DateTime initialReferenceDate;
  final String? lockedProductBarcode;
  final InventoryItem? existingItem;

  @override
  State<_InventoryItemDialog> createState() => _InventoryItemDialogState();
}

class _InventoryItemDialogState extends State<_InventoryItemDialog> {
  late String? _selectedBarcode;
  DateTime? _openedAt;
  DateTime? _expiryDate;

  @override
  void initState() {
    super.initState();
    _selectedBarcode =
        widget.lockedProductBarcode ??
        widget.existingItem?.productBarcode ??
        (widget.products.isNotEmpty ? widget.products.first.barcode : null);
    _openedAt = widget.existingItem?.openedAt;
    _expiryDate = widget.existingItem?.expiryDate;
  }

  Future<void> _pickDate({required bool isOpenedDate}) async {
    final current = isOpenedDate ? _openedAt : _expiryDate;
    final ref = widget.initialReferenceDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: current ?? ref,
      firstDate: DateTime(ref.year - 5),
      lastDate: DateTime(ref.year + 10),
    );
    if (picked == null || !mounted) {
      return;
    }
    setState(() {
      if (isOpenedDate) {
        _openedAt = picked;
      } else {
        _expiryDate = picked;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.existingItem != null;
    final canSelectProduct =
        !isEditing &&
        widget.lockedProductBarcode == null &&
        widget.products.isNotEmpty;

    return AlertDialog(
      title: Text(isEditing ? 'Tarihleri Güncelle' : 'Ürünlerime Ekle'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (canSelectProduct) ...[
              DropdownButtonFormField<String>(
                initialValue: _selectedBarcode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Ürün Seçin'),
                items: widget.products
                    .map(
                      (product) => DropdownMenuItem<String>(
                        value: product.barcode,
                        child: Text(
                          '${product.name} (${product.brand})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _selectedBarcode = value),
              ),
              const SizedBox(height: 16),
            ] else if (_selectedBarcode != null) ...[
              Text(
                _resolveProductName(_selectedBarcode!),
                style: Theme.of(context).textTheme.titleSmall
                    ?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
            ],
            _DateSelectorRow(
              label: 'Açılış Tarihi (opsiyonel)',
              value: _openedAt,
              emptyText: 'Açılmamış (belirtilmedi)',
              onPick: () => _pickDate(isOpenedDate: true),
              onClear: _openedAt == null
                  ? null
                  : () => setState(() => _openedAt = null),
            ),
            const SizedBox(height: 12),
            _DateSelectorRow(
              label: 'Son Kullanma Tarihi / SKT (opsiyonel)',
              value: _expiryDate,
              emptyText: 'Belirtilmedi',
              onPick: () => _pickDate(isOpenedDate: false),
              onClear: _expiryDate == null
                  ? null
                  : () => setState(() => _expiryDate = null),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('İptal'),
        ),
        FilledButton(
          onPressed: _selectedBarcode == null
              ? null
              : () => Navigator.of(context).pop(
                  InventoryItemFormResult(
                    productBarcode: _selectedBarcode!,
                    openedAt: _openedAt,
                    expiryDate: _expiryDate,
                  ),
                ),
          child: Text(isEditing ? 'Güncelle' : 'Kaydet'),
        ),
      ],
    );
  }

  String _resolveProductName(String barcode) {
    for (final product in widget.products) {
      if (product.barcode == barcode) {
        return '${product.name} • ${product.brand}';
      }
    }
    return barcode;
  }
}

class _DateSelectorRow extends StatelessWidget {
  const _DateSelectorRow({
    required this.label,
    required this.value,
    required this.emptyText,
    required this.onPick,
    required this.onClear,
  });

  final String label;
  final DateTime? value;
  final String emptyText;
  final VoidCallback onPick;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: Theme.of(context).textTheme.labelMedium
              ?.copyWith(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.calendar_today_outlined, size: 16),
                label: Text(
                  value == null ? emptyText : formatTurkishDate(value!),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (onClear != null) ...[
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Tarihi temizle',
                onPressed: onClear,
                icon: const Icon(Icons.clear),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
