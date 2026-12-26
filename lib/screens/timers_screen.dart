import 'package:flutter/material.dart';

import '../models/farm_timer.dart';
import '../services/timer_controller.dart';
import '../services/timer_math.dart';
import '../theme/app_theme.dart';
import '../widgets/timer_card.dart';

class TimersScreen extends StatelessWidget {
  const TimersScreen({super.key, required this.controller, required this.onBrowse});
  final TimerController controller;
  final VoidCallback onBrowse;

  Future<void> _confirmDelete(BuildContext context, FarmTimer t) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete timer?'),
        content: Text('Remove the timer for ${t.itemName}${t.label != null ? ' (${t.label})' : ''}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok == true) await controller.delete(t.id);
  }

  Future<void> _harvest(BuildContext context, FarmTimer t) async {
    final messenger = ScaffoldMessenger.of(context);
    if (TimerMath.status(t, controller.now) == TimerStatus.overdue) {
      await controller.delete(t.id);
      return;
    }
    final next = await controller.harvest(t.id);
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          next == null
              ? 'Harvested ${t.itemName}. Timer finished.'
              : 'Harvested ${t.itemName}. Harvest ${next.cycleLabel} ready in '
                    '${TimerMath.formatDuration(TimerMath.remaining(next, controller.now))}.',
        ),
      ),
    );
  }

  Future<void> _renameFarm(BuildContext context, String name) async {
    final to = await showDialog<String>(
      context: context,
      builder: (_) => _RenameDialog(name: name),
    );
    if (to != null && to.trim().isNotEmpty) await controller.renameFarm(name, to);
  }

  Future<void> _deleteFarm(BuildContext context, String name, int count) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete farm "$name"?'),
        content: Text(
          'Keep its $count timer(s) without a farm name, or delete the timers too. '
          'Deleting timers also cancels their alerts.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, 'keep'), child: const Text('Keep timers')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.overdue, foregroundColor: AppColors.parchment),
            onPressed: () => Navigator.pop(ctx, 'all'),
            child: Text('Delete $count timer(s)'),
          ),
        ],
      ),
    );
    if (choice == null) return;
    await controller.deleteFarm(name, deleteTimers: choice == 'all');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.farms]),
      builder: (context, _) {
        if (!controller.loaded) return const Center(child: CircularProgressIndicator());
        final timers = controller.timers;
        final now = controller.now;
        if (timers.isEmpty) {
          return Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(32),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderWood),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: AppColors.gold.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.borderGold),
                      ),
                      child: const Icon(Icons.agriculture, size: 36, color: AppColors.goldBright),
                    ),
                    const SizedBox(height: 16),
                    Text('No active timers', style: AppTypography.display(fontSize: 20)),
                    const SizedBox(height: 8),
                    const Text(
                      'Pick something you planted from the catalog to start tracking it.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.textSecondary, height: 1.4),
                    ),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      onPressed: onBrowse,
                      icon: const Icon(Icons.menu_book),
                      label: const Text('Browse catalog'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final ready = controller.countWhere(TimerStatus.ready);
        final overdue = controller.countWhere(TimerStatus.overdue);
        final farms = controller.farms;
        final grouped = farms.grouped;

        return LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final desktop = width >= 760;
            final padH = desktop ? 22.0 : 12.0;

            int columnsFor(int count) {
              if (width >= 1040) return count == 2 ? 2 : 3;
              if (width >= 660) return 2;
              return 1;
            }

            Widget buildGrid(List<FarmTimer> list, {required bool showLabel}) {
              final cols = columnsFor(list.length);
              if (cols == 1) {
                return Column(
                  children: [
                    for (var i = 0; i < list.length; i++) ...[
                      TimerCard(
                        key: ValueKey(list[i].id),
                        timer: list[i],
                        now: now,
                        showLabel: showLabel,
                        compact: true,
                        onHarvest: () => _harvest(context, list[i]),
                        onDelete: () => _confirmDelete(context, list[i]),
                      ),
                      if (i < list.length - 1) const SizedBox(height: 10),
                    ],
                  ],
                );
              }
              final rows = <Widget>[];
              for (var i = 0; i < list.length; i += cols) {
                final slice = list.sublist(i, (i + cols).clamp(0, list.length));
                rows.add(
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var j = 0; j < cols; j++) ...[
                        Expanded(
                          child: j < slice.length
                              ? TimerCard(
                                  key: ValueKey(slice[j].id),
                                  timer: slice[j],
                                  now: now,
                                  showLabel: showLabel,
                                  onHarvest: () => _harvest(context, slice[j]),
                                  onDelete: () => _confirmDelete(context, slice[j]),
                                )
                              : const SizedBox.shrink(),
                        ),
                        if (j < cols - 1) const SizedBox(width: 12),
                      ],
                    ],
                  ),
                );
                if (i + cols < list.length) rows.add(const SizedBox(height: 12));
              }
              return Column(children: rows);
            }

            return ListView(
              padding: EdgeInsets.fromLTRB(padH, desktop ? 20 : 12, padH, 92),
              children: [
                // Header row: Title + Summary Pills + Toggle + Browse CTA
                if (desktop)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Active Farm Timers', style: AppTypography.display(fontSize: 23)),
                            const SizedBox(height: 8),
                            _StatusSummaryStrip(
                              active: timers.length,
                              ready: ready,
                              overdue: overdue,
                              modeNote: controller.notifications.mode.description,
                              compact: false,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      _ViewModeToggle(grouped: grouped, onChanged: farms.setGrouped, compact: false),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: onBrowse,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Browse Catalog'),
                      ),
                    ],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: _StatusSummaryStrip(
                              active: timers.length,
                              ready: ready,
                              overdue: overdue,
                              modeNote: controller.notifications.mode.description,
                              compact: true,
                            ),
                          ),
                          const SizedBox(width: 8),
                          _ViewModeToggle(grouped: grouped, onChanged: farms.setGrouped, compact: true),
                        ],
                      ),
                    ],
                  ),

                SizedBox(height: desktop ? 18 : 10),

                if (!grouped)
                  buildGrid(timers, showLabel: true)
                else
                  for (final g in groupByFarm(timers)) ...[
                    _FarmHeader(
                      key: ValueKey('farmHeader:${g.name ?? ''}'),
                      name: g.name,
                      ready: g.timers.where((t) => TimerMath.status(t, now) != TimerStatus.growing).length,
                      total: g.timers.length,
                      collapsed: farms.isCollapsed(g.name ?? ''),
                      onToggle: () => farms.toggleCollapsed(g.name ?? ''),
                      onRename: g.name == null ? null : () => _renameFarm(context, g.name!),
                      onDelete: g.name == null ? null : () => _deleteFarm(context, g.name!, g.timers.length),
                    ),
                    if (!farms.isCollapsed(g.name ?? '')) ...[
                      SizedBox(height: desktop ? 8 : 4),
                      buildGrid(g.timers, showLabel: false),
                      SizedBox(height: desktop ? 16 : 8),
                    ],
                  ],
              ],
            );
          },
        );
      },
    );
  }
}

