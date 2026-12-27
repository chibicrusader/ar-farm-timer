import '../models/game_event.dart';

/// Deterministic ArcheRage v1 In-Game Events & World Bosses schedules and clock math.
/// Matches push-server/src/events.js 1-for-1 (zero external tzdb bloat on web).
class EventSchedule {
  static const int version = 1;

  static const _allDays = [1, 2, 3, 4, 5, 6, 7];

  /// Approved core events, including Golden Plains Battle (Halcyona War).
  static const List<GameEvent> coreEvents = [
    GameEvent(
      id: 'daily_reset',
      name: 'Daily Reset',
      category: GameEventCategory.daily,
      durationMinutes: 1,
      naSlots: [
        WeeklySlot(days: [1, 2, 3, 4, 5, 6, 7], hour: 0, minute: 0),
      ],
      ruSlots: [
        WeeklySlot(days: [1, 2, 3, 4, 5, 6, 7], hour: 0, minute: 0),
      ],
    ),
    // Rifts (4-hour in-game clock)
    GameEvent(
      id: 'cr_ynystere',
      name: 'Crimson Rift (Ynystere / Cinderstone)',
      category: GameEventCategory.rifts,
      durationMinutes: 60,
      naIgAnchor: Ig4hAnchor(anchorHour: 0, anchorMinute: 20),
      ruIgAnchor: Ig4hAnchor(anchorHour: 0, anchorMinute: 20),
    ),
    GameEvent(
      id: 'cr_auroria',
      name: 'Crimson Rift (Auroria)',
      category: GameEventCategory.rifts,
      durationMinutes: 60,
      naIgAnchor: Ig4hAnchor(anchorHour: 1, anchorMinute: 20),
      ruIgAnchor: Ig4hAnchor(anchorHour: 1, anchorMinute: 20),
    ),
    GameEvent(
      id: 'gr',
      name: 'Grimghast Rift',
      category: GameEventCategory.rifts,
      durationMinutes: 60,
      naIgAnchor: Ig4hAnchor(anchorHour: 2, anchorMinute: 20),
      ruIgAnchor: Ig4hAnchor(anchorHour: 2, anchorMinute: 20),
    ),

    // Sea & PvP Events
    GameEvent(
      id: 'abyssal',
      name: 'Abyssal Attack',
      category: GameEventCategory.seaPvp,
      durationMinutes: 61,
      naSlots: [
        WeeklySlot(days: [2, 4, 6], hour: 15, minute: 59),
        WeeklySlot(days: [2, 4, 6], hour: 20, minute: 29),
      ],
      ruSlots: [
        WeeklySlot(days: [2, 4, 6], hour: 11, minute: 59),
        WeeklySlot(days: [2, 4, 6], hour: 21, minute: 29),
      ],
    ),
    GameEvent(
      id: 'lusca',
      name: 'Lusca Awakening',
      category: GameEventCategory.seaPvp,
      durationMinutes: 60,
      naSlots: [
        WeeklySlot(days: _allDays, hour: 16, minute: 30),
        WeeklySlot(days: _allDays, hour: 21, minute: 0),
      ],
      ruSlots: [
        WeeklySlot(days: _allDays, hour: 12, minute: 30),
        WeeklySlot(days: _allDays, hour: 22, minute: 0),
      ],
    ),
    GameEvent(
      id: 'golden_plains',
      name: 'Golden Plains Battle (Halcyona War)',
      category: GameEventCategory.seaPvp,
      durationMinutes: 60,
      naSlots: [
        WeeklySlot(days: _allDays, hour: 8, minute: 0, durationMinutes: 30),
        WeeklySlot(days: [1, 2, 3, 4, 5], hour: 14, minute: 0),
        WeeklySlot(days: [1, 2, 3, 4, 5], hour: 22, minute: 0),
        WeeklySlot(days: [6, 7], hour: 12, minute: 30),
        WeeklySlot(days: [6, 7], hour: 22, minute: 30),
      ],
      ruSlots: [
        WeeklySlot(days: _allDays, hour: 1, minute: 30, durationMinutes: 30),
        WeeklySlot(days: _allDays, hour: 11, minute: 0, durationMinutes: 90),
        WeeklySlot(days: _allDays, hour: 20, minute: 30),
      ],
    ),

    // World Bosses
    GameEvent(
      id: 'kraken',
      name: 'Kraken',
      category: GameEventCategory.bosses,
      durationMinutes: 120,
      naSlots: [
        WeeklySlot(days: [7], hour: 10, minute: 30),
        WeeklySlot(days: [2, 6], hour: 18, minute: 30),
      ],
      ruSlots: [
        WeeklySlot(days: [2, 4], hour: 22, minute: 30),
        WeeklySlot(days: [6], hour: 19, minute: 30),
      ],
    ),
    GameEvent(
      id: 'black_dragon',
      name: 'Black Dragon',
      category: GameEventCategory.bosses,
      durationMinutes: 120,
      naSlots: [
        WeeklySlot(days: [7], hour: 9, minute: 0),
        WeeklySlot(days: [2], hour: 20, minute: 0),
        WeeklySlot(days: [6], hour: 17, minute: 0),
      ],
      ruSlots: [
        WeeklySlot(days: [2, 4], hour: 21, minute: 30),
        WeeklySlot(days: [6], hour: 18, minute: 30),
      ],
    ),
    GameEvent(
      id: 'leviathan',
      name: 'Leviathan',
      category: GameEventCategory.bosses,
      durationMinutes: 600,
      naSlots: [
        WeeklySlot(days: [1, 3, 5], hour: 20, minute: 5),
      ],
      ruSlots: [
        WeeklySlot(days: [2, 4], hour: 20, minute: 5),
        WeeklySlot(days: [6], hour: 17, minute: 5),
      ],
    ),
    GameEvent(
      id: 'charybdis',
      name: 'Charybdis',
      category: GameEventCategory.bosses,
      durationMinutes: 120,
      naSlots: [
        WeeklySlot(days: [4, 7], hour: 21, minute: 30),
      ],
      ruSlots: [
        WeeklySlot(days: [4, 7], hour: 21, minute: 30),
      ],
    ),
    GameEvent(
      id: 'red_dragon',
      name: "Red Dragon's Keep",
      category: GameEventCategory.bosses,
      durationMinutes: 60,
      naSlots: [
        WeeklySlot(days: [1, 3, 5, 7], hour: 7, minute: 30),
        WeeklySlot(days: [1, 3, 5, 7], hour: 11, minute: 0),
        WeeklySlot(days: [1, 3, 5, 7], hour: 20, minute: 0),
      ],
      ruSlots: [
        WeeklySlot(days: [1, 3, 5, 7], hour: 2, minute: 0),
        WeeklySlot(days: [1, 3, 5, 7], hour: 10, minute: 30),
        WeeklySlot(days: [1, 3, 5, 7], hour: 20, minute: 0),
      ],
    ),
  ];

