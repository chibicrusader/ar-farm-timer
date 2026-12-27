import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/farm_item.dart';
import '../models/farm_timer.dart';
import '../platform/pwa_bridge.dart';
import '../services/backup_service.dart';
import '../services/event_alert_controller.dart';
import '../services/notification_service.dart';
import '../services/push_service.dart';
import '../services/timer_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/install_banner.dart';
import '../widgets/timer_queue_sheet.dart';
import 'catalog_screen.dart';
import 'events_screen.dart';
import 'install_guide_screen.dart';
import 'moved_screen.dart';
import 'settings_screen.dart';
import 'timers_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.controller,
    required this.items,
    this.bridge = const NoPwaBridge(),
    this.push,
    this.eventAlerts,
    this.prefs,
  });
  final TimerController controller;
  final List<FarmItem> items;
  final PwaBridge bridge;
  final PushAlertService? push;
  final EventAlertController? eventAlerts;
  final SharedPreferencesAsync? prefs;

  static const installHintKey = 'install_hint_dismissed';

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  StreamSubscription<TimerAlert>? _sub;
  StreamSubscription<EventAlertFire>? _eventSub;
  EventAlertController? _ownedEventAlerts;
  EventAlertController get _eventAlerts => widget.eventAlerts ?? (_ownedEventAlerts ??= EventAlertController(prefs: widget.prefs, push: widget.push));
  bool _hintDismissed = true;
  bool _updateReady = false;
  bool _starting = false;

  /// Old address with saved data: show the "moved" notice (web/moved.js).
  late bool _showMoved;

  @override
  void initState() {
    super.initState();
    _sub = widget.controller.alerts.listen(_onAlert);
    _eventSub = _eventAlerts.alerts.listen(_onEventAlert);
    if (widget.eventAlerts == null) {
      unawaited(_eventAlerts.load());
    }
    final info = widget.bridge.info;
    if (info.showInstallHint) {
      unawaited(
        (widget.prefs ?? SharedPreferencesAsync()).getBool(HomeScreen.installHintKey).then((v) {
          if (mounted) setState(() => _hintDismissed = v ?? false);
        }),
      );
    }
    widget.bridge.onUpdateReady(() {
      if (mounted) setState(() => _updateReady = true);
    });
    _showMoved = info.movedTo != null && !widget.bridge.movedDismissed;
    final payload = widget.bridge.takeImport();
    if (payload != null) WidgetsBinding.instance.addPostFrameCallback((_) => _offerImport(payload));
  }

  void _continueHere() {
    widget.bridge.dismissMoved();
    setState(() => _showMoved = false);
  }

  /// One-tap transfer from the old address (`#import=` link): confirm, then
  /// MERGE into the timers here. Never replaces anything.
  Future<void> _offerImport(String payload) async {
    final c = widget.controller;
    if (!c.loaded) {
      // Wait for saved timers to load first, or the merge would be lost.
      void wait() {
        if (!c.loaded) return;
        c.removeListener(wait);
        unawaited(_offerImport(payload));
      }

      c.addListener(wait);
      return;
    }
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final List<FarmTimer> timers;
    try {
      timers = BackupService.decodeTransfer(payload);
    } on FormatException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not import: ${e.message}')));
      return;
    }
    if (timers.isEmpty) return;
    final n = timers.length;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('importLinkDialog'),
        scrollable: true,
        title: Text('Import $n timer${n == 1 ? '' : 's'}?'),
        content: Text(
          'This link carries timers from the old address. Only import a link you made yourself. '
          '${c.timers.isEmpty ? 'They will be saved here.' : 'They will be added to the ${c.timers.length} timer${c.timers.length == 1 ? '' : 's'} you have here; nothing is deleted.'}'
          '\n\n${timers.take(5).map((t) => '• ${t.itemName}${t.label == null ? '' : ' (${t.label})'}').join('\n')}${n > 5 ? '\n• and ${n - 5} more' : ''}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            key: const Key('importLinkMerge'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final added = await c.importTimers(timers);
    if (!mounted) return;
    setState(() => _tab = 0);
    final push = widget.push;
    final alerts = push != null && !push.active ? ' Turn on alerts in Settings → Alerts.' : '';
    messenger.showSnackBar(SnackBar(content: Text('Imported $added timer${added == 1 ? '' : 's'}.$alerts')));
  }

  void _dismissHint() {
    setState(() => _hintDismissed = true);
    unawaited((widget.prefs ?? SharedPreferencesAsync()).setBool(HomeScreen.installHintKey, true));
  }

  void _onEventAlert(EventAlertFire fire) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(fire.message),
        action: SnackBarAction(label: 'Events', onPressed: () => setState(() => _tab = 2)),
      ),
    );
  }

  @override
  void dispose() {
    unawaited(_sub?.cancel());
    unawaited(_eventSub?.cancel());
    _ownedEventAlerts?.dispose();
    super.dispose();
  }

  void _onAlert(TimerAlert a) {
    if (!mounted) return;
    final where = a.timer.label != null ? ' (${a.timer.label})' : '';
    final ready = a.status == TimerStatus.ready && !a.witherWarning;
    final msg = a.witherWarning
        ? '${a.timer.itemName}$where will wither soon. Harvest it!'
        : ready
        ? '${a.timer.itemName}$where is ready to harvest!'
        : '${a.timer.itemName}$where has withered.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              ready ? Icons.notifications_active : Icons.warning_amber,
              color: ready ? AppColors.ready : AppColors.overdue,
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(msg)),
          ],
        ),
        duration: Duration(seconds: widget.controller.notifications.mode == NotificationMode.inAppOnly ? 12 : 5),
        action: SnackBarAction(label: 'View', onPressed: () => setState(() => _tab = 0)),
      ),
    );
  }

  /// Starts the whole "to start" list (one push-server request).
  Future<void> _startQueued() async {
    if (_starting || widget.controller.queue.isEmpty) return;
    setState(() => _starting = true);
    try {
      final started = await widget.controller.startQueued();
      if (!mounted) return;
      setState(() => _tab = 0);
      final n = started.length;
      final push = widget.controller.notifications.mode == NotificationMode.push;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Started ${n == 1 ? '1 timer' : '$n timers'}.${push ? ' Alerts scheduled in one request.' : ''}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  Future<void> _reviewQueue() async {
    final go = await showTimerQueueSheet(context, widget.controller);
    if (!mounted) return;
    if (go == true) {
      await _startQueued();
    } else if (go == false) {
      setState(() => _tab = 1); // "Add more"
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showMoved) {
      return MovedScreen(controller: widget.controller, bridge: widget.bridge, onContinue: _continueHere);
    }
    final queue = widget.controller.queue;
    final pages = [
      TimersScreen(controller: widget.controller, onBrowse: () => setState(() => _tab = 1)),
      CatalogScreen(
        items: widget.items,
        controller: widget.controller,
        onStarted: () => setState(() => _tab = 0),
        onStartQueued: _startQueued,
      ),
      EventsScreen(eventAlerts: _eventAlerts, push: widget.push, bridge: widget.bridge, timers: () => widget.controller.timers),
      SettingsScreen(controller: widget.controller, bridge: widget.bridge, push: widget.push),
    ];
    const destinations = [
      (Icons.timer_outlined, Icons.timer, 'Timers'),
      (Icons.menu_book_outlined, Icons.menu_book, 'Catalog'),
      (Icons.event_outlined, Icons.event, 'Events'),
      (Icons.settings_outlined, Icons.settings, 'Settings'),
    ];
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final info = widget.bridge.info;
    final body = Column(
      children: [
        if (_updateReady)
          MaterialBanner(
            backgroundColor: AppColors.surfaceHigh,
            leading: const Icon(Icons.system_update, color: AppColors.goldBright),
            content: const Text('A new version of the app is ready.'),
            actions: [TextButton(onPressed: widget.bridge.applyUpdate, child: const Text('Reload'))],
          ),
        if (info.showInstallHint && !_hintDismissed)
          InstallBanner(info: info, onDismiss: _dismissHint, onShowGuide: () => InstallGuideScreen.open(context, info)),
        Expanded(
          child: IndexedStack(index: _tab, children: pages),
        ),
        if (_tab == 0 || _tab == 1)
          ListenableBuilder(
            listenable: queue,
            builder: (context, _) => queue.isEmpty
                ? const SizedBox.shrink()
                : TimerQueueBar(queue: queue, busy: _starting, onReview: _reviewQueue, onStart: _startQueued),
          ),
      ],
    );

    return Scaffold(
      appBar: wide
          ? null
          : AppBar(
              title: Row(
                children: [
                  const _BrandEmblem(size: 30),
                  const SizedBox(width: 10),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'AR Farm Timer',
                        style: AppTypography.display(fontSize: 19, color: AppColors.goldBright),
                      ),
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  key: const Key('installGuide'),
                  tooltip: 'How to install',
                  icon: const Icon(Icons.install_mobile),
                  onPressed: () => InstallGuideScreen.open(context, info),
                ),
              ],
            ),
      floatingActionButton: !wide && _tab == 0
          ? ListenableBuilder(
              listenable: Listenable.merge([widget.controller, queue]),
              // Hidden while the list bar is shown (it would cover it).
              builder: (context, _) => widget.controller.timers.isEmpty || queue.isNotEmpty
                  ? const SizedBox.shrink()
                  : FloatingActionButton.extended(
                      onPressed: () => setState(() => _tab = 1),
                      icon: const Icon(Icons.add),
                      label: const Text('Plant'),
                    ),
            )
          : null,
      bottomNavigationBar: wide
          ? null
          : ListenableBuilder(
              listenable: widget.controller,
              builder: (context, _) {
                final readyCount = widget.controller.countWhere(TimerStatus.ready);
                return Container(
                  decoration: const BoxDecoration(
                    border: Border(top: BorderSide(color: AppColors.borderWood)),
                  ),
                  child: NavigationBar(
                    selectedIndex: _tab,
                    onDestinationSelected: (i) => setState(() => _tab = i),
                    destinations: [
                      for (var i = 0; i < destinations.length; i++)
                        NavigationDestination(
                          icon: i == 0 && readyCount > 0
                              ? Badge(
                                  backgroundColor: AppColors.ready,
                                  textColor: const Color(0xFF0E2116),
                                  label: Text('$readyCount'),
                                  child: Icon(destinations[i].$1),
                                )
                              : Icon(destinations[i].$1),
                          selectedIcon: i == 0 && readyCount > 0
                              ? Badge(
                                  backgroundColor: AppColors.ready,
                                  textColor: const Color(0xFF0E2116),
                                  label: Text('$readyCount'),
                                  child: Icon(destinations[i].$2),
                                )
                              : Icon(destinations[i].$2),
                          label: destinations[i].$3,
                        ),
                    ],
                  ),
                );
              },
            ),
      body: wide
          ? Row(
              children: [
                _DesktopSidebar(
                  selectedIndex: _tab,
                  controller: widget.controller,
                  push: widget.push,
                  eventAlerts: _eventAlerts,
                  onSelect: (i) => setState(() => _tab = i),
                  onInstallGuide: () => InstallGuideScreen.open(context, info),
                ),
                Expanded(child: body),
              ],
            )
          : body,
    );
  }
}

