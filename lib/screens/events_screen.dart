import 'dart:async';

import 'package:flutter/material.dart';

import '../models/farm_timer.dart';
import '../models/game_event.dart';
import '../platform/pwa_bridge.dart';
import '../services/event_alert_controller.dart';
import '../services/event_schedule.dart';
import '../services/push_service.dart';
import '../theme/app_theme.dart';

/// Optional, completely isolated In-Game Events & World Bosses tab.
///
/// Select-before-activate + local-draft pattern:
/// - Editing server (NA / EU (RU)), lead times, or per-event checkboxes NEVER
///   makes network requests.
/// - Only explicit Activate, Save Changes, or Pause / Turn Off commits and
///   (when Web Push is enabled) sends a single POST /event-prefs call.
class EventsScreen extends StatefulWidget {
  const EventsScreen({
    super.key,
    required this.eventAlerts,
    this.clock,
    this.push,
    this.bridge = const NoPwaBridge(),
    this.timers,
  });

  final EventAlertController eventAlerts;
  final DateTime Function()? clock;
  final PushAlertService? push;
  final PwaBridge bridge;

  /// Current farm timers, passed to the shared Web Push registration path.
  final List<FarmTimer> Function()? timers;

  @override
  State<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends State<EventsScreen> {
  Timer? _countdownTimer;
  bool _activating = false;
  String? _statusNote;

  static const _enableTimeout = Duration(seconds: 45);
  static const blockedNote =
      'Notifications are blocked in browser settings — using in-app alerts only';
  static const homeScreenNote =
      'Add to Home Screen for closed-app push alerts — using in-app alerts for now';
  static const unsupportedNote =
      'This browser cannot receive closed-app push alerts — using in-app alerts only';
  static const failedNote =
      'Could not turn on closed-app push alerts — using in-app alerts only';

  DateTime get _nowUtc => (widget.clock ?? () => DateTime.now().toUtc())();

  @override
  void initState() {
    super.initState();
    unawaited(_prefetchKey());
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      widget.eventAlerts.checkDueLocalAlerts();
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      widget.eventAlerts.checkDueLocalAlerts();
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  Future<void> _prefetchKey() async {
    final push = widget.push;
    if (push == null || !push.hasServer || push.cachedVapidKey != null) return;
    try {
      await push.fetchVapidKey();
    } catch (_) {}
  }

  String _unsupportedNote() {
    final info = widget.bridge.info;
    if (info.ios && !info.standalone) return homeScreenNote;
    return unsupportedNote;
  }

  /// Enables Web Push inside the Activate tap when it is supported and not on.
  /// Returns a status note when the app should stay on local alerts.
  Future<String?> _enablePushFromTap() async {
    final push = widget.push;
    final info = widget.bridge.info;
    if (push == null || !push.hasServer) return null;
    if (push.active) return null;
    if (!info.pushSupported) return _unsupportedNote();
    if (info.permission == 'denied') return blockedNote;
    final key = push.cachedVapidKey;
    if (key == null) {
      unawaited(_prefetchKey());
      return failedNote;
    }
    // Must start inside the tap, before any await, so iOS keeps the gesture.
    final pending = widget.bridge.enablePush(key);
    try {
      final sub = await pending.timeout(_enableTimeout);
      final timers = widget.timers?.call() ?? const <FarmTimer>[];
      final ok = await push.register(sub, timers).timeout(_enableTimeout);
      if (!ok || !push.active) return failedNote;
      return null;
    } on TimeoutException {
      return failedNote;
    } catch (e) {
      final msg = e.toString().toLowerCase();
      if (msg.contains('denied') || widget.bridge.info.permission == 'denied') return blockedNote;
      if (msg.contains('not supported') || msg.contains('home screen')) return _unsupportedNote();
      return failedNote;
    }
  }

  Future<void> _activate() async {
    if (_activating || widget.eventAlerts.busy) return;
    if (!widget.eventAlerts.canActivate) return;
    setState(() {
      _activating = true;
      _statusNote = null;
    });
    final note = await _enablePushFromTap();
    final res = await widget.eventAlerts.activate();
    if (mounted) {
      setState(() {
        _activating = false;
        _statusNote = note;
      });
    }
    if (!mounted) return;
    final msg = res.error != null
        ? 'Saved locally (push sync failed: ${res.error})'
        : res.syncedPush
        ? 'Event alerts activated and synced to Web Push.'
        : 'Event alerts activated (local on-device mode).';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _saveChanges() async {
    final res = await widget.eventAlerts.saveChanges();
    if (!mounted) return;
    final msg = res.error != null
        ? 'Saved locally (push sync failed: ${res.error})'
        : res.syncedPush
        ? 'Event alert changes saved.'
        : 'Event alert changes saved locally.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _pause() async {
    final res = await widget.eventAlerts.pause();
    if (!mounted) return;
    final msg = res.error != null
        ? 'Event alerts paused locally (${res.error})'
        : 'Event alerts paused. Your farm timers are unaffected.';
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.eventAlerts,
      builder: (context, _) {
        final ctrl = widget.eventAlerts;
        final draft = ctrl.draft;
        final nowUtc = _nowUtc;
        final nowLocal = nowUtc.toLocal();

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Column(
              children: [
                if (ctrl.hasUnsavedChanges)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _UnsavedBanner(
                      busy: ctrl.busy,
                      canSave: ctrl.canActivate,
                      onSave: _saveChanges,
                      onDiscard: ctrl.discardDraft,
                    ),
                  ),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    children: [
                      _HeaderRow(controller: ctrl),
                      const SizedBox(height: 12),
                      _ControlPanel(
                        controller: ctrl,
                        onActivate: _activate,
                        onSave: _saveChanges,
                        onPause: _pause,
                        activating: _activating,
                        statusNote: _statusNote,
                        push: widget.push,
                        bridge: widget.bridge,
                      ),
                      const SizedBox(height: 16),
                      for (final cat in GameEventCategory.values) ...[
                        _CategorySection(
                          category: cat,
                          events: EventSchedule.byCategory(cat),
                          server: draft.server,
                          selectedIds: draft.eventIds,
                          nowUtc: nowUtc,
                          nowLocal: nowLocal,
                          onToggle: ctrl.toggleDraftEvent,
                          oneTimeIds: draft.oneTimeIds,
                          onOneTime: ctrl.setDraftOneTime,
                        ),
                        const SizedBox(height: 14),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _HeaderRow extends StatelessWidget {
  const _HeaderRow({required this.controller});

  final EventAlertController controller;

  @override
  Widget build(BuildContext context) {
    final active = controller.isActive;
    final pushOn = controller.pushActive;
    final statusLabel = !active
        ? 'OFF'
        : pushOn
        ? 'ACTIVE · PUSH'
        : 'ACTIVE · LOCAL';
    final statusColor = !active
        ? AppColors.textMuted
        : pushOn
        ? AppColors.ready
        : AppColors.growing;

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 8,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Events & World Bosses', style: AppTypography.display(fontSize: 21, color: AppColors.goldBright)),
                const SizedBox(width: 10),
                Container(
                  key: const Key('eventsStatusBadge'),
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: statusColor.withValues(alpha: 0.55)),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              'Optional ArcheRage alerts · Independent of Farm Timers (${controller.draft.server.zoneHint})',
              style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
            ),
          ],
        ),
        _ServerToggle(
          selected: controller.draft.server,
          onSelect: controller.setDraftServer,
        ),
      ],
    );
  }
}

class _ServerToggle extends StatelessWidget {
  const _ServerToggle({required this.selected, required this.onSelect});

  final ArcheRageServer selected;
  final ValueChanged<ArcheRageServer> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.borderWood),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _ServerChip(
            key: const Key('serverToggleNa'),
            label: ArcheRageServer.na.label,
            selected: selected == ArcheRageServer.na,
            onTap: () => onSelect(ArcheRageServer.na),
          ),
          const SizedBox(width: 4),
          _ServerChip(
            key: const Key('serverToggleRu'),
            label: ArcheRageServer.ru.label,
            selected: selected == ArcheRageServer.ru,
            onTap: () => onSelect(ArcheRageServer.ru),
          ),
        ],
      ),
    );
  }
}

