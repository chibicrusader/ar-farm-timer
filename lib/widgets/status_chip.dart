import 'package:flutter/material.dart';

import '../models/farm_timer.dart';
import '../theme/app_theme.dart';

/// Semantic pill badge for timer status (Ready / Growing / LOST).
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final TimerStatus status;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.forStatus(status);
    final text = switch (status) {
      TimerStatus.growing => 'Growing',
      TimerStatus.ready => 'Ready',
      TimerStatus.overdue => 'LOST',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Text(
        text,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.4),
      ),
    );
  }
}

/// Small tinted pill tag used on timer cards and catalog rows.
class TagChip extends StatelessWidget {
  const TagChip(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.goldDim;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.withValues(alpha: 0.42)),
      ),
      child: Text(
        text,
        style: TextStyle(color: c, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}