  static final Map<String, GameEvent> byId = {for (final e in coreEvents) e.id: e};
  static final Set<String> validIds = byId.keys.toSet();

  static List<GameEvent> byCategory(GameEventCategory category) =>
      coreEvents.where((e) => e.category == category).toList(growable: false);

  /// Nth Sunday of [month] in [year] (1-indexed).
  static int _nthSunday(int year, int month, int nth) {
    final first = DateTime.utc(year, month, 1);
    final offset = (DateTime.sunday - first.weekday) % 7;
    return 1 + offset + (nth - 1) * 7;
  }

  /// Converts a server wall-clock timestamp to UTC:
  /// - NA: America/New_York (EDT UTC-4 from 2nd Sun Mar 02:00 EST to 1st Sun Nov 02:00 EDT; else EST UTC-5)
  /// - EU (RU): Europe/Moscow (UTC+3 year-round)
  static DateTime serverWallToUtc(ArcheRageServer server, int year, int month, int day, int hour, int minute) {
    final baseUtc = DateTime.utc(year, month, day, hour, minute);
    if (server == ArcheRageServer.ru) {
      return baseUtc.subtract(const Duration(hours: 3));
    }
    final dstStartUtc = DateTime.utc(year, 3, _nthSunday(year, 3, 2), 7, 0);
    final dstEndUtc = DateTime.utc(year, 11, _nthSunday(year, 11, 1), 6, 0);
    final candEdt = baseUtc.add(const Duration(hours: 4));
    if (!candEdt.isBefore(dstStartUtc) && candEdt.isBefore(dstEndUtc)) {
      return candEdt;
    }
    return baseUtc.add(const Duration(hours: 5));
  }

  /// All UTC start times of [event] on [server] inside [windowStartUtc, windowEndUtc] (inclusive).
  static List<DateTime> occurrencesInWindow(
    GameEvent event,
    ArcheRageServer server,
    DateTime windowStartUtc,
    DateTime windowEndUtc,
  ) {
    final start = windowStartUtc.toUtc();
    final end = windowEndUtc.toUtc();
    final startDay = DateTime.utc(start.year, start.month, start.day).subtract(const Duration(days: 1));
    final endDay = DateTime.utc(end.year, end.month, end.day).add(const Duration(days: 1));
    final out = <DateTime>[];

    for (var day = startDay; !day.isAfter(endDay); day = day.add(const Duration(days: 1))) {
      final anchor = event.igAnchorFor(server);
      if (anchor != null) {
        for (var k = 0; k < 6; k++) {
          final utc = serverWallToUtc(server, day.year, day.month, day.day, anchor.anchorHour + k * 4, anchor.anchorMinute);
          if (!utc.isBefore(start) && !utc.isAfter(end)) out.add(utc);
        }
      } else {
        for (final slot in event.slotsFor(server)) {
          if (!slot.days.contains(day.weekday)) continue;
          final utc = serverWallToUtc(server, day.year, day.month, day.day, slot.hour, slot.minute);
          if (!utc.isBefore(start) && !utc.isAfter(end)) out.add(utc);
        }
      }
    }
    out.sort();
    return out;
  }

