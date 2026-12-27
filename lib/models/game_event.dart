import 'package:flutter/foundation.dart';

/// ArcheRage server regions supported by the Events tab.
/// ArcheRage has no separate EU server; players refer to the RU server as EU (RU).
enum ArcheRageServer {
  na('na', 'NA', 'America/New_York', 'US Eastern · DST-aware'),
  ru('ru', 'EU (RU)', 'Europe/Moscow', 'Moscow · UTC+3');

  const ArcheRageServer(this.id, this.label, this.ianaZone, this.zoneHint);

  final String id;
  final String label;
  final String ianaZone;
  final String zoneHint;

  static ArcheRageServer fromId(String? id) => id == 'ru' ? ArcheRageServer.ru : ArcheRageServer.na;
}

enum GameEventCategory {
  daily('Daily'),
  rifts('Rifts'),
  seaPvp('Sea & PvP Events'),
  bosses('World Bosses');

  const GameEventCategory(this.label);
  final String label;
}

/// Fixed weekly server-time slot. [days] uses ISO/Dart DateTime.weekday (1=Mon..7=Sun).
class WeeklySlot {
  const WeeklySlot({required this.days, required this.hour, required this.minute, this.durationMinutes});

  final List<int> days;
  final int hour;
  final int minute;

  /// Slot length when it differs from the event default (Golden Plains morning slots are shorter).
  final int? durationMinutes;
}

/// 4-hour in-game clock anchor in server wall-clock time (repeats every 4h: k=0..5).
class Ig4hAnchor {
  const Ig4hAnchor({required this.anchorHour, required this.anchorMinute});

  final int anchorHour;
  final int anchorMinute;
}

/// One of the verified core ArcheRage events/world bosses.
class GameEvent {
  const GameEvent({
    required this.id,
    required this.name,
    required this.category,
    required this.durationMinutes,
    this.naIgAnchor,
    this.ruIgAnchor,
    this.naSlots = const [],
    this.ruSlots = const [],
  });

  final String id;
  final String name;
  final GameEventCategory category;
  final int durationMinutes;
  final Ig4hAnchor? naIgAnchor;
  final Ig4hAnchor? ruIgAnchor;
  final List<WeeklySlot> naSlots;
  final List<WeeklySlot> ruSlots;

  bool get isInGameClock => naIgAnchor != null;

  Ig4hAnchor? igAnchorFor(ArcheRageServer server) => server == ArcheRageServer.ru ? ruIgAnchor : naIgAnchor;
  List<WeeklySlot> slotsFor(ArcheRageServer server) => server == ArcheRageServer.ru ? ruSlots : naSlots;

  String scheduleSummary(ArcheRageServer server) {
    final anchor = igAnchorFor(server);
    if (anchor != null) {
      final hh = anchor.anchorHour.toString().padLeft(2, '0');
      final mm = anchor.anchorMinute.toString().padLeft(2, '0');
      return 'Every 4h (IG clock · from $hh:$mm ${server.label})';
    }
    final slots = slotsFor(server);
    if (slots.isEmpty) return '';
    final parts = <String>[];
    for (final s in slots) {
      final d = _formatDays(s.days);
      final t = _format24(s.hour, s.minute);
      parts.add('$d $t');
    }
    return '${parts.join(' · ')} (${server.label})';
  }

  static String _format24(int h, int m) => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';

  static String _formatDays(List<int> days) {
    if (days.length == 7) return 'Daily';
    const names = {1: 'Mon', 2: 'Tue', 3: 'Wed', 4: 'Thu', 5: 'Fri', 6: 'Sat', 7: 'Sun'};
    return days.map((d) => names[d] ?? '').join('/');
  }
}

/// Immutable user preferences for In-Game Events & World Bosses alerts.
/// Starts OFF with 0 events selected so existing farm-timer users are never interrupted.

class EventAlertPrefs {
  EventAlertPrefs({
    this.enabled = false,
    this.server = ArcheRageServer.na,
    Set<String> eventIds = const {},
    Set<int> leadMinutes = const {defaultLeadMinutes},
    Set<String> oneTimeIds = const {},
    Map<String, int> oneTimeTargets = const {},
  }) : eventIds = Set.unmodifiable(eventIds.toList()..sort()),
       leadMinutes = Set.unmodifiable(leadMinutes.toList()..sort()),
       oneTimeIds = Set.unmodifiable(oneTimeIds.where(eventIds.contains).toList()..sort()),
       oneTimeTargets = Map.unmodifiable({
         for (final e in oneTimeTargets.entries)
           if (eventIds.contains(e.key) && oneTimeIds.contains(e.key)) e.key: e.value,
       });