class _StatusSummaryStrip extends StatelessWidget {
  const _StatusSummaryStrip({
    required this.active,
    required this.ready,
    required this.overdue,
    required this.modeNote,
    required this.compact,
  });

  final int active;
  final int ready;
  final int overdue;
  final String modeNote;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _SummaryPill(label: '$active active', color: AppColors.textSecondary, bg: AppColors.surfaceHigh),
        if (ready > 0)
          _SummaryPill(
            label: compact ? '$ready ready' : '$ready ready to harvest',
            color: AppColors.ready,
            bg: AppColors.ready.withValues(alpha: 0.14),
            border: AppColors.ready.withValues(alpha: 0.45),
            dot: true,
          ),
        if (overdue > 0)
          _SummaryPill(
            label: '$overdue withered',
            color: AppColors.overdue,
            bg: AppColors.overdue.withValues(alpha: 0.14),
            border: AppColors.overdue.withValues(alpha: 0.45),
            dot: true,
          ),
        if (!compact)
          Text(modeNote, style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
      ],
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.color,
    required this.bg,
    this.border,
    this.dot = false,
  });

  final String label;
  final Color color;
  final Color bg;
  final Color? border;
  final bool dot;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border ?? AppColors.borderWood),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (dot) ...[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            label,
            style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

class _ViewModeToggle extends StatelessWidget {
  const _ViewModeToggle({required this.grouped, required this.onChanged, required this.compact});
  final bool grouped;
  final ValueChanged<bool> onChanged;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return SegmentedButton<bool>(
      key: const Key('viewToggle'),
      showSelectedIcon: false,
      style: const ButtonStyle(visualDensity: VisualDensity.compact),
      segments: [
        ButtonSegment(
          value: true,
          icon: compact ? const Icon(Icons.yard_outlined, size: 17) : null,
          label: compact ? null : const Text('By Farm'),
          tooltip: 'Group by farm',
        ),
        ButtonSegment(
          value: false,
          icon: compact ? const Icon(Icons.format_list_bulleted, size: 17) : null,
          label: compact ? null : const Text('All Timers'),
          tooltip: 'Soonest first',
        ),
      ],
      selected: {grouped},
      onSelectionChanged: (v) => onChanged(v.first),
    );
  }
}

