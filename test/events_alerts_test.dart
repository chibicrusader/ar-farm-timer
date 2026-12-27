import 'dart:convert';

import 'package:archeragefarmtimer/app.dart';
import 'package:archeragefarmtimer/models/game_event.dart';
import 'package:archeragefarmtimer/platform/pwa_bridge.dart';
import 'package:archeragefarmtimer/screens/events_screen.dart';
import 'package:archeragefarmtimer/services/catalog_service.dart';
import 'package:archeragefarmtimer/services/event_alert_controller.dart';
import 'package:archeragefarmtimer/services/event_schedule.dart';
import 'package:archeragefarmtimer/services/notification_service.dart';
import 'package:archeragefarmtimer/services/push_service.dart';
import 'package:archeragefarmtimer/services/timer_controller.dart';
import 'package:archeragefarmtimer/services/timer_repository.dart';
import 'package:archeragefarmtimer/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'fakes.dart';

class _TestBundle extends CachingAssetBundle {
  static const _json = '''[
   {"name":"Pine Tree","category":"tree","growTimeMinutes":1092,"harvestCycles":1,"climate":"Temperate","witherOrDeathMinutes":1440,"archerageConfirmed":true}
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
  setUp(() {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.empty();
  });

  group('EventSchedule deterministic math (NA & EU (RU))', () {
    test('contains the approved core events including Golden Plains Battle', () {
      expect(EventSchedule.coreEvents.length, 12);
      expect(
        EventSchedule.coreEvents.map((e) => e.id).toList(),
        [
          'daily_reset',
          'cr_ynystere',
          'cr_auroria',
          'gr',
          'abyssal',
          'lusca',
          'golden_plains',
          'kraken',
          'black_dragon',
          'leviathan',
          'charybdis',
          'red_dragon',
        ],
      );
    });


    test('Golden Plains Battle NA weekday vs weekend slots and US Eastern DST', () {
      final gp = EventSchedule.byId['golden_plains']!;
      expect(gp.name, 'Golden Plains Battle (Halcyona War)');
      expect(gp.category, GameEventCategory.seaPvp);

      final sat = EventSchedule.occurrencesInWindow(
        gp, ArcheRageServer.na,
        DateTime.utc(2026, 12, 26, 5, 0),
        DateTime.utc(2026, 12, 27, 4, 59),
      );
      expect(sat, [
        DateTime.utc(2026, 12, 26, 13, 0),
        DateTime.utc(2026, 12, 26, 17, 30),
        DateTime.utc(2026, 12, 27, 3, 30),
      ]);

      final sun = EventSchedule.occurrencesInWindow(
        gp, ArcheRageServer.na,
        DateTime.utc(2026, 12, 27, 5, 0),
        DateTime.utc(2026, 12, 28, 4, 59),
      );
      expect(sun, [
        DateTime.utc(2026, 12, 27, 13, 0),
        DateTime.utc(2026, 12, 27, 17, 30),
        DateTime.utc(2026, 12, 28, 3, 30),
      ]);

      final mon = EventSchedule.occurrencesInWindow(
        gp, ArcheRageServer.na,
        DateTime.utc(2026, 12, 28, 5, 0),
        DateTime.utc(2026, 12, 29, 4, 59),
      );
      expect(mon, [
        DateTime.utc(2026, 12, 28, 13, 0),
        DateTime.utc(2026, 12, 28, 19, 0),
        DateTime.utc(2026, 12, 29, 3, 0),
      ]);

      final fri = EventSchedule.occurrencesInWindow(
        gp, ArcheRageServer.na,
        DateTime.utc(2027, 1, 1, 5, 0),
        DateTime.utc(2027, 1, 2, 4, 59),
      );
      expect(fri, [
        DateTime.utc(2027, 1, 1, 13, 0),
        DateTime.utc(2027, 1, 1, 19, 0),
        DateTime.utc(2027, 1, 2, 3, 0),
      ]);

      final summerSat = EventSchedule.occurrencesInWindow(
        gp, ArcheRageServer.na,
        DateTime.utc(2026, 7, 4, 4, 0),
        DateTime.utc(2026, 7, 5, 3, 59),
      );
      expect(summerSat, [
        DateTime.utc(2026, 7, 4, 12, 0),
        DateTime.utc(2026, 7, 4, 16, 30),
        DateTime.utc(2026, 7, 5, 2, 30),
      ]);

      expect(EventSchedule.isLiveNow(gp, ArcheRageServer.na, DateTime.utc(2026, 12, 26, 13, 20)), isTrue);
      expect(EventSchedule.isLiveNow(gp, ArcheRageServer.na, DateTime.utc(2026, 12, 26, 13, 30)), isFalse);
      expect(EventSchedule.isLiveNow(gp, ArcheRageServer.na, DateTime.utc(2026, 12, 26, 18, 20)), isTrue);
    });

    test('Golden Plains Battle EU (RU) daily slots in Moscow time', () {
      final gp = EventSchedule.byId['golden_plains']!;
      final sun = EventSchedule.occurrencesInWindow(
        gp, ArcheRageServer.ru,
        DateTime.utc(2026, 12, 26, 21, 0),
        DateTime.utc(2026, 12, 27, 20, 59),
      );
      expect(sun, [
        DateTime.utc(2026, 12, 26, 22, 30),
        DateTime.utc(2026, 12, 27, 8, 0),
        DateTime.utc(2026, 12, 27, 17, 30),
      ]);

      final satEve = EventSchedule.occurrencesInWindow(
        gp, ArcheRageServer.ru,
        DateTime.utc(2026, 12, 26, 17, 0),
        DateTime.utc(2026, 12, 26, 18, 0),
      );
      expect(satEve, [DateTime.utc(2026, 12, 26, 17, 30)]);

      final wed = EventSchedule.occurrencesInWindow(
        gp, ArcheRageServer.ru,
        DateTime.utc(2026, 12, 29, 21, 0),
        DateTime.utc(2026, 12, 30, 20, 59),
      );
      expect(wed, [
        DateTime.utc(2026, 12, 29, 22, 30),
        DateTime.utc(2026, 12, 30, 8, 0),
        DateTime.utc(2026, 12, 30, 17, 30),
      ]);

      expect(EventSchedule.isLiveNow(gp, ArcheRageServer.ru, DateTime.utc(2026, 12, 26, 22, 50)), isTrue);
      expect(EventSchedule.isLiveNow(gp, ArcheRageServer.ru, DateTime.utc(2026, 12, 26, 23, 0)), isFalse);
      expect(EventSchedule.isLiveNow(gp, ArcheRageServer.ru, DateTime.utc(2026, 12, 27, 9, 20)), isTrue);
      expect(EventSchedule.isLiveNow(gp, ArcheRageServer.ru, DateTime.utc(2026, 12, 27, 9, 30)), isFalse);
    });

    test('US Eastern DST transitions and EU (RU) UTC+3 conversion', () {
      // Winter EST (UTC-5): Dec 26, 2026 18:30 EST -> 23:30 UTC
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.na, 2026, 12, 26, 18, 30),
        DateTime.utc(2026, 12, 26, 23, 30),
      );
      // Summer EDT (UTC-4): Jul 4, 2026 18:30 EDT -> 22:30 UTC
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.na, 2026, 7, 4, 18, 30),
        DateTime.utc(2026, 7, 4, 22, 30),
      );
      // Spring-forward Sunday Mar 14, 2027: skipped 02:21 -> 07:21 UTC (03:21 EDT)
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.na, 2027, 3, 14, 2, 21),
        DateTime.utc(2027, 3, 14, 7, 21),
      );
      // Fall-back Sunday Nov 7, 2027: 01:20 EDT -> 05:20 UTC, 02:21 EST -> 07:21 UTC
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.na, 2027, 11, 7, 1, 20),
        DateTime.utc(2027, 11, 7, 5, 20),
      );
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.na, 2027, 11, 7, 2, 21),
        DateTime.utc(2027, 11, 7, 7, 21),
      );
      // RU (Europe/Moscow, UTC+3 year-round)
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.ru, 2026, 12, 26, 19, 30),
        DateTime.utc(2026, 12, 26, 16, 30),
      );
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.ru, 2026, 7, 4, 19, 30),
        DateTime.utc(2026, 7, 4, 16, 30),
      );
    });

    test('all core events produce verified next occurrences on NA and EU (RU)', () {
      // Reference: Sat Dec 26, 2026 08:00 UTC (03:00 EST / 11:00 MSK)
      final now = DateTime.utc(2026, 12, 26, 8, 0);

      // NA checks
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['cr_ynystere']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 26, 9, 20), // 04:20 EST
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['cr_auroria']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 26, 10, 20), // 05:20 EST
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['gr']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 26, 11, 20), // 06:20 EST
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['abyssal']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 26, 20, 59), // Sat 15:59 EST
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['lusca']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 26, 21, 30), // Sat 16:30 EST
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['kraken']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 26, 23, 30), // Sat 18:30 EST
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['black_dragon']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 26, 22, 0), // Sat 17:00 EST
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['leviathan']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 29, 1, 5), // Mon Dec 28 20:05 EST
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['charybdis']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 28, 2, 30), // Sun Dec 27 21:30 EST
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['red_dragon']!, ArcheRageServer.na, now),
        DateTime.utc(2026, 12, 27, 12, 30), // Sun Dec 27 07:30 EST
      );

      // EU (RU) checks (MSK = UTC+3)
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['abyssal']!, ArcheRageServer.ru, now),
        DateTime.utc(2026, 12, 26, 8, 59), // Sat 11:59 MSK
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['lusca']!, ArcheRageServer.ru, now),
        DateTime.utc(2026, 12, 26, 9, 30), // Sat 12:30 MSK
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['kraken']!, ArcheRageServer.ru, now),
        DateTime.utc(2026, 12, 26, 16, 30), // Sat 19:30 MSK
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['black_dragon']!, ArcheRageServer.ru, now),
        DateTime.utc(2026, 12, 26, 15, 30), // Sat 18:30 MSK
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['leviathan']!, ArcheRageServer.ru, now),
        DateTime.utc(2026, 12, 26, 14, 5), // Sat 17:05 MSK
      );
      expect(
        EventSchedule.nextOccurrenceUtc(EventSchedule.byId['red_dragon']!, ArcheRageServer.ru, now),
        DateTime.utc(2026, 12, 26, 23, 0), // Sun Dec 27 02:00 MSK
      );
    });
  });

  test('Grimghast Rift schedule subtitle uses :20 on NA and EU (RU)', () {
    final gr = EventSchedule.byId['gr']!;
    expect(gr.scheduleSummary(ArcheRageServer.na), 'Every 4h (IG clock · from 02:20 NA)');
    expect(gr.scheduleSummary(ArcheRageServer.ru), 'Every 4h (IG clock · from 02:20 EU (RU))');
  });

  group('EventAlertController local-draft & zero-request guarantees', () {
    test('defaults OFF with 0 events selected; local-only mode makes zero network calls', () async {
      final ctrl = EventAlertController();
      await ctrl.load();
      expect(ctrl.isActive, isFalse);
      expect(ctrl.draft.eventIds, isEmpty);
      expect(ctrl.draft.leadMinutes, {15});
      expect(ctrl.canActivate, isFalse);

      // Activating with 0 events fails cleanly
      final failRes = await ctrl.activate();
      expect(failRes.ok, isFalse);
      expect(ctrl.isActive, isFalse);

      // Selecting events + activating persists locally without push
      ctrl.toggleDraftEvent('kraken');
      ctrl.toggleDraftLead(30);
      ctrl.setDraftServer(ArcheRageServer.ru);
      expect(ctrl.canActivate, isTrue);

      final okRes = await ctrl.activate();
      expect(okRes.ok, isTrue);
      expect(okRes.syncedPush, isFalse);
      expect(ctrl.isActive, isTrue);

      // Reload from SharedPreferences restores saved selections
      final ctrl2 = EventAlertController();
      await ctrl2.load();
      expect(ctrl2.isActive, isTrue);
      expect(ctrl2.saved.server, ArcheRageServer.ru);
      expect(ctrl2.saved.eventIds, {'kraken'});
      expect(ctrl2.saved.leadMinutes, {15, 30});
      ctrl.dispose();
      ctrl2.dispose();
    });

    test('draft edits fire 0 HTTP calls; Activate/Save/Pause each fire exactly 1 POST /event-prefs', () async {
      final calls = <Map<String, dynamic>>[];
      final client = MockClient((req) async {
        final body = req.body.isEmpty ? <String, dynamic>{} : jsonDecode(req.body) as Map<String, dynamic>;
        calls.add({'path': req.url.path, 'body': body});
        if (req.url.path == '/subscribe') {
          return http.Response(jsonEncode({'subscriptionId': 'a' * 48}), 200);
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final push = PushAlertService(client: client, defaultServerUrl: 'https://push.test');
      await push.init();
      await push.register('{"endpoint":"https://fcm.googleapis.com/x","keys":{"p256dh":"a","auth":"b"}}', const []);
      calls.clear();

      final ctrl = EventAlertController(push: push);
      push.eventPrefsProvider = () => ctrl.saved;
      await ctrl.load();

      // Multiple draft edits -> ZERO network requests!
      ctrl.setDraftServer(ArcheRageServer.ru);
      ctrl.toggleDraftEvent('cr_ynystere');
      ctrl.toggleDraftEvent('kraken');
      ctrl.toggleDraftLead(10);
      ctrl.toggleDraftLead(30);
      expect(calls, isEmpty);

      // Activate -> exactly 1 POST /event-prefs
      final act = await ctrl.activate();
      expect(act.ok, isTrue);
      expect(act.syncedPush, isTrue);
      expect(calls.length, 1);
      expect(calls.single['path'], '/event-prefs');
      expect((calls.single['body'] as Map)['enabled'], true);
      expect((calls.single['body'] as Map)['server'], 'ru');
      expect((calls.single['body'] as Map)['events'], ['cr_ynystere', 'kraken']);

      // Further edits while active -> still 0 network requests, hasUnsavedChanges = true
      calls.clear();
      ctrl.toggleDraftEvent('abyssal');
      expect(ctrl.hasUnsavedChanges, isTrue);
      expect(calls, isEmpty);

      // Discard -> 0 network requests, restores saved
      ctrl.discardDraft();
      expect(ctrl.hasUnsavedChanges, isFalse);
      expect(ctrl.draft.eventIds, {'cr_ynystere', 'kraken'});
      expect(calls, isEmpty);

      // Edit + Save Changes -> exactly 1 POST /event-prefs
      ctrl.toggleDraftEvent('abyssal');
      await ctrl.saveChanges();
      expect(calls.length, 1);
      expect(calls.single['path'], '/event-prefs');
      expect((calls.single['body'] as Map)['events'], ['abyssal', 'cr_ynystere', 'kraken']);

      // Pause -> exactly 1 POST /event-prefs with enabled: false, selections kept locally
      calls.clear();
      await ctrl.pause();
      expect(calls.length, 1);
      expect((calls.single['body'] as Map)['enabled'], false);
      expect(ctrl.isActive, isFalse);
      expect(ctrl.saved.eventIds, {'abyssal', 'cr_ynystere', 'kraken'});

      ctrl.dispose();
    });

    test('enabling Web Push later syncs active event prefs once; disabling Push keeps local prefs', () async {
      final paths = <String>[];
      final client = MockClient((req) async {
        paths.add(req.url.path);
        if (req.url.path == '/subscribe') {
          return http.Response(jsonEncode({'subscriptionId': 'b' * 48}), 200);
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });

      final push = PushAlertService(client: client, defaultServerUrl: 'https://push.test');
      await push.init();
      final ctrl = EventAlertController(push: push);
      push.eventPrefsProvider = () => ctrl.saved;
      await ctrl.load();

      // Activate while Push is OFF -> 0 network calls
      ctrl.toggleDraftEvent('lusca');
      await ctrl.activate();
      expect(paths, isEmpty);

      // Later user enables Web Push -> /subscribe, /sync, and 1 /event-prefs!
      await push.register('{"endpoint":"https://fcm.googleapis.com/y","keys":{"p256dh":"a","auth":"b"}}', const []);
      expect(paths, ['/subscribe', '/sync', '/event-prefs']);

      // User turns off Web Push -> /unsubscribe runs, local event prefs remain intact!
      paths.clear();
      await push.unregister();
      expect(paths, ['/unsubscribe']);
      expect(ctrl.isActive, isTrue);
      expect(ctrl.saved.eventIds, {'lusca'});

      ctrl.dispose();
    });

    test('in-app local alert fires once per occurrence+lead', () async {
      // Sat Dec 26, 2026 NA Kraken is 23:30 UTC; 15m lead fires at 23:15 UTC.
      final fakeNow = DateTime.utc(2026, 12, 26, 23, 15, 10);
      final ctrl = EventAlertController(clock: () => fakeNow);
      await ctrl.load();
      ctrl.toggleDraftEvent('kraken');
      await ctrl.activate();

      final fired = <EventAlertFire>[];
      final sub = ctrl.alerts.listen(fired.add);
      ctrl.checkDueLocalAlerts();
      ctrl.checkDueLocalAlerts(); // dedupe
      await Future<void>.delayed(Duration.zero);

      expect(fired.length, 1);
      expect(fired.single.event.id, 'kraken');
      expect(fired.single.leadMinutes, 15);

      await sub.cancel();
      ctrl.dispose();
    });

    test('lead 0 Live now is allowed alone or with other leads, default stays 15', () async {
      expect(EventAlertPrefs.validLeadOptions, [0, 5, 10, 15, 30, 60]);
      expect(EventAlertPrefs().leadMinutes, {15});

      final ctrl = EventAlertController(clock: () => DateTime.utc(2026, 12, 26, 23, 30, 10));
      await ctrl.load();
      ctrl.toggleDraftEvent('kraken');
      ctrl.toggleDraftLead(0);
      expect(ctrl.draft.leadMinutes, {0, 15});
      ctrl.toggleDraftLead(15);
      expect(ctrl.draft.leadMinutes, {0});
      await ctrl.activate();
      expect(ctrl.saved.leadMinutes, {0});
      expect(ctrl.saved.enabled, isTrue);

      final fired = <EventAlertFire>[];
      final sub = ctrl.alerts.listen(fired.add);
      ctrl.checkDueLocalAlerts();
      ctrl.checkDueLocalAlerts();
      await Future<void>.delayed(Duration.zero);
      expect(fired.length, 1);
      expect(fired.single.leadMinutes, 0);
      expect(fired.single.event.id, 'kraken');
      expect(fired.single.title, 'Kraken is live now!');
      expect(fired.single.body, 'Kraken is starting now (NA)');
      expect(fired.single.message, 'Kraken is live now!\nKraken is starting now (NA)');
      expect(fired.single.message.contains('starts in 0'), isFalse);

      await sub.cancel();
      ctrl.dispose();
    });

    test('lead 0 combined with 15 fires at start and 15 minutes before', () async {
      final start = DateTime.utc(2026, 12, 26, 23, 30, 10);
      var now = DateTime.utc(2026, 12, 26, 23, 15, 10);
      final ctrl = EventAlertController(clock: () => now);
      await ctrl.load();
      ctrl.toggleDraftEvent('kraken');
      ctrl.toggleDraftLead(0);
      await ctrl.activate();
      expect(ctrl.saved.leadMinutes, {0, 15});

      final fired = <EventAlertFire>[];
      final sub = ctrl.alerts.listen(fired.add);
      ctrl.checkDueLocalAlerts();
      await Future<void>.delayed(Duration.zero);
      expect(fired.map((f) => f.leadMinutes).toList(), [15]);
      expect(fired.single.title, 'Kraken starts in 15 minutes');
      expect(fired.single.body, 'Kraken is about to start in 15 minutes (NA)');
      expect(fired.single.message, 'Kraken starts in 15 minutes\nKraken is about to start in 15 minutes (NA)');

      now = start;
      ctrl.checkDueLocalAlerts();
      await Future<void>.delayed(Duration.zero);
      expect(fired.map((f) => f.leadMinutes).toList(), [15, 0]);
      expect(fired.last.title, 'Kraken is live now!');
      expect(fired.last.body, 'Kraken is starting now (NA)');

      await sub.cancel();
      ctrl.dispose();
    });
  });

  group('Event alert minutes wording', () {
    test('pre-start copy spells out minutes, including 60, and live copy stays live', () {
      final kraken = EventSchedule.byId['kraken']!;
      for (final lead in [60, 30, 15, 10, 5]) {
        final fire = EventAlertFire(
          event: kraken,
          occurrenceUtc: DateTime.utc(2026, 12, 26, 23, 30),
          leadMinutes: lead,
        );
        expect(fire.title, 'Kraken starts in $lead minutes');
        expect(fire.body, 'Kraken is about to start in $lead minutes (NA)');
        expect(fire.title.contains('1h'), isFalse);
        expect(fire.body.contains(' min '), isFalse);
        expect(fire.body.endsWith(' min'), isFalse);
      }
      final live = EventAlertFire(
        event: kraken,
        occurrenceUtc: DateTime.utc(2026, 12, 26, 23, 30),
        leadMinutes: 0,
        server: ArcheRageServer.ru,
      );
      expect(live.title, 'Kraken is live now!');
      expect(live.body, 'Kraken is starting now (EU (RU))');
      expect(live.message.contains('0 minute'), isFalse);
      final one = EventAlertFire(
        event: kraken,
        occurrenceUtc: DateTime.utc(2026, 12, 26, 23, 30),
        leadMinutes: 1,
      );
      expect(one.title, 'Kraken starts in 1 minute');
      expect(one.body, 'Kraken is about to start in 1 minute (NA)');
    });
  });

  group('EventsScreen & HomeScreen widget flow', () {

    testWidgets('Live now chip is multi-select and stays a local draft until Activate', (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final ctrl = EventAlertController();
      await ctrl.load();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: EventsScreen(
              eventAlerts: ctrl,
              clock: () => DateTime.utc(2026, 12, 26, 8, 0),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('leadChip_0')), findsOneWidget);
      expect(find.text('Live now'), findsOneWidget);
      expect(find.text('15m before'), findsOneWidget);

      await tester.tap(find.byKey(const Key('leadChip_0')));
      await tester.pumpAndSettle();
      expect(ctrl.draft.leadMinutes, {0, 15});
      expect(ctrl.saved.leadMinutes, {15});
      expect(ctrl.saved.enabled, isFalse);

      await tester.tap(find.byKey(const Key('leadChip_15')));
      await tester.pumpAndSettle();
      expect(ctrl.draft.leadMinutes, {0});
      expect(ctrl.saved.leadMinutes, {15});

      ctrl.dispose();
    });
    testWidgets('select-before-activate, unsaved changes banner, discard, save, and pause', (tester) async {
      tester.view.physicalSize = const Size(1280, 960);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final ctrl = EventAlertController();
      await ctrl.load();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: EventsScreen(
              eventAlerts: ctrl,
              clock: () => DateTime.utc(2026, 12, 26, 8, 0),
            ),
          ),
        ),
      );
      await tester.pump();

      // Starts OFF with 0 events selected; Activate button disabled + hint shown
      expect(find.text('OFF'), findsOneWidget);
      expect(find.byKey(const Key('pickEventHint')), findsOneWidget);
      final activateBtn = tester.widget<FilledButton>(find.byKey(const Key('activateEventsBtn')));
      expect(activateBtn.onPressed, isNull);

      // Toggle EU (RU) server and pick Crimson Rift
      await tester.tap(find.byKey(const Key('serverToggleRu')));
      await tester.tap(find.byKey(const Key('eventCheck_cr_ynystere')));
      await tester.pump();

      expect(find.byKey(const Key('pickEventHint')), findsNothing);
      final enabledBtn = tester.widget<FilledButton>(find.byKey(const Key('activateEventsBtn')));
      expect(enabledBtn.onPressed, isNotNull);

      // Activate!
      await tester.tap(find.byKey(const Key('activateEventsBtn')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(ctrl.isActive, isTrue);
      expect(find.byKey(const Key('pauseEventsBtn')), findsOneWidget);
      expect(find.byKey(const Key('unsavedEventsBanner')), findsNothing);

      // Toggle another event while active -> Unsaved changes banner appears
      await tester.ensureVisible(find.byKey(const Key('eventCheck_gr')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('eventCheck_gr')));
      await tester.pump();
      expect(ctrl.draft.eventIds, {'cr_ynystere', 'gr'});
      expect(ctrl.hasUnsavedChanges, isTrue);
      expect(find.byKey(const Key('unsavedEventsBanner')), findsOneWidget);

      // Discard hides banner and reverts draft
      await tester.ensureVisible(find.byKey(const Key('discardEventsBtn')));
      await tester.tap(find.byKey(const Key('discardEventsBtn')));
      await tester.pump();
      expect(find.byKey(const Key('unsavedEventsBanner')), findsNothing);
      expect(ctrl.draft.eventIds, {'cr_ynystere'});

      // Toggle again + Save Changes
      await tester.ensureVisible(find.byKey(const Key('eventCheck_gr')));
      await tester.tap(find.byKey(const Key('eventCheck_gr')));
      await tester.pump();
      await tester.ensureVisible(find.byKey(const Key('saveEventsBtn')));
      await tester.tap(find.byKey(const Key('saveEventsBtn')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(ctrl.saved.eventIds, {'cr_ynystere', 'gr'});
      expect(find.byKey(const Key('unsavedEventsBanner')), findsNothing);

      // Pause / Turn Off (scroll back to top cleanly)
      await tester.drag(find.byType(ListView), const Offset(0, 2400));
      await tester.pump();
      await tester.tap(find.byKey(const Key('pauseEventsBtn')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(ctrl.isActive, isFalse);
      expect(find.text('OFF'), findsOneWidget);

      ctrl.dispose();
    });

    testWidgets('HomeScreen desktop sidebar & mobile nav include Events tab cleanly between Catalog and Settings', (
      tester,
    ) async {
      final timerCtrl = TimerController(repository: TimerRepository(), notifications: NoopNotificationService());
      final eventCtrl = EventAlertController();

      tester.view.physicalSize = const Size(1280, 820);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        FarmTimerApp(
          controller: timerCtrl,
          catalog: CatalogService(bundle: _TestBundle()),
          bridge: const _WebBridge(),
          eventAlerts: eventCtrl,
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('Timers'), findsWidgets);
      expect(find.text('Catalog'), findsWidgets);
      expect(find.text('Events'), findsWidgets);
      expect(find.text('Settings'), findsWidgets);

      // Switch to Events tab
      await tester.tap(find.text('Events').first);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Events & World Bosses'), findsOneWidget);
      expect(find.text('EU (RU)'), findsOneWidget);

      // Switch to Settings tab and verify push-server URL stays hidden
      await tester.tap(find.text('Settings').first);
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('witherLead')), findsOneWidget);
      expect(find.textContaining('push.artimer.win'), findsNothing);
    });
  });

  group('Daily Reset and one-time event alarms', () {
    test('Daily Reset is 00:00 server time on NA and EU (RU), including DST', () {
      final ev = EventSchedule.byId['daily_reset']!;
      expect(ev.name, 'Daily Reset');
      expect(ev.category, GameEventCategory.daily);
      expect(ev.scheduleSummary(ArcheRageServer.na), 'Daily 00:00 (NA)');
      expect(ev.scheduleSummary(ArcheRageServer.ru), 'Daily 00:00 (EU (RU))');

      // Winter: NA 00:00 EST = 05:00 UTC. EU (RU) 00:00 MSK = 21:00 UTC previous day.
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.na, 2026, 12, 28, 0, 0),
        DateTime.utc(2026, 12, 28, 5),
      );
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.ru, 2026, 12, 28, 0, 0),
        DateTime.utc(2026, 12, 27, 21),
      );
      // Summer: NA 00:00 EDT = 04:00 UTC. RU stays UTC+3.
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.na, 2026, 7, 4, 0, 0),
        DateTime.utc(2026, 7, 4, 4),
      );
      expect(
        EventSchedule.serverWallToUtc(ArcheRageServer.ru, 2026, 7, 4, 0, 0),
        DateTime.utc(2026, 7, 3, 21),
      );

      final naNext = EventSchedule.nextOccurrenceUtc(ev, ArcheRageServer.na, DateTime.utc(2026, 12, 27, 12));
      expect(naNext, DateTime.utc(2026, 12, 28, 5));
      final ruNext = EventSchedule.nextOccurrenceUtc(ev, ArcheRageServer.ru, DateTime.utc(2026, 12, 27, 12));
      expect(ruNext, DateTime.utc(2026, 12, 27, 21));
    });

    test('one-time target is the next occurrence whose final lead has not passed', () {
      final ev = EventSchedule.byId['daily_reset']!;
      final occ = DateTime.utc(2026, 12, 28, 5); // NA 00:00 EST
      // Saved before the 15m lead: target is that occurrence.
      expect(
        EventSchedule.oneTimeTargetUtc(ev, ArcheRageServer.na, occ.subtract(const Duration(hours: 2)), [15, 5, 0]),
        occ,
      );
      // Saved exactly at the final lead (lead 0 = start): still this occurrence.
      expect(
        EventSchedule.oneTimeTargetUtc(ev, ArcheRageServer.na, occ, [15, 0]),
        occ,
      );
      // Saved after the final lead: following day's reset.
      expect(
        EventSchedule.oneTimeTargetUtc(ev, ArcheRageServer.na, occ.add(const Duration(minutes: 1)), [15, 0]),
        occ.add(const Duration(days: 1)),
      );
    });

    test('one-time draft stays local and UI expires it after the final lead', () async {
      var now = DateTime.utc(2026, 12, 27, 12);
      final ctrl = EventAlertController(clock: () => now);
      await ctrl.load();
      ctrl.toggleDraftEvent('daily_reset');
      ctrl.setDraftOneTime('daily_reset', true);
      expect(ctrl.draft.oneTimeIds, {'daily_reset'});
      expect(ctrl.saved.oneTimeIds, isEmpty);
      expect(ctrl.isActive, isFalse);

      await ctrl.activate();
      expect(ctrl.saved.enabled, isTrue);
      expect(ctrl.saved.oneTimeIds, {'daily_reset'});
      final target = ctrl.saved.oneTimeTargets['daily_reset'];
      expect(target, DateTime.utc(2026, 12, 28, 5).millisecondsSinceEpoch);

      // Before the final lead (default lead 15 => 04:45 UTC), still selected.
      now = DateTime.utc(2026, 12, 28, 4, 44);
      await ctrl.expireCompletedOneTime();
      expect(ctrl.saved.eventIds, {'daily_reset'});
      expect(ctrl.isActive, isTrue);

      // At the final lead, the one-time event disables itself and alerts turn off.
      now = DateTime.utc(2026, 12, 28, 4, 45);
      await ctrl.expireCompletedOneTime();
      expect(ctrl.saved.eventIds, isEmpty);
      expect(ctrl.saved.oneTimeIds, isEmpty);
      expect(ctrl.isActive, isFalse);
      expect(ctrl.draft.eventIds, isEmpty);
      ctrl.dispose();
    });

    testWidgets('Repeating / One-time pill is a local draft until Activate', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final ctrl = EventAlertController(clock: () => DateTime.utc(2026, 12, 27, 12));
      await ctrl.load();
      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: EventsScreen(
              eventAlerts: ctrl,
              clock: () => DateTime.utc(2026, 12, 27, 12),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(find.text('DAILY'), findsOneWidget);
      expect(find.text('Daily Reset'), findsOneWidget);
      expect(find.byKey(const Key('repeatPill_daily_reset')), findsNothing);

      await tester.tap(find.byKey(const Key('eventCheck_daily_reset')));
      await tester.pump();
      expect(find.byKey(const Key('repeatPill_daily_reset')), findsOneWidget);
      expect(find.text('Repeating'), findsWidgets);
      expect(find.text('One-time'), findsWidgets);
      expect(ctrl.draft.oneTimeIds, isEmpty);

      await tester.tap(find.byKey(const Key('oneTimeMode_daily_reset')));
      await tester.pump();
      expect(ctrl.draft.oneTimeIds, {'daily_reset'});
      expect(ctrl.saved.oneTimeIds, isEmpty);
      expect(ctrl.saved.enabled, isFalse);

      await tester.tap(find.byKey(const Key('activateEventsBtn')));
      await tester.pump();
      expect(ctrl.saved.oneTimeIds, {'daily_reset'});
      expect(ctrl.isActive, isTrue);
      ctrl.dispose();
    });
  });

  group('Activate Event Alerts asks for push permission', () {
    Future<PushAlertService> makePush(List<String> paths) async {
      final client = MockClient((req) async {
        paths.add(req.url.path);
        if (req.url.path == '/vapid-public-key') {
          return http.Response(jsonEncode({'publicKey': 'BKEY'}), 200);
        }
        if (req.url.path == '/subscribe') {
          return http.Response(jsonEncode({'subscriptionId': 'b' * 48}), 200);
        }
        return http.Response(jsonEncode({'ok': true}), 200);
      });
      final push = PushAlertService(client: client, defaultServerUrl: 'https://push.test');
      await push.init();
      return push;
    }

    testWidgets('fresh install requests permission and sends exactly one event-prefs POST', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final paths = <String>[];
      final push = await makePush(paths);
      final bridge = FakeBridge(
        info: const PwaInfo(isWeb: true, standalone: true, pushSupported: true, permission: 'default'),
      );
      final ctrl = EventAlertController(push: push);
      push.eventPrefsProvider = () => ctrl.saved;
      await ctrl.load();
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: EventsScreen(eventAlerts: ctrl, push: push, bridge: bridge)),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      expect(find.text('Will ask for notification permission for closed-app alerts'), findsOneWidget);

      await tester.tap(find.byKey(const Key('eventCheck_daily_reset')));
      await tester.pump();
      ctrl.setDraftOneTime('daily_reset', true);
      ctrl.toggleDraftLead(5);
      ctrl.setDraftServer(ArcheRageServer.ru);
      await tester.pump();
      expect(paths.where((p) => p != '/vapid-public-key'), isEmpty);
      expect(bridge.calls.where((c) => c.startsWith('enablePush')), isEmpty);

      await tester.tap(find.byKey(const Key('activateEventsBtn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(bridge.calls.where((c) => c.startsWith('enablePush')), ['enablePush:BKEY']);
      expect(push.active, isTrue);
      expect(ctrl.isActive, isTrue);
      expect(paths.where((p) => p == '/event-prefs').length, 1);
      expect(paths.where((p) => p == '/subscribe').length, 1);
      ctrl.dispose();
    });

    testWidgets('denied permission falls back to local alerts with a clear note', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final paths = <String>[];
      final push = await makePush(paths);
      final bridge = FakeBridge(
        info: const PwaInfo(isWeb: true, standalone: true, pushSupported: true, permission: 'denied'),
      );
      final ctrl = EventAlertController(push: push);
      push.eventPrefsProvider = () => ctrl.saved;
      await ctrl.load();
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: EventsScreen(eventAlerts: ctrl, push: push, bridge: bridge)),
      ));
      await tester.pump();
      await tester.tap(find.byKey(const Key('eventCheck_daily_reset')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('activateEventsBtn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(bridge.calls.where((c) => c.startsWith('enablePush')), isEmpty);
      expect(paths.where((p) => p == '/event-prefs'), isEmpty);
      expect(paths.where((p) => p == '/subscribe'), isEmpty);
      expect(ctrl.isActive, isTrue);
      expect(push.active, isFalse);
      expect(find.text('Notifications are blocked in browser settings — using in-app alerts only'), findsOneWidget);
      expect(find.text('Activating…'), findsNothing);
      ctrl.dispose();
    });

    testWidgets('unsupported iOS Safari tab activates local alerts with Home Screen note', (tester) async {
      tester.view.physicalSize = const Size(1280, 1400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      final paths = <String>[];
      final push = await makePush(paths);
      final bridge = FakeBridge(
        info: const PwaInfo(isWeb: true, ios: true, standalone: false, pushSupported: false, permission: 'unsupported'),
      );
      final ctrl = EventAlertController(push: push);
      push.eventPrefsProvider = () => ctrl.saved;
      await ctrl.load();
      await tester.pumpWidget(MaterialApp(
        theme: buildAppTheme(),
        home: Scaffold(body: EventsScreen(eventAlerts: ctrl, push: push, bridge: bridge)),
      ));
      await tester.pump();
      await tester.tap(find.byKey(const Key('eventCheck_daily_reset')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('activateEventsBtn')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));
      expect(bridge.calls.where((c) => c.startsWith('enablePush')), isEmpty);
      expect(paths.where((p) => p == '/event-prefs' || p == '/subscribe'), isEmpty);
      expect(ctrl.isActive, isTrue);
      expect(find.text('Add to Home Screen for closed-app push alerts — using in-app alerts for now'), findsOneWidget);
      ctrl.dispose();
    });
  });
}