  static const int defaultLeadMinutes = 15;
  static const List<int> validLeadOptions = [0, 5, 10, 15, 30, 60];

  final bool enabled;
  final ArcheRageServer server;
  final Set<String> eventIds;
  final Set<int> leadMinutes;

  /// Event ids set to One-time. Anything not listed is Repeating.
  final Set<String> oneTimeIds;

  /// Occurrence UTC ms chosen when a One-time event was activated or saved.
  final Map<String, int> oneTimeTargets;

  bool get canActivate => eventIds.isNotEmpty && leadMinutes.isNotEmpty;

  EventAlertPrefs copyWith({
    bool? enabled,
    ArcheRageServer? server,
    Set<String>? eventIds,
    Set<int>? leadMinutes,
    Set<String>? oneTimeIds,
    Map<String, int>? oneTimeTargets,
  }) => EventAlertPrefs(
    enabled: enabled ?? this.enabled,
    server: server ?? this.server,
    eventIds: eventIds ?? this.eventIds,
    leadMinutes: leadMinutes ?? this.leadMinutes,
    oneTimeIds: oneTimeIds ?? this.oneTimeIds,
    oneTimeTargets: oneTimeTargets ?? this.oneTimeTargets,
  );

  bool sameSelectionsAs(EventAlertPrefs other) =>
      server == other.server &&
      setEquals(eventIds, other.eventIds) &&
      setEquals(leadMinutes, other.leadMinutes) &&
      setEquals(oneTimeIds, other.oneTimeIds);

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'server': server.id,
    'events': eventIds.toList()..sort(),
    'leads': leadMinutes.toList()..sort(),
    'oneTime': oneTimeIds.toList()..sort(),
    'oneTimeTargets': {
      for (final id in (oneTimeTargets.keys.toList()..sort())) id: oneTimeTargets[id],
    },
  };

  /// Payload for POST /event-prefs (subscriptionId added by PushAlertService).
  Map<String, dynamic> toServerPayload() => {
    'enabled': enabled,
    'server': server.id,
    'events': eventIds.toList()..sort(),
    'leads': leadMinutes.toList()..sort(),
    'oneTime': oneTimeIds.toList()..sort(),
  };

  factory EventAlertPrefs.fromJson(Map<String, dynamic> json, Set<String> validEventIds) {
    final enabled = json['enabled'] == true;
    final server = ArcheRageServer.fromId(json['server'] as String?);
    final rawEvents = json['events'];
    final events = <String>{};
    if (rawEvents is List) {
      for (final e in rawEvents) {
        if (e is String && validEventIds.contains(e)) events.add(e);
      }
    }
    final rawLeads = json['leads'];
    final leads = <int>{};
    if (rawLeads is List) {
      for (final l in rawLeads) {
        if (l is int && validLeadOptions.contains(l)) leads.add(l);
      }
    }
    if (leads.isEmpty) leads.add(defaultLeadMinutes);
    final oneTime = <String>{};
    final rawOne = json['oneTime'];
    if (rawOne is List) {
      for (final e in rawOne) {
        if (e is String && events.contains(e)) oneTime.add(e);
      }
    }
    final targets = <String, int>{};
    final rawTargets = json['oneTimeTargets'];
    if (rawTargets is Map) {
      rawTargets.forEach((k, v) {
        if (k is String && oneTime.contains(k) && v is num) targets[k] = v.toInt();
      });
    }
    return EventAlertPrefs(
      enabled: enabled && events.isNotEmpty,
      server: server,
      eventIds: events,
      leadMinutes: leads,
      oneTimeIds: oneTime,
      oneTimeTargets: targets,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is EventAlertPrefs && enabled == other.enabled && sameSelectionsAs(other);

  @override
  int get hashCode => Object.hash(
    enabled,
    server,
    Object.hashAll(eventIds),
    Object.hashAll(leadMinutes),
    Object.hashAll(oneTimeIds),
  );
}