/// Timers of one farm (name null = no farm), in soonest-first order.
class FarmGroup {
  FarmGroup(this.name, this.timers);
  final String? name;
  final List<FarmTimer> timers;
}

/// Groups soonest-first [timers] by farm. Groups are ordered by their
/// soonest timer; timers without a farm come last.
List<FarmGroup> groupByFarm(List<FarmTimer> timers) {
  final map = <String?, List<FarmTimer>>{};
  for (final t in timers) {
    map.putIfAbsent(t.label, () => []).add(t);
  }
  final groups = [for (final e in map.entries) FarmGroup(e.key, e.value)];
  groups.sort((a, b) {
    if ((a.name == null) != (b.name == null)) return a.name == null ? 1 : -1;
    return a.timers.first.readyAtUtc.compareTo(b.timers.first.readyAtUtc);
  });
  return groups;
}

class _FarmHeader extends StatelessWidget {
  const _FarmHeader({
    super.key,
    required this.name,
    required this.ready,
    required this.total,
    required this.collapsed,
    required this.onToggle,
    this.onRename,
    this.onDelete,
  });
  final String? name;
  final int ready;
  final int total;
  final bool collapsed;
  final VoidCallback onToggle;
  final VoidCallback? onRename;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 6, 0, 4),
        child: Row(
          children: [
            Icon(collapsed ? Icons.chevron_right : Icons.expand_more, color: AppColors.goldDim, size: 20),
            const SizedBox(width: 4),
            Icon(name == null ? Icons.help_outline : Icons.yard_outlined, size: 17, color: AppColors.gold),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                name ?? 'No farm',
                style: theme.textTheme.titleSmall?.copyWith(
                  color: AppColors.goldBright,
                  fontWeight: FontWeight.w700,
                  fontSize: 14.5,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Container(
              key: ValueKey('farmCount:${name ?? ''}'),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(
                color: ready > 0 ? AppColors.ready.withValues(alpha: 0.14) : AppColors.surfaceHigh,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: ready > 0 ? AppColors.ready.withValues(alpha: 0.5) : AppColors.borderWood),
              ),
              child: Text(
                '$ready/$total ready',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: ready > 0 ? AppColors.ready : AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: 11.5,
                ),
              ),
            ),
            if (onRename != null || onDelete != null)
              PopupMenuButton<String>(
                key: ValueKey('farmMenu:${name ?? ''}'),
                tooltip: 'Farm options',
                iconColor: AppColors.textMuted,
                onSelected: (v) => v == 'rename' ? onRename?.call() : onDelete?.call(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'rename', child: Text('Rename farm')),
                  PopupMenuItem(value: 'delete', child: Text('Delete farm')),
                ],
              )
            else
              const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.name});
  final String name;
  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _c = TextEditingController(text: widget.name);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename farm'),
    content: TextField(
      key: const Key('renameField'),
      controller: _c,
      autofocus: true,
      decoration: const InputDecoration(labelText: 'Farm / plot name'),
      onSubmitted: (v) => Navigator.pop(context, v),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      FilledButton(onPressed: () => Navigator.pop(context, _c.text), child: const Text('Rename')),
    ],
  );
}
