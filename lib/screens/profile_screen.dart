import 'package:flutter/material.dart';

import '../models/user_profile.dart';
import '../state/skin_safe_controller.dart';
import '../widgets/status_badge.dart';

/// Profile editor screen for configuring skin type, sensitivity level (1-5),
/// and allergy tags persisted to SQLite (`user_profiles`).
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.controller});

  final SkinSafeController controller;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const List<String> _skinTypeOptions = [
    'Normal',
    'Kuru',
    'Yağlı',
    'Karma',
    'Hassas',
    'Akneli',
  ];

  static const List<String> _commonAllergies = [
    'Parfüm',
    'Alkol',
    'Paraben',
    'Sülfat',
    'Linalool',
    'Salisilik Asit',
    'Retinol',
    'Hindistan Cevizi Yağı',
  ];

  final TextEditingController _allergyInputController = TextEditingController();
  late String _skinType;
  late int _sensitivityLevel;
  late List<String> _allergies;
  int? _syncedProfileId;
  bool _hasLocalEdits = false;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _syncFromController(widget.controller.profile);
    widget.controller.addListener(_handleControllerUpdate);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleControllerUpdate);
    _allergyInputController.dispose();
    super.dispose();
  }

  void _handleControllerUpdate() {
    if (!mounted || _hasLocalEdits) {
      return;
    }
    final latest = widget.controller.profile;
    if (latest.id != _syncedProfileId) {
      setState(() => _syncFromController(latest));
    }
  }

  void _syncFromController(UserProfile profile) {
    _syncedProfileId = profile.id;
    _skinType = formatSkinTypeLabel(profile.skinType);
    if (!_skinTypeOptions.contains(_skinType)) {
      _skinType = _skinTypeOptions.first;
    }
    _sensitivityLevel = profile.sensitivityLevel;
    _allergies = List<String>.of(profile.allergies);
  }

  void _addAllergy(String rawValue) {
    final trimmed = rawValue.trim();
    if (trimmed.isEmpty) {
      return;
    }
    final exists = _allergies.any(
      (item) => item.toLowerCase() == trimmed.toLowerCase(),
    );
    if (!exists) {
      setState(() {
        _allergies.add(trimmed);
        _hasLocalEdits = true;
      });
    }
    _allergyInputController.clear();
  }

  void _removeAllergy(String value) {
    setState(() {
      _allergies.remove(value);
      _hasLocalEdits = true;
    });
  }

  Future<void> _saveProfile() async {
    if (_isSaving) {
      return;
    }
    setState(() => _isSaving = true);
    try {
      final saved = await widget.controller.saveProfile(
        UserProfile(
          id: widget.controller.profile.id,
          skinType: _skinType,
          sensitivityLevel: _sensitivityLevel,
          allergies: _allergies,
        ),
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _hasLocalEdits = false;
        _syncFromController(saved);
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Profil kaydedildi.')));
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  String _sensitivityDescription(int level) {
    switch (level) {
      case 1:
        return 'Çok Düşük (Dayanıklı)';
      case 2:
        return 'Düşük';
      case 3:
        return 'Orta';
      case 4:
        return 'Yüksek';
      default:
        return 'Çok Yüksek (Reaktif)';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Cilt Tipi',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _skinTypeOptions
                          .map(
                            (option) => ChoiceChip(
                              label: Text(option),
                              selected: _skinType == option,
                              onSelected: (_) => setState(() {
                                _skinType = option;
                                _hasLocalEdits = true;
                              }),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Hassasiyet Seviyesi',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '$_sensitivityLevel / 5',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _sensitivityDescription(_sensitivityLevel),
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Slider(
                      key: const Key('sensitivity_slider'),
                      value: _sensitivityLevel.toDouble(),
                      min: 1,
                      max: 5,
                      divisions: 4,
                      label: '$_sensitivityLevel',
                      onChanged: (value) => setState(() {
                        _sensitivityLevel = value.round();
                        _hasLocalEdits = true;
                      }),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: List.generate(5, (index) {
                        final level = index + 1;
                        return ChoiceChip(
                          key: Key('sensitivity_chip_$level'),
                          label: Text('$level'),
                          selected: _sensitivityLevel == level,
                          onSelected: (_) => setState(() {
                            _sensitivityLevel = level;
                            _hasLocalEdits = true;
                          }),
                        );
                      }),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Alerji ve Kaçınılan İçerikler',
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            key: const Key('allergy_input_field'),
                            controller: _allergyInputController,
                            textInputAction: TextInputAction.done,
                            decoration: const InputDecoration(
                              hintText: 'Örn: Parfüm, Linalool, Sülfat',
                            ),
                            onSubmitted: _addAllergy,
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.tonal(
                          key: const Key('add_allergy_button'),
                          onPressed: () =>
                              _addAllergy(_allergyInputController.text),
                          child: const Text('Ekle'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (_allergies.isEmpty)
                      Text(
                        'Henüz alerji etiketi eklenmedi.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: _allergies
                            .map(
                              (allergy) => InputChip(
                                label: Text(allergy),
                                onDeleted: () => _removeAllergy(allergy),
                              ),
                            )
                            .toList(),
                      ),
                    const SizedBox(height: 12),
                    Text(
                      'Hızlı Ekle',
                      style: Theme.of(context).textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _commonAllergies
                          .where(
                            (item) => !_allergies.any(
                              (existing) =>
                                  existing.toLowerCase() == item.toLowerCase(),
                            ),
                          )
                          .map(
                            (suggestion) => ActionChip(
                              label: Text('+ $suggestion'),
                              onPressed: () => _addAllergy(suggestion),
                            ),
                          )
                          .toList(),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              key: const Key('save_profile_button'),
              onPressed: _isSaving ? null : _saveProfile,
              icon: _isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Profili Kaydet'),
            ),
          ],
        ),
      ),
    );
  }
}
