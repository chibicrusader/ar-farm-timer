import 'dart:convert';

import 'package:archeragefarmtimer/app.dart';
import 'package:archeragefarmtimer/models/farm_item.dart';
import 'package:archeragefarmtimer/models/farm_timer.dart';
import 'package:archeragefarmtimer/models/pending_timer.dart';
import 'package:archeragefarmtimer/platform/pwa_bridge.dart';
import 'package:archeragefarmtimer/privacy/privacy_text.dart';
import 'package:archeragefarmtimer/screens/settings/alerts_section.dart';
import 'package:archeragefarmtimer/screens/settings_screen.dart';
import 'package:archeragefarmtimer/services/catalog_service.dart';
import 'package:archeragefarmtimer/services/notification_service.dart';
import 'package:archeragefarmtimer/services/timer_controller.dart';
import 'package:archeragefarmtimer/services/timer_repository.dart';
import 'package:archeragefarmtimer/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

class _Bundle extends CachingAssetBundle {
  static const _json = '''[
   {"name":"Pine Tree","category":"tree","growTimeMinutes":1092,"harvestCycles":1,"climate":"Temperate","witherOrDeathMinutes":1440,"archerageConfirmed":true},
   {"name":"Yata","category":"livestock","growTimeMinutes":600,"harvestCycles":1,"climate":"Arid","witherOrDeathMinutes":1440,"archerageConfirmed":true},
   {"name":"Azalea","category":"crop","growTimeMinutes":30,"harvestCycles":1,"climate":"Temperate","witherOrDeathMinutes":30,"archerageConfirmed":true}
  ]''';
  @override
  Future<ByteData> load(String key) async => ByteData.sublistView(Uint8List.fromList(utf8.encode(_json)));
  @override
  Future<String> loadString(String key, {bool cache = true}) async => _json;
}

class _WebBridge extends NoPwaBridge {
  const _WebBridge();
  @override
  PwaInfo get info => const PwaInfo(isWeb: true, pushSupported: true);
}

void main() {
  Future<TimerController> seededController() async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
    final now = DateTime.now().toUtc();
    final repo = TimerRepository();
    await repo.saveAll([
      FarmTimer(
        id: 't-ready',
        itemName: 'Pine Tree',
        category: 'trees',
        label: 'Two Crowns · 16x16',
        plantedAtUtc: now.subtract(const Duration(hours: 19)),
        readyAtUtc: now.subtract(const Duration(hours: 2)),
        growMinutes: 1092,
        witherMinutes: 1440,
        preferredClimate: true,
        watered: true,
        notificationId: 1,
      ),
      FarmTimer(
        id: 't-growing',
        itemName: 'Yata',
        category: 'livestock',
        label: 'Ahnimar · Gazebo',
        plantedAtUtc: now.subtract(const Duration(hours: 4)),
        readyAtUtc: now.add(const Duration(hours: 2, minutes: 18)),
        growMinutes: 378,
        witherMinutes: 1440,
        preferredClimate: true,
        notificationId: 2,
      ),
      FarmTimer(
        id: 't-lost',
        itemName: 'Azalea',
        category: 'crops',
        label: 'Ahnimar · Gazebo',
        plantedAtUtc: now.subtract(const Duration(hours: 2)),
        readyAtUtc: now.subtract(const Duration(hours: 1)),
        growMinutes: 60,
        witherMinutes: 48,
        notificationId: 3,
      ),
    ]);
    final c = TimerController(repository: repo, notifications: NoopNotificationService());
    await c.load();
    c.queue.add(
      const PendingTimer(
        item: FarmItem(
          name: 'Pine Tree',
          category: FarmCategory.trees,
          rawCategory: 'tree',
          growTimeMinutes: 1092,
          harvestCycles: 1,
        ),
        quantity: 2,
        label: 'Two Crowns',
      ),
    );
    return c;
  }

  testWidgets('Fantasy-Cozy desktop (1440x900): sidebar, READY/GROWING/LOST cards, queue bar', (tester) async {
    final c = await seededController();
    await tester.binding.setSurfaceSize(const Size(1440, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      FarmTimerApp(controller: c, catalog: CatalogService(bundle: _Bundle()), bridge: const _WebBridge()),
    );
    await tester.pumpAndSettle();

    expect(AppColors.background, const Color(0xFF1A1410));
    expect(AppColors.ready, const Color(0xFF46C97B));
    expect(AppColors.growing, const Color(0xFFE59A38));
    expect(AppColors.overdue, const Color(0xFFE05A47));

    expect(find.text('Active Farm Timers'), findsOneWidget);
    expect(find.text('READY'), findsOneWidget);
    expect(find.text('Growing'), findsOneWidget);
    expect(find.text('LOST'), findsAtLeastNWidgets(1));
    expect(find.text('Harvest'), findsOneWidget);
    expect(find.text('Clear'), findsOneWidget);
    expect(find.byKey(const Key('queueBar')), findsOneWidget);
    expect(find.text('Review Queue'), findsOneWidget);
    expect(find.text('Start 1'), findsOneWidget);

    // Settings tab preserves clean Alerts & Privacy invariants
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('privacySummary')),
      200,
      scrollable: find.descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable)).first,
    );
    await tester.pumpAndSettle();
    expect(find.text(privacySummary), findsOneWidget);
    expect(find.textContaining('workers.dev'), findsNothing);
    expect(find.textContaining('push server url', findRichText: false), findsNothing);
    expect(alertsBrowserHint, contains('artimer.win'));

    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Fantasy-Cozy mobile (390x844): bottom nav, stacked cards, docked queue bar', (tester) async {
    final c = await seededController();
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      FarmTimerApp(controller: c, catalog: CatalogService(bundle: _Bundle()), bridge: const _WebBridge()),
    );
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const Key('queueBar')), findsOneWidget);
    expect(find.text('READY'), findsOneWidget);
    expect(find.text('Harvest'), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
  });
}
