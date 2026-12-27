import 'package:flutter/material.dart';

import '../state/skin_safe_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/status_badge.dart';

/// Interactive ingredient glossary classified dynamically for the user's
/// active [SkinSafeController.profile].
class IngredientDictionaryScreen extends StatefulWidget {
  const IngredientDictionaryScreen({super.key, required this.controller});

  final SkinSafeController controller;

  @override
  State<IngredientDictionaryScreen> createState() =>
      _IngredientDictionaryScreenState();
}

class _IngredientDictionaryScreenState
    extends State<IngredientDictionaryScreen> {
  static const List<String> _commonIngredients = [
    'Aqua',
    'Glycerin',
    'Niacinamide',
    'Panthenol',
    'Sodium Hyaluronate',
    'Ceramide NP',
    'Centella Asiatica',
    '1,2-Hexanediol',
    'Salicylic Acid',
    'Glycolic Acid',
    'Retinol',
    'Ascorbic Acid',
    'Butyrospermum Parkii Butter',
    'Cocos Nucifera Oil',
    'Parfum',
    'Alcohol Denat.',
    'Cetyl Alcohol',
    'Methylparaben',
    'Propylparaben',
    'Sodium Lauryl Sulfate',
    'Linalool',
    'Limonene',
  ];

  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('İçerik Sözlüğü')),
      body: ListenableBuilder(
        listenable: widget.controller,
        builder: (context, _) {
          final profile = widget.controller.profile;
          final engine = widget.controller.analysisEngine;
          final trimmed = _query.trim();

          final filtered = _commonIngredients
              .where(
                (item) =>
                    trimmed.isEmpty ||
                    item.toLowerCase().contains(trimmed.toLowerCase()),
              )
              .toList(growable: true);

          if (trimmed.isNotEmpty &&
              !filtered.any(
                (item) => item.toLowerCase() == trimmed.toLowerCase(),
              )) {
            filtered.insert(0, trimmed);
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _searchController,
                      decoration: InputDecoration(
                        hintText: 'INCI veya Türkçe içerik ara (ör. Parfüm)...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: trimmed.isEmpty
                            ? null
                            : IconButton(
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _query = '');
                                },
                                icon: const Icon(Icons.clear),
                              ),
                      ),
                      onChanged: (value) => setState(() => _query = value),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Aktif profile göre sınıflandırılıyor: '
                      '${formatSkinTypeLabel(profile.skinType)} • '
                      'Hassasiyet ${profile.sensitivityLevel}/5',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final assessment = engine.classifyIngredient(
                      filtered[index],
                      profile: profile,
                    );
                    final colors = AppTheme.riskLevelColors(assessment.level);

                    return Card(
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
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleSmall
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                StatusBadge(
                                  label: assessment.level.labelTr,
                                  foregroundColor: colors.foreground,
                                  backgroundColor: colors.background,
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
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
