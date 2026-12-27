import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/game_event.dart';
import '../util/log.dart';
import 'event_schedule.dart';
import 'push_service.dart';

/// Fired in-app when a saved event alert hits its lead-time window while open.
class EventAlertFire {
  const EventAlertFire({
    required this.event,
    required this.occurrenceUtc,
    required this.leadMinutes,
    this.server = ArcheRageServer.na,
  });

  final GameEvent event;
  final DateTime occurrenceUtc;
  final int leadMinutes;
  final ArcheRageServer server;

  String get _minuteWord => leadMinutes == 1 ? 'minute' : 'minutes';

  /// Title copy. Lead 0 fires at the event start.
  /// Uses the configured lead, not the clock when the alert is shown.
  String get title => leadMinutes == 0
      ? '${event.name} is live now!'
      : '${event.name} starts in $leadMinutes $_minuteWord';

  /// Body that repeats the minutes and names the server.
  String get body => leadMinutes == 0
      ? '${event.name} is starting now (${server.label})'
      : '${event.name} is about to start in $leadMinutes $_minuteWord (${server.label})';

  /// In-app snackbar copy: title and body together.
  String get message => '$title\n$body';
}

class EventCommitResult {
  const EventCommitResult({required this.ok, required this.syncedPush, this.error});

  final bool ok;
  final bool syncedPush;
  final String? error;
}

/// Manages optional In-Game Events & World Bosses alert state.
///
/// Key invariants:
/// - Defaults to OFF with 0 events selected.
/// - All checkbox, lead-time, and server edits mutate [_draft] ONLY (zero network calls).
/// - Network sync (one POST /event-prefs) runs ONLY on explicit [activate],
///   [saveChanges], [pause], or when Web Push is later enabled/relinked.
/// - Completely isolated from Farm Timers.
class EventAlertController extends ChangeNotifier {
  EventAlertController({
    SharedPreferencesAsync? prefs,
    this.push,
    DateTime Function()? clock,
  }) : _prefs = prefs ?? SharedPreferencesAsync(),
       _clock = clock ?? (() => DateTime.now().toUtc());

  static const kPrefsKey = 'event_alert_prefs_v1';

  final SharedPreferencesAsync _prefs;
  final PushAlertService? push;
  final DateTime Function() _clock;

  EventAlertPrefs _saved = EventAlertPrefs();
  EventAlertPrefs _draft = EventAlertPrefs();
  bool _loaded = false;
  bool _busy = false;
  String? _lastError;

  final _alertStream = StreamController<EventAlertFire>.broadcast();
  final _firedKeys = <String>{};
  Timer? _ticker;

  EventAlertPrefs get saved => _saved;
  EventAlertPrefs get draft => _draft;
  bool get loaded => _loaded;
  bool get busy => _busy;
  String? get lastError => _lastError;

  bool get isActive => _saved.enabled;
  bool get canActivate => _draft.canActivate;
  bool get hasUnsavedChanges => _saved.enabled && !_draft.sameSelectionsAs(_saved);
  bool get pushActive => push?.active ?? false;

  Stream<EventAlertFire> get alerts => _alertStream.stream;

