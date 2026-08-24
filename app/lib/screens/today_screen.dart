import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/food_item.dart';
import '../models/meal.dart';
import '../services/app_state.dart';
import '../theme.dart';
import '../widgets/badges.dart';
import '../widgets/macro_ring.dart';
import 'capture_screen.dart';
import 'review_screen.dart';

/// The screen he opens most. Answers one question at a glance: where am I today?
class TodayScreen extends StatefulWidget {
  final AppState state;
  const TodayScreen({super.key, required this.state});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  DateTime _day = DateTime.now();

  AppState get state => widget.state;

  bool get _isToday {
    final now = DateTime.now();
    return _day.year == now.year && _day.month == now.month && _day.day == now.day;
  }

  @override
  Widget build(BuildContext context) {
    final meals = state.store.mealsOn(_day);
    final totals = state.store.totalsFor(_day);
    final targets = state.settings.targets;
    final needsReview = meals.where((m) => m.status == MealStatus.estimated).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isToday ? 'Today' : DateFormat('EEE d MMM').format(_day)),
        actions: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () => setState(
                () => _day = _day.subtract(const Duration(days: 1))),
          ),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: _isToday
                ? null
                : () => setState(() => _day = _day.add(const Duration(days: 1))),
          ),
          IconButton(
            icon: state.syncing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(
                    state.hubOnline ? Icons.cloud_done_outlined : Icons.cloud_off_rounded,
                    color: state.hubOnline ? AppTheme.good : AppTheme.textDim,
                  ),
            onPressed: state.syncing ? null : () => state.sync(),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => state.sync(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          children: [
            OfflineBanner(pending: state.pendingCount),
            if (needsReview.isNotEmpty) _reviewPrompt(needsReview),
            _ringRow(totals, targets),
            const SizedBox(height: 20),
            _secondaryRow(totals, targets),
            const SizedBox(height: 24),
            if (meals.isEmpty)
              _empty()
            else
              ...meals.map((m) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _MealCard(
                      meal: m,
                      onTap: () => _openMeal(m),
                    ),
                  )),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _capture,
        icon: const Icon(Icons.photo_camera_rounded),
        label: const Text('Add meal'),
      ),
    );
  }

  Widget _reviewPrompt(List<Meal> pending) => Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Material(
          color: AppTheme.accent.withValues(alpha: 0.12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: AppTheme.accent.withValues(alpha: 0.35)),
          ),
          clipBehavior: Clip.antiAlias,
          child: ListTile(
            leading: const Icon(Icons.rate_review_outlined, color: AppTheme.accent),
            title: Text(
              pending.length == 1
                  ? '1 estimate ready to review'
                  : '${pending.length} estimates ready to review',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
            ),
            subtitle: const Text('Nothing counts until you confirm it',
                style: TextStyle(fontSize: 12, color: AppTheme.textDim)),
            trailing: const Icon(Icons.chevron_right, color: AppTheme.accent),
            onTap: () => _openMeal(pending.first),
          ),
        ),
      );

  Widget _ringRow(Macros t, Map<String, double> targets) => Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          MacroRing(
            label: 'kcal',
            value: t.kcal,
            target: targets['kcal'] ?? 0,
            unit: '',
            color: AppTheme.kcalColor,
            size: 92,
          ),
          MacroRing(
            label: 'protein',
            value: t.proteinG,
            target: targets['protein_g'] ?? 0,
            color: AppTheme.proteinColor,
          ),
          MacroRing(
            label: 'carbs',
            value: t.carbG,
            target: targets['carb_g'] ?? 0,
            color: AppTheme.carbColor,
          ),
          MacroRing(
            label: 'fat',
            value: t.fatG,
            target: targets['fat_g'] ?? 0,
            color: AppTheme.fatColor,
          ),
        ],
      );

  Widget _secondaryRow(Macros t, Map<String, double> targets) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _stat('fibre', t.fibreG, targets['fibre_g'], 'g'),
              _stat('sugar', t.sugarG, targets['sugar_g'], 'g'),
              _stat('sat fat', t.satFatG, null, 'g'),
              _stat('salt', t.saltG, targets['salt_g'], 'g', decimals: 1),
            ],
          ),
        ),
      );

  Widget _stat(String label, double value, double? target, String unit,
      {int decimals = 0}) {
    // Fibre wants a floor (more is better); sugar and salt want a ceiling.
    final over = target != null && target > 0 && value > target && label != 'fibre';
    final under = target != null && target > 0 && value < target && label == 'fibre';
    return Column(
      children: [
        Text(
          value.toStringAsFixed(decimals),
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: over ? AppTheme.bad : (under ? AppTheme.warn : AppTheme.text),
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textDim)),
        if (target != null && target > 0)
          Text('${label == 'fibre' ? 'min' : 'max'} ${target.toStringAsFixed(decimals)}',
              style: const TextStyle(fontSize: 9.5, color: AppTheme.textDim)),
      ],
    );
  }

  Widget _empty() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 48),
        child: Column(
          children: [
            const Icon(Icons.restaurant_outlined, size: 40, color: AppTheme.border),
            const SizedBox(height: 12),
            Text(
              _isToday ? 'Nothing logged yet today' : 'Nothing logged this day',
              style: const TextStyle(color: AppTheme.textDim),
            ),
          ],
        ),
      );

  Future<void> _capture() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => CaptureScreen(state: state)),
    );
    if (mounted) setState(() {});
  }

  Future<void> _openMeal(Meal meal) async {
    if (!meal.hasEstimate) {
      _showPendingSheet(meal);
      return;
    }
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ReviewScreen(state: state, meal: meal)),
    );
    if (mounted) setState(() {});
  }

  void _showPendingSheet(Meal meal) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusBadge(meal.status),
            const SizedBox(height: 12),
            Text(
              meal.description.isEmpty ? 'No description' : meal.description,
              style: const TextStyle(fontSize: 15),
            ),
            const SizedBox(height: 12),
            Text(
              meal.status == MealStatus.pendingUpload
                  ? 'Waiting to reach the hub. It will send itself when you are home.'
                  : 'The hub has it. The estimate appears once the laptop runs the pipeline.',
              style: const TextStyle(fontSize: 13, color: AppTheme.textDim),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await state.deleteMeal(meal);
                      if (mounted) setState(() {});
                    },
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: const Text('Delete'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: () {
                      Navigator.pop(ctx);
                      state.sync();
                    },
                    child: const Text('Sync now'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MealCard extends StatelessWidget {
  final Meal meal;
  final VoidCallback onTap;

  const _MealCard({required this.meal, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final totals = meal.totals;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              if (meal.photoPaths.isNotEmpty)
                ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: Image.file(
                    File(meal.photoPaths.first),
                    width: 54,
                    height: 54,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _placeholder(),
                  ),
                )
              else
                _placeholder(),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          DateFormat('HH:mm').format(meal.capturedAt),
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.textDim),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          meal.slot.name,
                          style: const TextStyle(
                              fontSize: 12, color: AppTheme.textDim),
                        ),
                        const Spacer(),
                        StatusBadge(meal.status),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      meal.hasEstimate
                          ? meal.items!.map((i) => i.name).join(', ')
                          : (meal.description.isEmpty
                              ? 'No description'
                              : meal.description),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                    if (meal.hasEstimate) ...[
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Text(
                            '${totals.kcal.round()} kcal',
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'P ${totals.proteinG.round()}  '
                            'C ${totals.carbG.round()}  '
                            'F ${totals.fatG.round()}',
                            style: const TextStyle(
                                fontSize: 11.5, color: AppTheme.textDim),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholder() => Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          color: AppTheme.surfaceHigh,
          borderRadius: BorderRadius.circular(9),
        ),
        child: const Icon(Icons.restaurant, size: 22, color: AppTheme.border),
      );
}
