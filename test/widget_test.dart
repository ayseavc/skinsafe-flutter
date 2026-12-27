import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:skinsafe/db/db_helper.dart';
import 'package:skinsafe/main.dart';
import 'package:skinsafe/models/inventory_item.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Pumps frames while flushing real async isolate work from `sqflite_common_ffi`.
Future<void> settleWithDb(WidgetTester tester, {Finder? waitFor}) async {
  for (var i = 0; i < 20; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
    if (waitFor != null && waitFor.evaluate().isNotEmpty) {
      break;
    }
  }
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late Directory tempDir;
  var dbIndex = 0;
  final fixedNow = DateTime(2026, 12, 27, 12, 0);

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('skinsafe_widget_test_');
    dbIndex++;
    final dbPath = p.join(tempDir.path, 'widget_$dbIndex.db');
    await DbHelper.instance.resetForTesting(
      databasePath: dbPath,
      deleteExisting: true,
    );
  });

  tearDown(() async {
    await DbHelper.instance.resetForTesting();
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  testWidgets(
    'Bottom navigation, profile save, scan flow, and add to inventory',
    (WidgetTester tester) async {
      await tester.pumpWidget(SkinSafeApp(nowProvider: () => fixedNow));
      await settleWithDb(tester, waitFor: find.text('Cilt Profili Özeti'));

      // 4-tab bottom navigation bar & Home quick actions.
      final navBar = find.byType(NavigationBar);
      expect(navBar, findsOneWidget);
      expect(
        find.descendant(of: navBar, matching: find.text('Ana Sayfa')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: navBar, matching: find.text('Tara')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: navBar, matching: find.text('Takvim')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: navBar, matching: find.text('Profil')),
        findsOneWidget,
      );

      expect(find.text('Barkod Tara'), findsWidgets);
      expect(find.text('Alerji Profilim'), findsOneWidget);
      expect(find.text('İçerik Sözlüğü'), findsOneWidget);
      expect(find.text('Son Kullanım Takibi'), findsOneWidget);

      // Switch to Profil tab, set skinType=Hassas, sensitivity=4, allergy=Parfüm.
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Profil')),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(ChoiceChip, 'Hassas'));
      await tester.tap(find.byKey(const Key('sensitivity_chip_4')));
      await tester.enterText(
        find.byKey(const Key('allergy_input_field')),
        'Parfüm',
      );
      await tester.tap(find.byKey(const Key('add_allergy_button')));
      await tester.pumpAndSettle();

      final saveProfileBtn = find.byKey(const Key('save_profile_button'));
      await tester.ensureVisible(saveProfileBtn);
      await tester.tap(saveProfileBtn);
      await settleWithDb(tester, waitFor: find.text('Profil kaydedildi.'));

      final savedProfile = await tester.runAsync(
        () => DbHelper.instance.getUserProfile(),
      );
      expect(savedProfile, isNotNull);
      expect(savedProfile!.skinType, 'Hassas');
      expect(savedProfile.sensitivityLevel, 4);
      expect(savedProfile.allergies, contains('Parfüm'));

      // Verify Ana Sayfa reflects updated profile summary.
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Ana Sayfa')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Cilt Tipi: Hassas'), findsOneWidget);
      expect(find.text('Hassasiyet: 4/5'), findsOneWidget);

      // Switch to Tara tab and analyze seed product with Parfum (SAMPLE-00000003).
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Tara')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Kamera Önizlemesi Kullanılamıyor'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('manual_barcode_field')),
        'SAMPLE-00000003',
      );
      await tester.tap(find.byKey(const Key('manual_barcode_analyze_button')));
      await settleWithDb(tester, waitFor: find.text('Analiz Sonucu'));

      expect(find.text('Sample Botanical Glow Serum'), findsOneWidget);
      expect(find.text('Kaçınılmalı'), findsOneWidget);
      expect(find.text('Alerji Uyarıları'), findsOneWidget);
      expect(find.text('Güvenli (2)'), findsOneWidget);
      expect(find.text('Dikkat (1)'), findsOneWidget);
      expect(find.text('Riskli (2)'), findsOneWidget);

      // Switch to Riskli tab and verify allergen badge appears.
      final riskTabFinder = find.text('Riskli (2)');
      await tester.scrollUntilVisible(
        riskTabFinder,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(riskTabFinder);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Parfum'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Parfum'), findsOneWidget);

      // Confirm scan_history entry was saved automatically.
      await settleWithDb(
        tester,
        waitFor: find.text('Tarama geçmişine kaydedildi'),
      );
      final scans = await tester.runAsync(
        () => DbHelper.instance.getAllScanHistory(),
      );
      expect(scans, hasLength(1));
      expect(scans!.first.productBarcode, 'SAMPLE-00000003');
      expect(scans.first.verdict, 'avoid');

      // Tap "Ürünlerime Ekle" and confirm saving InventoryItem.
      await tester.tap(find.byKey(const Key('add_to_inventory_button')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Kaydet'));
      await settleWithDb(
        tester,
        waitFor: find.text('Ürün, Ürünlerim takvimine eklendi.'),
      );

      final inventory = await tester.runAsync(
        () => DbHelper.instance.getAllInventoryItems(),
      );
      expect(inventory, hasLength(1));
      expect(inventory!.first.productBarcode, 'SAMPLE-00000003');

      // Go back to main shell and verify Ana Sayfa shows the recent scan.
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Ana Sayfa')),
      );
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Sample Botanical Glow Serum'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Sample Botanical Glow Serum'), findsOneWidget);

      // Switch to Takvim tab and verify the added item is listed.
      await tester.tap(
        find.descendant(of: navBar, matching: find.text('Takvim')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Sample Botanical Glow Serum'), findsOneWidget);
    },
  );

  testWidgets('Inventory tab displays expiry badges and supports delete', (
    WidgetTester tester,
  ) async {
    await tester.runAsync(() async {
      await DbHelper.instance.insertInventoryItem(
        InventoryItem(
          productBarcode: 'SAMPLE-00000001',
          openedAt: DateTime(2026, 6, 1),
          expiryDate: DateTime(2027, 1, 10), // 14 days -> expiringSoon
        ),
      );
      await DbHelper.instance.insertInventoryItem(
        InventoryItem(
          productBarcode: 'SAMPLE-00000002',
          openedAt: null,
          expiryDate: DateTime(2026, 12, 20), // -7 days -> expired
        ),
      );
    });

    await tester.pumpWidget(SkinSafeApp(nowProvider: () => fixedNow));
    await settleWithDb(tester, waitFor: find.text('Cilt Profili Özeti'));

    final navBar = find.byType(NavigationBar);
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Takvim')),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sample Gentle Cloud Cleanser'), findsOneWidget);
    expect(find.text('Sample Barrier Repair Cream'), findsOneWidget);
    expect(find.text('SKT Yaklaşıyor'), findsWidgets);
    expect(find.text('Süresi Dolmuş'), findsWidgets);
    expect(find.text('14 gün (0 ay) kaldı'), findsOneWidget);
    expect(find.text('7 gün geçti'), findsOneWidget);
    expect(find.text('Açılmamış'), findsOneWidget);

    // Delete the first inventory item and verify it is removed from UI and DB.
    final itemsBefore = await tester.runAsync(
      () => DbHelper.instance.getAllInventoryItems(),
    );
    final deleteId = itemsBefore!.first.id!;
    final deleteFinder = find.byKey(Key('delete_inventory_$deleteId'));
    await tester.ensureVisible(deleteFinder);
    await tester.tap(deleteFinder);
    await settleWithDb(tester, waitFor: find.text('Ürün envanterden silindi.'));

    final itemsAfter = await tester.runAsync(
      () => DbHelper.instance.getAllInventoryItems(),
    );
    expect(itemsAfter, hasLength(1));
  });
}