  Future<void> load() async {
    try {
      final raw = await _prefs.getString(kPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          _saved = EventAlertPrefs.fromJson(decoded, EventSchedule.validIds);
          _draft = _saved;
        }
      }
    } catch (e) {
      logDebug('EventAlertController load failed', e);
    }
    _loaded = true;
    await expireCompletedOneTime();
    notifyListeners();
  }

  /// Starts the lightweight 30-second local check for in-app alerts (zero network calls).
  void startTicking() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) => checkDueLocalAlerts());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    unawaited(_alertStream.close());
    super.dispose();
  }

  // ---- Local-only draft mutations (ZERO network calls) ----

  void setDraftServer(ArcheRageServer server) {
    if (_draft.server == server) return;
    _draft = _draft.copyWith(server: server);
    _lastError = null;
    notifyListeners();
  }

  void toggleDraftEvent(String eventId) {
    if (!EventSchedule.validIds.contains(eventId)) return;
    final next = Set<String>.from(_draft.eventIds);
    final one = Set<String>.from(_draft.oneTimeIds);
    if (!next.remove(eventId)) {
      next.add(eventId);
    } else {
      one.remove(eventId);
    }
    _draft = _draft.copyWith(eventIds: next, oneTimeIds: one);
    _lastError = null;
    notifyListeners();
  }

  /// Local-only Repeating / One-time choice. No network call.
  void setDraftOneTime(String eventId, bool oneTime) {
    if (!_draft.eventIds.contains(eventId)) return;
    final one = Set<String>.from(_draft.oneTimeIds);
    if (oneTime) {
      one.add(eventId);
    } else {
      one.remove(eventId);
    }
    if (one.length == _draft.oneTimeIds.length && one.containsAll(_draft.oneTimeIds)) return;
    _draft = _draft.copyWith(oneTimeIds: one);
    _lastError = null;
    notifyListeners();
  }

  void toggleDraftLead(int minutes) {
    if (!EventAlertPrefs.validLeadOptions.contains(minutes)) return;
    final next = Set<int>.from(_draft.leadMinutes);
    if (next.contains(minutes)) {
      if (next.length == 1) return; // keep at least one lead time selected
      next.remove(minutes);
    } else {
      next.add(minutes);
    }
    _draft = _draft.copyWith(leadMinutes: next);
    _lastError = null;
    notifyListeners();
  }

  void discardDraft() {
    _draft = _saved;
    _lastError = null;
    notifyListeners();
  }

  // ---- Explicit commit actions (at most 1 POST /event-prefs when Web Push is active) ----

  Future<EventCommitResult> activate() async {
    if (!canActivate) {
      return const EventCommitResult(ok: false, syncedPush: false, error: 'Pick at least one event');
    }
    return _commit(_draft.copyWith(enabled: true));
  }

  Future<EventCommitResult> saveChanges() async {
    if (!canActivate) {
      return const EventCommitResult(ok: false, syncedPush: false, error: 'Pick at least one event');
    }
    return _commit(_draft.copyWith(enabled: true));
  }

  Future<EventCommitResult> pause() async {
    // Keep the user's selected events/leads/server so re-activating is one tap.
    final next = _saved.copyWith(enabled: false);
    return _commit(next);
  }

  EventAlertPrefs _withOneTimeTargets(EventAlertPrefs next) {
    if (!next.enabled || next.oneTimeIds.isEmpty) {
      return next.copyWith(oneTimeTargets: const {});
    }
    final now = _clock();
    final targets = <String, int>{};
    for (final id in next.oneTimeIds) {
      final ev = EventSchedule.byId[id];
      if (ev == null) continue;
      final kept = _saved.oneTimeTargets[id];
      final sameSchedule = _saved.enabled && _saved.server == next.server && _saved.leadMinutes.length == next.leadMinutes.length && _saved.leadMinutes.containsAll(next.leadMinutes);
      if (kept != null && sameSchedule && _saved.oneTimeIds.contains(id)) {
        targets[id] = kept;
        continue;
      }
      final occ = EventSchedule.oneTimeTargetUtc(ev, next.server, now, next.leadMinutes);
      if (occ != null) targets[id] = occ.millisecondsSinceEpoch;
    }
    return next.copyWith(oneTimeTargets: targets);
  }

  /// Disables One-time events whose target occurrence's final lead has passed.
  /// Local only: the Worker applies the same rule in D1, so no polling request.
  Future<bool> expireCompletedOneTime() async {
    if (!_saved.enabled || _saved.oneTimeIds.isEmpty) return false;
    final now = _clock().millisecondsSinceEpoch;
    final minLead = _saved.leadMinutes.reduce((a, b) => a < b ? a : b);
    final done = <String>{};
    for (final id in _saved.oneTimeIds) {
      final target = _saved.oneTimeTargets[id];
      if (target == null) continue;
      final finalFire = target - minLead * 60 * 1000;
      if (now >= finalFire) done.add(id);
    }
    if (done.isEmpty) return false;
    final before = _saved;
    final nextEvents = Set<String>.from(_saved.eventIds)..removeAll(done);
    final nextOne = Set<String>.from(_saved.oneTimeIds)..removeAll(done);
    final nextTargets = Map<String, int>.from(_saved.oneTimeTargets)..removeWhere((k, _) => done.contains(k));
    _saved = _saved.copyWith(
      enabled: nextEvents.isNotEmpty && _saved.enabled,
      eventIds: nextEvents,
      oneTimeIds: nextOne,
      oneTimeTargets: nextTargets,
    );
    final draftMatches = _draft.sameSelectionsAs(before) && _draft.enabled == before.enabled;
    if (draftMatches) {
      _draft = _saved;
    } else {
      final draftEvents = Set<String>.from(_draft.eventIds)..removeAll(done);
      final draftOne = Set<String>.from(_draft.oneTimeIds)..removeAll(done);
      _draft = _draft.copyWith(eventIds: draftEvents, oneTimeIds: draftOne);
    }
    await _persist(_saved);
    notifyListeners();
    return true;
  }

  Future<EventCommitResult> _commit(EventAlertPrefs next) async {
    _busy = true;
    _lastError = null;
    notifyListeners();
    try {
      next = _withOneTimeTargets(next);
      _saved = next;
      _draft = next;
      await _persist(next);
      var synced = false;
      final svc = push;
      if (svc != null && svc.active) {
        synced = await svc.saveEventPrefs(next);
        if (!synced && svc.lastError != null) {
          _lastError = svc.lastError;
        }
      }
      return EventCommitResult(ok: true, syncedPush: synced, error: _lastError);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _persist(EventAlertPrefs prefs) async {
    try {
      await _prefs.setString(kPrefsKey, jsonEncode(prefs.toJson()));
    } catch (e) {
      logDebug('EventAlertController save failed', e);
    }
  }

  /// Evaluates whether any saved event alert is due right now for in-app notification.
  /// Purely local — makes zero network calls.
  void checkDueLocalAlerts() {
    if (!_saved.enabled || _saved.eventIds.isEmpty || _saved.leadMinutes.isEmpty) {
      unawaited(expireCompletedOneTime());
      return;
    }
    final now = _clock();
    final windowStart = now.subtract(const Duration(seconds: 45));
    final maxLead = _saved.leadMinutes.reduce((a, b) => a > b ? a : b);
    final minLead = _saved.leadMinutes.reduce((a, b) => a < b ? a : b);
    final occStart = windowStart.add(Duration(minutes: minLead));
    final occEnd = now.add(Duration(minutes: maxLead));

    for (final id in _saved.eventIds) {
      final ev = EventSchedule.byId[id];
      if (ev == null) continue;
      final occs = EventSchedule.occurrencesInWindow(ev, _saved.server, occStart, occEnd);
      final oneTarget = _saved.oneTimeIds.contains(id) ? _saved.oneTimeTargets[id] : null;
      for (final occ in occs) {
        if (oneTarget != null && occ.millisecondsSinceEpoch != oneTarget) continue;
        for (final lead in _saved.leadMinutes) {
          final fireAt = occ.subtract(Duration(minutes: lead));
          if (!fireAt.isBefore(windowStart) && !fireAt.isAfter(now)) {
            final key = '${ev.id}|${occ.millisecondsSinceEpoch}|$lead';
            if (_firedKeys.add(key)) {
              _alertStream.add(EventAlertFire(event: ev, occurrenceUtc: occ, leadMinutes: lead, server: _saved.server));
            }
          }
        }
      }
    }
    if (_firedKeys.length > 200) _firedKeys.clear();
    unawaited(expireCompletedOneTime());
  }
}
