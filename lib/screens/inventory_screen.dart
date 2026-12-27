import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../models/inventory_item.dart';
import '../state/skin_safe_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/inventory_item_dialog.dart';
import '../widgets/status_badge.dart';

/// Inventory and shelf-life / PAO tracking screen ("Takvim / Ürünlerim").
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key, required this.controller});

  final SkinSafeController controller;

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  ExpiryStatus? _statusFilter;

  Future<void> _addNewItem() async {
    final products = widget.controller.products;
    if (products.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Eklenecek kayıtlı ürün bulunamadı.')),
      );
      return;
    }

    final formResult = await showInventoryItemDialog(
      context,
      products: products,
      initialReferenceDate: widget.controller.now,
    );
    if (formResult == null || !mounted) {
      return;
    }

    await widget.controller.addInventoryItem(
      productBarcode: formResult.productBarcode,
      openedAt: formResult.openedAt,
      expiryDate: formResult.expiryDate,
    );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Ürün takvime eklendi.')));
  }

  Future<void> _editItem(InventoryItem item) async {
    final formResult = await showInventoryItemDialog(
      context,
      products: widget.controller.products,
      initialReferenceDate: widget.controller.now,
      existingItem: item,
    );
    if (formResult == null || !mounted) {
      return;
    }

    await widget.controller.updateInventoryItem(
      InventoryItem(
        id: item.id,
        productBarcode: item.productBarcode,
        openedAt: formResult.openedAt,
        expiryDate: formResult.expiryDate,
      ),
    );
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Ürün tarihleri güncellendi.')),
    );
  }

  Future<void> _deleteItem(InventoryItem item) async {
    if (item.id == null) {
      return;
    }
    await widget.controller.deleteInventoryItem(item.id!);
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Ürün envanterden silindi.')));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Takvim / Ürünlerim')),
      floatingActionButton: FloatingActionButton.extended(
        key: const Key('add_inventory_fab'),
        onPressed: _addNewItem,
        icon: const Icon(Icons.add),
        label: const Text('Ürün Ekle'),
      ),
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final entries = widget.controller.inventoryItems
              .map(
                (item) => (
                  item: item,
                  evaluation: widget.controller.evaluateInventoryItem(item),
                  product: widget.controller.findCachedProduct(
                    item.productBarcode,
                  ),
                ),
              )
              .toList(growable: false);

          final expiringCount = entries
              .where((e) => e.evaluation.status == ExpiryStatus.expiringSoon)
              .length;
          final expiredCount = entries
              .where((e) => e.evaluation.status == ExpiryStatus.expired)
              .length;

          final filtered = _statusFilter == null
              ? entries
              : entries
                    .where((e) => e.evaluation.status == _statusFilter)
                    .toList(growable: false);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
            children: [
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      label: 'Toplam',
                      value: '${entries.length}',
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatCard(
                      label: 'Yaklaşan',
                      value: '$expiringCount',
                      color: AppTheme.cautionColor,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatCard(
                      label: 'Süresi Dolmuş',
                      value: '$expiredCount',
                      color: AppTheme.riskColor,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Tümü'),
                      selected: _statusFilter == null,
                      onSelected: (_) => setState(() => _statusFilter = null),
                    ),
                    const SizedBox(width: 8),
                    ...ExpiryStatus.values.map(
                      (status) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(status.labelTr),
                          selected: _statusFilter == status,
                          onSelected: (_) =>
                              setState(() => _statusFilter = status),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      children: [
                        Icon(
                          Icons.event_note_outlined,
                          size: 38,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          entries.isEmpty
                              ? 'Henüz kayıtlı ürününüz yok.'
                              : 'Seçili filtrede ürün bulunamadı.',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Açılış ve son kullanma tarihlerini ekleyerek ürünlerinizin raf ömrünü takip edebilirsiniz.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                )
              else
                ...filtered.map((entry) {
                  final item = entry.item;
                  final eval = entry.evaluation;
                  final product = entry.product;
                  final colors = AppTheme.expiryStatusColors(eval.status);

                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        product?.name ?? item.productBarcode,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        product?.brand ?? item.productBarcode,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: Theme.of(context)
                                                  .colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                StatusBadge(
                                  label: eval.status.labelTr,
                                  foregroundColor: colors.foreground,
                                  backgroundColor: colors.background,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                if (eval.remainingDays != null)
                                  Chip(
                                    avatar: const Icon(
                                      Icons.timelapse,
                                      size: 16,
                                    ),
                                    label: Text(
                                      eval.isExpired
                                          ? '${eval.remainingDays!.abs()} gün geçti'
                                          : '${eval.remainingDays} gün (${eval.remainingMonths ?? 0} ay) kaldı',
                                    ),
                                  ),
                                Chip(
                                  avatar: const Icon(
                                    Icons.lock_open_outlined,
                                    size: 16,
                                  ),
                                  label: Text(
                                    item.openedAt != null
                                        ? 'Açılış: ${formatTurkishDate(item.openedAt!)}'
                                        : 'Açılmamış',
                                  ),
                                ),
                                Chip(
                                  avatar: const Icon(
                                    Icons.event_outlined,
                                    size: 16,
                                  ),
                                  label: Text(
                                    item.expiryDate != null
                                        ? 'SKT: ${formatTurkishDate(item.expiryDate!)}'
                                        : 'SKT: Belirtilmedi',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    eval.summary,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Tarihleri Düzenle',
                                  onPressed: () => _editItem(item),
                                  icon: const Icon(
                                    Icons.edit_calendar_outlined,
                                  ),
                                ),
                                IconButton(
                                  key: item.id != null
                                      ? Key('delete_inventory_${item.id}')
                                      : null,
                                  tooltip: 'Sil',
                                  onPressed: () => _deleteItem(item),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: AppTheme.riskColor,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
            ],
          );
        },
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall,
            ),
          ],
        ),
      ),
    );
  }
}
