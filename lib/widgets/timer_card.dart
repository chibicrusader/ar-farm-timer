import 'package:flutter/material.dart';

import '../models/farm_item.dart';
import '../models/farm_timer.dart';
import '../services/timer_math.dart';
import '../theme/app_theme.dart';
import 'status_chip.dart';

String formatLocalTime(BuildContext context, DateTime utc) {
  final local = utc.toLocal();
  final now = DateTime.now();
  final time = TimeOfDay.fromDateTime(local).format(context);
  final sameDay = local.year == now.year && local.month == now.month && local.day == now.day;
  if (sameDay) return time;
  return '${local.month}/${local.day} $time';
}

class TimerCard extends StatelessWidget {
  const TimerCard({
    super.key,
    required this.timer,
    required this.now,
    required this.onHarvest,
    required this.onDelete,
    this.showLabel = true,
    this.compact = false,
  });

  /// Hidden in the grouped view, where the farm is the section header.
  final bool showLabel;
  final bool compact;

  final FarmTimer timer;
  final DateTime now;
  final VoidCallback onHarvest;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final t = timer;
    final status = TimerMath.status(t, now);
    final color = AppColors.forStatus(status);
    final remaining = TimerMath.remaining(t, now);
    final wither = TimerMath.untilWither(t, now);
    final theme = Theme.of(context);
    final category = FarmCategory.values.firstWhere((c) => c.name == t.category, orElse: () => FarmCategory.other);

    final mainText = switch (status) {
      TimerStatus.growing => TimerMath.formatDuration(remaining),
      TimerStatus.ready => 'READY',
      TimerStatus.overdue => 'LOST',
    };
    final subText = switch (status) {
      TimerStatus.growing => 'Ready at ${formatLocalTime(context, t.readyAtUtc)}',
      TimerStatus.ready => 'Ready for ${TimerMath.formatDuration(remaining)}',
      TimerStatus.overdue => 'Withered ${TimerMath.formatDuration(wither!)} ago',
    };

    String? witherLine;
    if (status == TimerStatus.overdue) {
      witherLine = 'Expired';
    } else if (t.witherAtUtc != null) {
      witherLine = status == TimerStatus.ready
          ? 'Withers in ${TimerMath.formatDuration(wither!)} (${formatLocalTime(context, t.witherAtUtc!)})'
          : 'Withers at ${formatLocalTime(context, t.witherAtUtc!)}';
    }

    final borderColor = switch (status) {
      TimerStatus.ready => AppColors.ready.withValues(alpha: 0.55),
      TimerStatus.overdue => AppColors.overdue.withValues(alpha: 0.58),
      TimerStatus.growing => AppColors.borderWood,
    };

    final topWash = switch (status) {
      TimerStatus.ready => AppColors.ready.withValues(alpha: 0.13),
      TimerStatus.overdue => AppColors.overdue.withValues(alpha: 0.13),
      TimerStatus.growing => null,
    };

    final pad = compact ? 10.0 : 13.0;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        gradient: topWash == null
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [topWash, AppColors.surface],
                stops: const [0.0, 0.52],
              ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: status == TimerStatus.growing ? 1.0 : 1.25),
        boxShadow: const [BoxShadow(color: Color(0x61000000), blurRadius: 20, offset: Offset(0, 8))],
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(pad, pad - 1, pad - 3, pad - 3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Top row: Icon + item name + status badge
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.surfaceHigh,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: color.withValues(alpha: 0.35)),
                  ),
                  child: Icon(categoryIcon(category), color: status == TimerStatus.ready ? AppColors.ready : AppColors.goldBright, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.quantity > 1 ? '${t.itemName}  ×${t.quantity}' : t.itemName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.parchment,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            category.label,
                            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textMuted, fontSize: 11.5),
                          ),
                          if (t.label != null && showLabel)
                            Text(
                              t.label!,
                              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.gold, fontSize: 11.5, fontWeight: FontWeight.w600),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusChip(status),
              ],
            ),

            // Modifier tags row (only when present)
            if (t.cycleLabel != null || t.preferredClimate || t.watered || t.farmhand || t.witherCustom || status == TimerStatus.overdue) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  if (t.cycleLabel != null) TagChip('Harvest ${t.cycleLabel}', color: AppColors.gold),
                  if (t.preferredClimate) const TagChip('climate', color: AppColors.tagClimate),
                  if (t.watered) const TagChip('watered', color: AppColors.tagClimate),
                  if (t.farmhand) const TagChip('farmhand', color: AppColors.goldDim),
                  if (t.witherCustom) const TagChip('own wither time', color: AppColors.overdue),
                  if (status == TimerStatus.overdue) const TagChip('withered', color: AppColors.overdue),
                ],
              ),
            ],

            const SizedBox(height: 7),

            // Countdown / status readout + timestamp
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  mainText,
                  style: TextStyle(
                    color: status == TimerStatus.growing ? AppColors.parchment : color,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: status == TimerStatus.growing ? 0.3 : 0.6,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    subText,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary, fontSize: 12),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 6),

            // 6px semantic progress bar
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: LinearProgressIndicator(
                value: TimerMath.progress(t, now),
                minHeight: 6,
                color: color,
                backgroundColor: AppColors.background,
              ),
            ),

            const SizedBox(height: 6),

            // Footer: wither info + action CTA + delete
            Row(
              children: [
                Expanded(
                  child: Text(
                    witherLine ?? 'Healthy',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: status == TimerStatus.overdue
                          ? AppColors.overdue
                          : status == TimerStatus.ready
                          ? AppColors.textSecondary
                          : AppColors.textMuted,
                      fontSize: 11.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (status == TimerStatus.ready)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: FilledButton(
                      onPressed: onHarvest,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.ready,
                        foregroundColor: const Color(0xFF0E2116),
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      child: Text(t.hasMoreCycles ? 'Harvest & regrow' : 'Harvest'),
                    ),
                  )
                else if (status == TimerStatus.overdue)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: OutlinedButton(
                      onPressed: onHarvest,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.overdue,
                        backgroundColor: AppColors.overdue.withValues(alpha: 0.12),
                        side: BorderSide(color: AppColors.overdue.withValues(alpha: 0.55)),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                      ),
                      child: const Text('Clear'),
                    ),
                  ),
                IconButton(
                  tooltip: 'Delete timer',
                  onPressed: onDelete,
                  visualDensity: VisualDensity.compact,
                  color: AppColors.textMuted,
                  icon: const Icon(Icons.delete_outline, size: 19),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
