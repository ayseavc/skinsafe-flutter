import 'package:flutter/material.dart';

import '../models/analysis_result.dart';
import '../models/product.dart';
import '../models/user_profile.dart';
import '../state/skin_safe_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/status_badge.dart';
import 'analysis_result_screen.dart';
import 'ingredient_dictionary_screen.dart';

/// Home dashboard showing the user's skin profile summary, quick actions,
/// and recent barcode scan history.
class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.onSelectTab,
  });

  final SkinSafeController controller;
  final ValueChanged<int> onSelectTab;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('SkinSafe'),
        actions: [
          IconButton(
            tooltip: 'Yenile',
            onPressed: controller.loadAll,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: controller,
        builder: (context, _) {
          if (controller.isLoading && controller.products.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }

          final profile = controller.profile;
          final scans = controller.scanHistory;
          final expiringOrExpiredCount = controller.inventoryItems.where((
            item,
          ) {
            final status = controller.evaluateInventoryItem(item).status;
            return status != ExpiryStatus.ok;
          }).length;

          return RefreshIndicator(
            onRefresh: controller.loadAll,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                if (controller.errorMessage != null) ...[
                  Card(
                    color: AppTheme.riskContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        controller.errorMessage!,
                        style: const TextStyle(color: AppTheme.riskColor),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                _ProfileSummaryCard(
                  profile: profile,
                  hasSavedProfile: controller.hasSavedProfile,
                  onEditProfile: () => onSelectTab(3),
                ),
                const SizedBox(height: 20),
                Text(
                  'Hızlı İşlemler',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.55,
                  children: [
                    _QuickActionCard(
                      icon: Icons.qr_code_scanner,
                      title: 'Barkod Tara',
                      subtitle: 'Ürün uyumluluk analizi',
                      onTap: () => onSelectTab(1),
                    ),
                    _QuickActionCard(
                      icon: Icons.health_and_safety_outlined,
                      title: 'Alerji Profilim',
                      subtitle: '${profile.allergies.length} kayıtlı alerjen',
                      onTap: () => onSelectTab(3),
                    ),
                    _QuickActionCard(
                      icon: Icons.menu_book_outlined,
                      title: 'İçerik Sözlüğü',
                      subtitle: 'INCI / Türkçe rehber',
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => IngredientDictionaryScreen(
                              controller: controller,
                            ),
                          ),
                        );
                      },
                    ),
                    _QuickActionCard(
                      icon: Icons.event_available_outlined,
                      title: 'Son Kullanım Takibi',
                      subtitle: expiringOrExpiredCount > 0
                          ? '$expiringOrExpiredCount uyarı bekliyor'
                          : '${controller.inventoryItems.length} kayıtlı ürün',
                      badgeText: expiringOrExpiredCount > 0
                          ? '$expiringOrExpiredCount'
                          : null,
                      onTap: () => onSelectTab(2),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Son Taramalar',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (scans.isNotEmpty)
                      Text(
                        '${scans.length} kayıt',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                if (scans.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          Icon(
                            Icons.history_toggle_off,
                            size: 36,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Henüz taranmış ürün yok.',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'İlk ürününüzü tarayarak cilt uyumluluğunu ve alerjen risklerini görün.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                          FilledButton.tonalIcon(
                            onPressed: () => onSelectTab(1),
                            icon: const Icon(Icons.qr_code_scanner),
                            label: const Text('Barkod Taramaya Git'),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  ...scans.take(10).map((scan) {
                    final product = controller.findCachedProduct(
                      scan.productBarcode,
                    );
                    final colors = AppTheme.scanVerdictColors(scan.verdict);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Card(
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          leading: CircleAvatar(
                            backgroundColor: colors.background,
                            foregroundColor: colors.foreground,
                            child: Text(
                              '${scan.score}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                          ),
                          title: Text(
                            product?.name ?? scan.productBarcode,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${product?.brand ?? 'Kayıtlı Ürün'} • '
                            '${formatTurkishDateTime(scan.scannedAt)}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: StatusBadge(
                            label: AppTheme.scanVerdictLabel(scan.verdict),
                            foregroundColor: colors.foreground,
                            backgroundColor: colors.background,
                          ),
                          onTap: product == null
                              ? null
                              : () => _openAnalysis(context, product),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          );
        },
      ),
    );
  }

  void _openAnalysis(BuildContext context, Product product) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AnalysisResultScreen(
          controller: controller,
          product: product,
          recordScanOnOpen: false,
        ),
      ),
    );
  }
}

class _ProfileSummaryCard extends StatelessWidget {
  const _ProfileSummaryCard({
    required this.profile,
    required this.hasSavedProfile,
    required this.onEditProfile,
  });

  final UserProfile profile;
  final bool hasSavedProfile;
  final VoidCallback onEditProfile;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final allergies = profile.allergies;

    return Card(
      color: colorScheme.primaryContainer.withAlpha(110),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.face_retouching_natural, color: colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Cilt Profili Özeti',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                TextButton(
                  onPressed: onEditProfile,
                  child: Text(hasSavedProfile ? 'Düzenle' : 'Oluştur'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(
                  avatar: const Icon(Icons.water_drop_outlined, size: 16),
                  label: Text(
                    'Cilt Tipi: ${formatSkinTypeLabel(profile.skinType)}',
                  ),
                ),
                Chip(
                  avatar: const Icon(Icons.tune, size: 16),
                  label: Text('Hassasiyet: ${profile.sensitivityLevel}/5'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (allergies.isEmpty)
              Text(
                hasSavedProfile ? 'Kayıtlı alerjen bulunmuyor.' : 'Varsayılan profil kullanılıyor. Profil sekmesinden cilt tipinizi ve alerjilerinizi kaydedebilirsiniz.',
                style: Theme.of(context).textTheme.bodySmall
                    ?.copyWith(color: colorScheme.onSurfaceVariant),
              )
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: allergies
                    .map(
                      (allergy) => StatusBadge(
                        label: allergy,
                        foregroundColor: AppTheme.riskColor,
                        backgroundColor: AppTheme.riskContainer,
                        icon: Icons.warning_amber_rounded,
                      ),
                    )
                    .toList(),
              ),
          ],
        ),
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badgeText,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, color: colorScheme.primary),
                  if (badgeText != null)
                    StatusBadge(
                      label: badgeText!,
                      foregroundColor: AppTheme.cautionColor,
                      backgroundColor: AppTheme.cautionContainer,
                    ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall
                        ?.copyWith(color: colorScheme.onSurfaceVariant),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
