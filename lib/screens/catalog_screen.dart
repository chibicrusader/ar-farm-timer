import 'package:flutter/material.dart';

import '../models/farm_item.dart';
import '../services/catalog_service.dart';
import '../services/timer_controller.dart';
import '../services/timer_math.dart';
import '../theme/app_theme.dart';
import '../widgets/catalog_text.dart';
import '../widgets/start_timer_sheet.dart';
import '../widgets/status_chip.dart';

class CatalogScreen extends StatefulWidget {
  const CatalogScreen({super.key, required this.items, required this.controller, this.onStarted, this.onStartQueued});
  final List<FarmItem> items;
  final TimerController controller;
  final VoidCallback? onStarted;

  /// "Add and start all" in the start sheet: start the whole list.
  final VoidCallback? onStartQueued;

  @override
  State<CatalogScreen> createState() => _CatalogScreenState();
}

class _CatalogScreenState extends State<CatalogScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _pick(FarmItem item) async {
    final result = await showStartTimerSheet(context, item, widget.controller);
    switch (result) {
      case StartSheetResult.started:
        widget.onStarted?.call();
      case StartSheetResult.startAll:
        widget.onStartQueued?.call();
      case StartSheetResult.queued || null:
        break; // stay here to pick the next item
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = CatalogService.search(widget.items, _query);
    final groups = CatalogService.group(filtered);
    final hasExample = widget.items.any((i) => i.isExampleData);
    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 760;
        final padH = desktop ? 22.0 : 12.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(padH, desktop ? 20 : 10, padH, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (desktop) ...[
                    Text('Farm Catalog', style: AppTypography.display(fontSize: 23)),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      hintText: 'Search crops, trees, livestock…',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () => setState(() {
                                _search.clear();
                                _query = '';
                              }),
                            ),
                    ),
                  ),
                ],
              ),
            ),
            if (hasExample)
              Padding(
                padding: EdgeInsets.symmetric(horizontal: padH + 4, vertical: 4),
                child: const Text(
                  '⚠ Showing EXAMPLE DATA — real ArcheRage item data not bundled yet.',
                  style: TextStyle(color: AppColors.overdue, fontSize: 12),
                ),
              ),
            Expanded(
              child: groups.isEmpty
                  ? const Center(child: Text('No items match your search.'))
                  : ListView(
                      padding: EdgeInsets.fromLTRB(padH, 4, padH, 32),
                      children: [
                        for (final entry in groups.entries) ...[
                          _SectionHeader(category: entry.key, count: entry.value.length),
                          if (desktop)
                            _CatalogGrid(items: entry.value, onPick: _pick)
                          else
                            for (final item in entry.value)
                              Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _ItemTile(item: item, onTap: () => _pick(item)),
                              ),
                        ],
                      ],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _CatalogGrid extends StatelessWidget {
  const _CatalogGrid({required this.items, required this.onPick});
  final List<FarmItem> items;
  final ValueChanged<FarmItem> onPick;

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    for (var i = 0; i < items.length; i += 2) {
      rows.add(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: _ItemTile(item: items[i], onTap: () => onPick(items[i]))),
            const SizedBox(width: 10),
            Expanded(
              child: i + 1 < items.length
                  ? _ItemTile(item: items[i + 1], onTap: () => onPick(items[i + 1]))
                  : const SizedBox.shrink(),
            ),
          ],
        ),
      );
      if (i + 2 < items.length) rows.add(const SizedBox(height: 10));
    }
    return Column(children: rows);
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.category, required this.count});
  final FarmCategory category;
  final int count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 16, 2, 10),
    child: Row(
      children: [
        Icon(categoryIcon(category), color: AppColors.goldBright, size: 18),
        const SizedBox(width: 8),
        Text(
          category.label.toUpperCase(),
          style: const TextStyle(color: AppColors.goldBright, letterSpacing: 1.4, fontWeight: FontWeight.w700, fontSize: 12.5),
        ),
        const SizedBox(width: 8),
        Text('$count', style: const TextStyle(color: AppColors.textMuted, fontSize: 12)),
        const SizedBox(width: 10),
        const Expanded(child: Divider(color: AppColors.borderWood)),
      ],
    ),
  );
}

class _ItemTile extends StatelessWidget {
  const _ItemTile({required this.item, required this.onTap});
  final FarmItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final details = <String>[
      TimerMath.formatMinutes(item.growTimeMinutes),
      if (item.isRepeating) harvestText(item),
      if (item.witherOrDeathMinutes != null) 'withers +${TimerMath.formatMinutes(item.witherOrDeathMinutes!)}',
    ];
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: AppColors.borderWood),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.name,
                      style: const TextStyle(color: AppColors.parchment, fontWeight: FontWeight.w600, fontSize: 14.5),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      details.join(' • '),
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12.5),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          TagChip(
                            item.subcategory == null ? item.categoryLabel : '${item.categoryLabel} · ${item.subcategory}',
                            color: AppColors.textSecondary,
                          ),
                          if (item.climate != null && item.climate!.toLowerCase() != 'any')
                            TagChip(item.climate!, color: AppColors.tagClimate),
                          if (item.isExampleData) const TagChip('example', color: AppColors.overdue),
                          if (item.archerageConfirmed == false && !item.isExampleData)
                            const TagChip('unverified on ArcheRage', color: AppColors.growing),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppColors.gold.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(9),
                  border: Border.all(color: AppColors.borderGold),
                ),
                child: const Icon(Icons.add_alarm, color: AppColors.goldBright, size: 19),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