  /// Returns the next occurrence strictly after [nowUtc].
  static DateTime nextOccurrenceUtc(GameEvent event, ArcheRageServer server, DateTime nowUtc) {
    final now = nowUtc.toUtc();
    final occs = occurrencesInWindow(event, server, now.add(const Duration(seconds: 1)), now.add(const Duration(days: 8)));
    return occs.first;
  }


  /// Occurrence a One-time alert should target when saved at [savedAtUtc].
  /// The earliest occurrence whose final lead (smallest lead, closest to start)
  /// is still at or after [savedAtUtc].
  static DateTime? oneTimeTargetUtc(
    GameEvent event,
    ArcheRageServer server,
    DateTime savedAtUtc,
    Iterable<int> leads,
  ) {
    if (leads.isEmpty) return null;
    final minLead = leads.reduce((a, b) => a < b ? a : b);
    final saved = savedAtUtc.toUtc();
    final occs = occurrencesInWindow(
      event,
      server,
      saved.subtract(const Duration(days: 1)),
      saved.add(const Duration(days: 8)),
    );
    for (final occ in occs) {
      final finalFire = occ.subtract(Duration(minutes: minLead));
      if (!finalFire.isBefore(saved)) return occ;
    }
    return null;
  }

  /// True if [event] is currently running at [nowUtc].
  static bool isLiveNow(GameEvent event, ArcheRageServer server, DateTime nowUtc) {
    final now = nowUtc.toUtc();
    final startDay = DateTime.utc(now.year, now.month, now.day).subtract(const Duration(days: 1));
    final endDay = DateTime.utc(now.year, now.month, now.day).add(const Duration(days: 1));
    for (var day = startDay; !day.isAfter(endDay); day = day.add(const Duration(days: 1))) {
      final anchor = event.igAnchorFor(server);
      if (anchor != null) {
        for (var k = 0; k < 6; k++) {
          final start = serverWallToUtc(server, day.year, day.month, day.day, anchor.anchorHour + k * 4, anchor.anchorMinute);
          final end = start.add(Duration(minutes: event.durationMinutes));
          if (!now.isBefore(start) && now.isBefore(end)) return true;
        }
      } else {
        for (final slot in event.slotsFor(server)) {
          if (!slot.days.contains(day.weekday)) continue;
          final start = serverWallToUtc(server, day.year, day.month, day.day, slot.hour, slot.minute);
          final end = start.add(Duration(minutes: slot.durationMinutes ?? event.durationMinutes));
          if (!now.isBefore(start) && now.isBefore(end)) return true;
        }
      }
    }
    return false;
  }

  /// Formats a positive countdown duration cleanly for HUD cards.
  static String formatCountdown(Duration d) {
    if (d.isNegative || d.inSeconds <= 0) return 'Now';
    final days = d.inDays;
    final hours = d.inHours % 24;
    final mins = d.inMinutes % 60;
    final secs = d.inSeconds % 60;
    if (days > 0) return '${days}d ${hours}h';
    if (hours > 0) return '${hours}h ${mins}m';
    if (mins > 0) return '${mins}m ${secs.toString().padLeft(2, '0')}s';
    return '${secs}s';
  }

  /// Formats a UTC instant in the user's local timezone for display.
  static String formatLocalSpawn(DateTime spawnUtc, {DateTime? nowLocal}) {
    final local = spawnUtc.toLocal();
    final now = (nowLocal ?? DateTime.now()).toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(local.year, local.month, local.day);
    final diffDays = targetDay.difference(today).inDays;

    const weekdays = {1: 'Mon', 2: 'Tue', 3: 'Wed', 4: 'Thu', 5: 'Fri', 6: 'Sat', 7: 'Sun'};
    final dayLabel = switch (diffDays) {
      0 => 'Today',
      1 => 'Tomorrow',
      _ => weekdays[local.weekday] ?? '',
    };
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final min = local.minute.toString().padLeft(2, '0');
    final ampm = local.hour < 12 ? 'AM' : 'PM';
    return '$dayLabel $hour12:$min $ampm';
  }
}