class _ServerChip extends StatelessWidget {
  const _ServerChip({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(7),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? AppColors.gold : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: selected ? AppColors.background : AppColors.textSecondary,
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

class _ControlPanel extends StatelessWidget {
  const _ControlPanel({
    required this.controller,
    required this.onActivate,
    required this.onSave,
    required this.onPause,
    this.activating = false,
    this.statusNote,
    this.push,
    this.bridge = const NoPwaBridge(),
  });

  final EventAlertController controller;
  final VoidCallback onActivate;
  final VoidCallback onSave;
  final VoidCallback onPause;
  final bool activating;
  final String? statusNote;
  final PushAlertService? push;
  final PwaBridge bridge;

  String get _caption {
    if (statusNote != null) return statusNote!;
    if (controller.pushActive) {
      return 'Web Push is on. Picking events stays local until you tap Activate or Save Changes.';
    }
    final info = bridge.info;
    if (push != null && push!.hasServer && info.pushSupported && info.permission != 'denied') {
      return 'Will ask for notification permission for closed-app alerts';
    }
    if (info.permission == 'denied') {
      return _EventsScreenState.blockedNote;
    }
    if (info.ios && !info.standalone) {
      return _EventsScreenState.homeScreenNote;
    }
    return 'Local alerts only. Closed-app push alerts are not available in this browser.';
  }

  @override
  Widget build(BuildContext context) {
    final draft = controller.draft;
    final selectedCount = draft.eventIds.length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: controller.isActive ? AppColors.borderGold : AppColors.borderWood),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.notifications_none, size: 17, color: AppColors.gold),
              const SizedBox(width: 6),
              const Text(
                'ALERT LEAD TIME',
                style: TextStyle(
                  color: AppColors.goldBright,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                ),
              ),
              const Spacer(),
              Text(
                '$selectedCount / ${EventSchedule.coreEvents.length} selected',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final m in EventAlertPrefs.validLeadOptions)
                FilterChip(
                  key: Key('leadChip_$m'),
                  label: Text(m == 0 ? 'Live now' : '${m}m before'),
                  selected: draft.leadMinutes.contains(m),
                  selectedColor: AppColors.gold.withValues(alpha: 0.24),
                  checkmarkColor: AppColors.goldBright,
                  side: BorderSide(
                    color: draft.leadMinutes.contains(m) ? AppColors.gold : AppColors.borderWood,
                  ),
                  labelStyle: TextStyle(
                    color: draft.leadMinutes.contains(m) ? AppColors.parchment : AppColors.textSecondary,
                    fontSize: 12.5,
                    fontWeight: draft.leadMinutes.contains(m) ? FontWeight.w600 : FontWeight.w400,
                  ),
                  onSelected: (_) => controller.toggleDraftLead(m),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!controller.isActive) ...[
                FilledButton.icon(
                  key: const Key('activateEventsBtn'),
                  onPressed: activating || controller.busy || !controller.canActivate ? null : onActivate,
                  icon: activating
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.notifications_active_outlined, size: 18),
                  label: Text(activating ? 'Activating…' : 'Activate Event Alerts'),
                ),
                if (!controller.canActivate)
                  const Text(
                    'Pick at least one event',
                    key: Key('pickEventHint'),
                    style: TextStyle(color: AppColors.textMuted, fontSize: 12.5),
                  ),
              ] else ...[
                OutlinedButton.icon(
                  key: const Key('pauseEventsBtn'),
                  onPressed: controller.busy ? null : onPause,
                  icon: const Icon(Icons.pause_circle_outline, size: 18, color: AppColors.gold),
                  label: const Text('Pause / Turn Off'),
                ),
                if (controller.hasUnsavedChanges)
                  FilledButton.icon(
                    onPressed: controller.busy || !controller.canActivate ? null : onSave,
                    icon: const Icon(Icons.save_outlined, size: 18),
                    label: const Text('Save Changes'),
                  ),
              ],
            ],
          ),
          const SizedBox(height: 8),
          Text(
            _caption,
            key: const Key('eventPushCaption'),
            style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
          ),
        ],
      ),
    );
  }
}

