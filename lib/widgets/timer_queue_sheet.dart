import 'package:flutter/material.dart';

import '../models/pending_timer.dart';
import '../services/timer_controller.dart';
import '../services/timer_math.dart';
import '../services/timer_queue.dart';
import '../theme/app_theme.dart';
import 'start_timer_sheet.dart';
import 'status_chip.dart';

/// Grow time of a list entry with all of its modifiers.
double pendingGrowMinutes(PendingTimer p) => TimerMath.effectiveGrowMinutes(
  p.item,
  preferredClimate: p.preferredClimate,
  watered: p.watered,
  farmhand: p.farmhand,
  overrideMinutes: p.overrideGrowMinutes,
);

/// "Ready in 1h 26m" if the list were started now.
String pendingReadyText(PendingTimer p) {
  final left = TimerMath.minutes(pendingGrowMinutes(p)) - p.plantedAgo;
  return left <= Duration.zero ? 'Ready now' : 'Ready in ${TimerMath.formatDuration(left)}';
}

/// Short tags for the options set on a list entry.
List<String> pendingTags(PendingTimer p) {
  final item = p.item;
  final overridden = (p.overrideGrowMinutes ?? 0) > 0;
  return [
    if (p.preferredClimate && item.hasClimateBonus && !overridden) 'climate',
    if (p.watered && item.wateredMultiplier != null && !overridden) 'watered',
    if (p.farmhand && (item.farmhandMultiplier ?? 1.0) != 1.0 && !overridden) 'farmhand',
    if (overridden) 'custom ${TimerMath.formatMinutes(p.overrideGrowMinutes!)}',
    if ((p.witherMinutes ?? 0) > 0) 'own wither time',
    if (p.plantedAgo > Duration.zero) 'planted ${TimerMath.formatMinutes(p.plantedAgo.inSeconds / 60)} ago',
  ];
}

/// Docked gilded bar shown under the Catalog / Timers tabs while the queue has entries.
class TimerQueueBar extends StatelessWidget {
  const TimerQueueBar({
    super.key,
    required this.queue,
    required this.onReview,
    required this.onStart,
    this.busy = false,
  });
  final TimerQueue queue;
  final VoidCallback onReview;
  final VoidCallback onStart;
  final bool busy;

  String _summarySubtitle() {
    final entries = queue.items;
    if (entries.isEmpty) return 'Tap to review or edit';
    final preview = entries
        .take(2)
        .map((e) => e.quantity > 1 ? '${e.item.name} ×${e.quantity}' : e.item.name)
        .join(' · ');
    final more = entries.length > 2 ? ' +${entries.length - 2} more' : '';
    return '$preview$more — tap to review';
  }

  @override
  Widget build(BuildContext context) {
    final n = queue.length;
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 540;
        return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(wide ? 20 : 12, 6, wide ? 20 : 12, wide ? 12 : 8),
        child: Material(
          key: const Key('queueBar'),
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.borderGold, width: 1.2),
          ),
          elevation: 6,
          shadowColor: const Color(0x99000000),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 9, 10, 9),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    key: const Key('reviewQueue'),
                    onTap: onReview,
                    borderRadius: BorderRadius.circular(10),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 2),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.gold.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.borderGold),
                            ),
                            child: const Icon(Icons.playlist_add_check, color: AppColors.goldBright, size: 20),
                          ),
                          const SizedBox(width: 11),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  n == 1 ? '1 timer in list' : '$n timers in list',
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                    color: AppColors.parchment,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  _summarySubtitle(),
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: AppColors.textSecondary,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                if (wide) ...[
                  const SizedBox(width: 8),
                  OutlinedButton(
                    onPressed: onReview,
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      minimumSize: const Size(0, 38),
                    ),
                    child: const Text('Review Queue'),
                  ),
                ],
                const SizedBox(width: 8),
                FilledButton.icon(
                  key: const Key('startQueuedBar'),
                  onPressed: busy ? null : onStart,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.gold,
                    foregroundColor: AppColors.background,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    minimumSize: const Size(0, 38),
                  ),
                  icon: const Icon(Icons.play_arrow, size: 19),
                  label: Text('Start $n'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
      },
    );
  }
}

/// The "to start" list: review, edit or remove entries, then start them
/// all with one tap. Returns true when the player tapped Start.
Future<bool?> showTimerQueueSheet(BuildContext context, TimerController controller) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      side: BorderSide(color: AppColors.borderWood),
    ),
    builder: (_) => TimerQueueSheet(controller: controller),
  );
}

class TimerQueueSheet extends StatelessWidget {
  const TimerQueueSheet({super.key, required this.controller});
  final TimerController controller;

  Future<void> _edit(BuildContext context, int index, PendingTimer p) =>
      showStartTimerSheet(context, p.item, controller, initial: p, editIndex: index);

  @override
  Widget build(BuildContext context) {
    final queue = controller.queue;
    return ListenableBuilder(
      listenable: queue,
      builder: (context, _) {
        final entries = queue.items;
        final n = entries.length;
        return SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.playlist_add_check, color: AppColors.goldBright),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Timers to start ($n)',
                          style: AppTypography.display(fontSize: 19, color: AppColors.parchment),
                        ),
                      ),
                      if (n > 0)
                        TextButton(
                          key: const Key('clearQueue'),
                          onPressed: () {
                            queue.clear();
                            Navigator.of(context).pop();
                          },
                          child: const Text('Clear all'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (n == 0)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('Your list is empty.'),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: n,
                        separatorBuilder: (_, _) => const Divider(height: 1, color: AppColors.borderWood),
                        itemBuilder: (ctx, i) => _QueueTile(
                          key: ValueKey('queued:$i'),
                          entry: entries[i],
                          onTap: () => _edit(ctx, i, entries[i]),
                          onRemove: () => queue.removeAt(i),
                        ),
                      ),
                    ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const Key('addMoreQueued'),
                          onPressed: () => Navigator.of(context).pop(false),
                          icon: const Icon(Icons.add),
                          label: const Text('Add more'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          key: const Key('startQueued'),
                          onPressed: n == 0 ? null : () => Navigator.of(context).pop(true),
                          icon: const Icon(Icons.play_arrow),
                          label: Text(n == 1 ? 'Start 1 timer' : 'Start $n timers'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _QueueTile extends StatelessWidget {
  const _QueueTile({super.key, required this.entry, required this.onTap, required this.onRemove});
  final PendingTimer entry;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final p = entry;
    final where = [?p.farm, ?p.zone].join(' · ');
    final tags = pendingTags(p);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: onTap,
      leading: Icon(categoryIcon(p.item.category), color: AppColors.goldBright),
      title: Text(p.quantity > 1 ? '${p.item.name} ×${p.quantity}' : p.item.name),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [if (where.isNotEmpty) where, pendingReadyText(p)].join(' • '),
            style: const TextStyle(color: AppColors.textSecondary),
          ),
          if (tags.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 6, runSpacing: 4, children: [for (final t in tags) TagChip(t, color: AppColors.tagClimate)]),
            ),
        ],
      ),
      trailing: IconButton(tooltip: 'Remove from list', icon: const Icon(Icons.close), onPressed: onRemove),
    );
  }
}