class _BrandEmblem extends StatelessWidget {
  const _BrandEmblem({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.goldBright, AppColors.gold],
        ),
        borderRadius: BorderRadius.circular(size * 0.28),
        boxShadow: [
          BoxShadow(color: AppColors.gold.withValues(alpha: 0.28), blurRadius: 12, offset: const Offset(0, 3)),
        ],
      ),
      child: Icon(Icons.eco, color: AppColors.background, size: size * 0.58),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    required this.selectedIndex,
    required this.controller,
    required this.push,
    required this.eventAlerts,
    required this.onSelect,
    required this.onInstallGuide,
  });

  final int selectedIndex;
  final TimerController controller;
  final PushAlertService? push;
  final EventAlertController eventAlerts;
  final ValueChanged<int> onSelect;
  final VoidCallback onInstallGuide;

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.timer_outlined, Icons.timer, 'Timers'),
      (Icons.menu_book_outlined, Icons.menu_book, 'Catalog'),
      (Icons.event_outlined, Icons.event, 'Events'),
      (Icons.settings_outlined, Icons.settings, 'Settings'),
    ];
    return Container(
      width: 248,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.borderWood)),
      ),
      child: SafeArea(
        right: false,
        child: ListenableBuilder(
          listenable: Listenable.merge([controller, eventAlerts, ?push]),
          builder: (context, _) {
            final readyCount = controller.countWhere(TimerStatus.ready);
            final alertsActive = push?.active ?? false;
            final eventsActive = eventAlerts.isActive;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Brand header
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
                  child: Row(
                    children: [
                      const _BrandEmblem(size: 38),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'AR Farm Timer',
                              style: AppTypography.display(fontSize: 17, color: AppColors.goldBright),
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 1),
                            const Text(
                              'ArcheRage Harvest HUD',
                              style: TextStyle(color: AppColors.textMuted, fontSize: 11.5),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                const SizedBox(height: 12),

                // Navigation items
                for (var i = 0; i < items.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                    child: _SidebarNavItem(
                      icon: selectedIndex == i ? items[i].$2 : items[i].$1,
                      label: items[i].$3,
                      selected: selectedIndex == i,
                      badgeText: i == 0 && readyCount > 0
                          ? '$readyCount ready'
                          : i == 2 && eventsActive
                          ? 'ON'
                          : null,
                      onTap: () => onSelect(i),
                    ),
                  ),

                const Spacer(),

                // Compact Alerts status card (no push-server URL ever shown)
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                  child: InkWell(
                    onTap: () => onSelect(3),
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.borderWood),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Expanded(
                                child: Text(
                                  'ALERTS',
                                  style: TextStyle(
                                    color: AppColors.textMuted,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: 1.1,
                                  ),
                                ),
                              ),
                              Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  color: alertsActive ? AppColors.ready : AppColors.goldDim,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                alertsActive ? 'ACTIVE' : 'IN-APP',
                                style: TextStyle(
                                  color: alertsActive ? AppColors.ready : AppColors.textSecondary,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            alertsActive
                                ? 'Push alerts on · Tap to manage'
                                : 'Manage wither warnings & alerts',
                            style: const TextStyle(color: AppColors.textSecondary, fontSize: 11.5),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Install guide button
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
                  child: OutlinedButton.icon(
                    key: const Key('installGuide'),
                    onPressed: onInstallGuide,
                    icon: const Icon(Icons.install_mobile, size: 17, color: AppColors.gold),
                    label: const Text('How to install'),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeText,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? badgeText;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: selected ? AppColors.surfaceHigh : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(11),
        side: BorderSide(color: selected ? AppColors.borderGold : Colors.transparent),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          child: Row(
            children: [
              Icon(icon, size: 20, color: selected ? AppColors.goldBright : AppColors.textMuted),
              const SizedBox(width: 11),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    color: selected ? AppColors.parchment : AppColors.textSecondary,
                    fontSize: 14,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ),
              if (badgeText != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.ready.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: AppColors.ready.withValues(alpha: 0.45)),
                  ),
                  child: Text(
                    badgeText!,
                    style: const TextStyle(color: AppColors.ready, fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