class _UnsavedBanner extends StatelessWidget {
  const _UnsavedBanner({
    required this.busy,
    required this.canSave,
    required this.onSave,
    required this.onDiscard,
  });

  final bool busy;
  final bool canSave;
  final VoidCallback onSave;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('unsavedEventsBanner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.gold),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 10,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.edit_notifications_outlined, size: 18, color: AppColors.goldBright),
              const SizedBox(width: 8),
              Text(
                canSave ? 'Unsaved changes' : 'Pick at least one event to save',
                style: const TextStyle(color: AppColors.parchment, fontWeight: FontWeight.w600, fontSize: 13),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                key: const Key('discardEventsBtn'),
                onPressed: busy ? null : onDiscard,
                child: const Text('Discard'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                key: const Key('saveEventsBtn'),
                onPressed: busy || !canSave ? null : onSave,
                child: const Text('Save Changes'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategorySection extends StatelessWidget {
  const _CategorySection({
    required this.category,
    required this.events,
    required this.server,
    required this.selectedIds,
    required this.nowUtc,
    required this.nowLocal,
    required this.onToggle,
    required this.oneTimeIds,
    required this.onOneTime,
  });

  final GameEventCategory category;
  final List<GameEvent> events;
  final ArcheRageServer server;
  final Set<String> selectedIds;
  final DateTime nowUtc;
  final DateTime nowLocal;
  final ValueChanged<String> onToggle;
  final Set<String> oneTimeIds;
  final void Function(String eventId, bool oneTime) onOneTime;

  IconData get _icon => switch (category) {
    GameEventCategory.daily => Icons.wb_twilight,
    GameEventCategory.rifts => Icons.auto_awesome,
    GameEventCategory.seaPvp => Icons.sailing,
    GameEventCategory.bosses => Icons.shield_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final picked = events.where((e) => selectedIds.contains(e.id)).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 2, bottom: 8),
          child: Row(
            children: [
              Icon(_icon, size: 17, color: AppColors.gold),
              const SizedBox(width: 7),
              Text(
                category.label.toUpperCase(),
                style: const TextStyle(
                  color: AppColors.goldBright,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 1.0,
                ),
              ),
              const Spacer(),
              Text(
                '$picked / ${events.length}',
                style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
              ),
            ],
          ),
        ),
        for (final ev in events) ...[
          _EventCard(
            event: ev,
            server: server,
            selected: selectedIds.contains(ev.id),
            nowUtc: nowUtc,
            nowLocal: nowLocal,
            onToggle: () => onToggle(ev.id),
            oneTime: oneTimeIds.contains(ev.id),
            onOneTime: (v) => onOneTime(ev.id, v),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _EventCard extends StatelessWidget {
  const _EventCard({
    required this.event,
    required this.server,
    required this.selected,
    required this.nowUtc,
    required this.nowLocal,
    required this.onToggle,
    required this.oneTime,
    required this.onOneTime,
  });

  final GameEvent event;
  final ArcheRageServer server;
  final bool selected;
  final DateTime nowUtc;
  final DateTime nowLocal;
  final VoidCallback onToggle;
  final bool oneTime;
  final ValueChanged<bool> onOneTime;

  @override
  Widget build(BuildContext context) {
    final live = EventSchedule.isLiveNow(event, server, nowUtc);
    final nextUtc = EventSchedule.nextOccurrenceUtc(event, server, nowUtc);
    final remaining = nextUtc.difference(nowUtc);
    final countdown = EventSchedule.formatCountdown(remaining);
    final localSpawn = EventSchedule.formatLocalSpawn(nextUtc, nowLocal: nowLocal);

    return Material(
      color: selected ? AppColors.surfaceHigh : AppColors.surface,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        key: Key('eventCard_${event.id}'),
        onTap: onToggle,
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(color: selected ? AppColors.borderGold : AppColors.borderWood),
          ),
          child: Row(
            children: [
              Checkbox(
                key: Key('eventCheck_${event.id}'),
                value: selected,
                activeColor: AppColors.gold,
                checkColor: AppColors.background,
                onChanged: (_) => onToggle(),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event.name,
                      style: const TextStyle(
                        color: AppColors.parchment,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      event.scheduleSummary(server),
                      style: const TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (selected) ...[
                      const SizedBox(height: 6),
                      _RepeatPill(
                        eventId: event.id,
                        oneTime: oneTime,
                        onChanged: onOneTime,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: (live ? AppColors.ready : AppColors.gold).withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(
                        color: (live ? AppColors.ready : AppColors.gold).withValues(alpha: 0.5),
                      ),
                    ),
                    child: Text(
                      live ? 'LIVE NOW' : 'in $countdown',
                      style: TextStyle(
                        color: live ? AppColors.ready : AppColors.goldBright,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    localSpawn,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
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

class _RepeatPill extends StatelessWidget {
  const _RepeatPill({required this.eventId, required this.oneTime, required this.onChanged});

  final String eventId;
  final bool oneTime;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: Key('repeatPill_$eventId'),
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: AppColors.background.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.borderGold),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _seg('Repeating', !oneTime, () => onChanged(false), Key('repeatMode_$eventId')),
          _seg('One-time', oneTime, () => onChanged(true), Key('oneTimeMode_$eventId')),
        ],
      ),
    );
  }

  Widget _seg(String label, bool active, VoidCallback onTap, Key key) {
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: active ? AppColors.gold.withValues(alpha: 0.28) : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: active ? AppColors.goldBright : AppColors.textMuted,
            fontSize: 11,
            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
