import 'dart:io';

import 'package:flutter/material.dart';

import '../models/food_item.dart';
import '../models/meal.dart';
import '../services/app_state.dart';
import '../theme.dart';
import '../widgets/badges.dart';

/// Stage 03: the human review gate.
///
/// See stages/03_confirm/CONTEXT.md. The design constraint from that contract is that
/// confirming must take about ten seconds, or he stops doing it — and an unreviewed log
/// is worse than no log, because it looks trustworthy. So the screen opens on the
/// estimate with one button, and editing is entirely optional.
class ReviewScreen extends StatefulWidget {
  final AppState state;
  final Meal meal;

  const ReviewScreen({super.key, required this.state, required this.meal});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  late List<FoodItem> _items;
  late Map<String, String> _answers;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    // Work on a copy. meal.estimateOriginal must keep the pre-edit state.
    _items = List<FoodItem>.from(widget.meal.items ?? const []);
    _answers = Map<String, String>.from(widget.meal.answers);
  }

  Macros get _totals => Macros.sum(_items);

  bool get _isConfirmed => widget.meal.status == MealStatus.confirmed;

  @override
  Widget build(BuildContext context) {
    final meal = widget.meal;
    final totals = _totals;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isConfirmed ? 'Logged meal' : 'Review estimate'),
        actions: [
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _confirmDelete,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
        children: [
          if (meal.photoPaths.isNotEmpty) _photos(meal),
          const SizedBox(height: 16),
          _totalsCard(totals),
          const SizedBox(height: 16),
          if (meal.confidence != null) ...[
            Center(child: ConfidenceBadge(meal.confidence!, large: true)),
            const SizedBox(height: 16),
          ],
          _sectionLabel('What it thinks you ate'),
          const SizedBox(height: 8),
          ..._items.asMap().entries.map((e) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _ItemTile(
                  item: e.value,
                  onGramsChanged: (g) => setState(() {
                    _items[e.key] = _items[e.key].withGrams(g);
                  }),
                  onDelete: () => setState(() => _items.removeAt(e.key)),
                  readOnly: _isConfirmed,
                ),
              )),
          if (!_isConfirmed) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: _addItem,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add something it missed'),
            ),
          ],
          if (meal.assumptions.isNotEmpty) ...[
            const SizedBox(height: 20),
            _assumptions(meal),
          ],
          if (meal.questions.isNotEmpty && !_isConfirmed) ...[
            const SizedBox(height: 20),
            _questions(meal),
          ],
          if (meal.newProducts.isNotEmpty && !_isConfirmed) ...[
            const SizedBox(height: 20),
            _newProducts(meal),
          ],
          if (!totals.reconciles) ...[
            const SizedBox(height: 20),
            _reconciliationWarning(totals),
          ],
        ],
      ),
      bottomNavigationBar: _isConfirmed
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton.icon(
                  onPressed: _saving ? null : _confirm,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.check_rounded),
                  label: Text(
                      _saving ? 'Saving' : 'Confirm  ${totals.kcal.round()} kcal'),
                ),
              ),
            ),
    );
  }

  Widget _sectionLabel(String text) => Text(
        text.toUpperCase(),
        style: const TextStyle(
          fontSize: 11,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w700,
          color: AppTheme.textDim,
        ),
      );

  Widget _photos(Meal meal) => SizedBox(
        height: 180,
        child: ListView(
          scrollDirection: Axis.horizontal,
          children: meal.photoPaths
              .map((p) => Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.file(
                        File(p),
                        height: 180,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          width: 180,
                          color: AppTheme.surface,
                          child: const Icon(Icons.broken_image_outlined,
                              color: AppTheme.border),
                        ),
                      ),
                    ),
                  ))
              .toList(),
        ),
      );

  Widget _totalsCard(Macros t) => Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Column(
            children: [
              Text(
                '${t.kcal.round()}',
                style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w700, height: 1),
              ),
              const Text('kcal', style: TextStyle(fontSize: 12, color: AppTheme.textDim)),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _macro('protein', t.proteinG, AppTheme.proteinColor),
                  _macro('carbs', t.carbG, AppTheme.carbColor),
                  _macro('fat', t.fatG, AppTheme.fatColor),
                  _macro('fibre', t.fibreG, AppTheme.fibreColor),
                ],
              ),
              const Divider(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _small('sugar', '${t.sugarG.toStringAsFixed(1)} g'),
                  _small('sat fat', '${t.satFatG.toStringAsFixed(1)} g'),
                  _small('salt', '${t.saltG.toStringAsFixed(2)} g'),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _macro(String label, double value, Color color) => Column(
        children: [
          Text(
            value.toStringAsFixed(value < 10 ? 1 : 0),
            style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700, color: color),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textDim)),
        ],
      );

  Widget _small(String label, String value) => Column(
        children: [
          Text(value, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          Text(label, style: const TextStyle(fontSize: 10.5, color: AppTheme.textDim)),
        ],
      );

  Widget _assumptions(Meal meal) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.info_outline, size: 15, color: AppTheme.textDim),
                  const SizedBox(width: 6),
                  _sectionLabel('What it assumed'),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'If one of these is wrong, that is where the error is.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.textDim),
              ),
              const SizedBox(height: 10),
              ...meal.assumptions.map((a) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('· ', style: TextStyle(color: AppTheme.textDim)),
                        Expanded(
                          child: Text(a,
                              style: const TextStyle(fontSize: 13, height: 1.35)),
                        ),
                      ],
                    ),
                  )),
            ],
          ),
        ),
      );

  Widget _questions(Meal meal) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionLabel('It wants to know'),
              const SizedBox(height: 10),
              ...meal.questions.map((q) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(q, style: const TextStyle(fontSize: 13, height: 1.35)),
                        const SizedBox(height: 6),
                        TextField(
                          onChanged: (v) => _answers[q] = v,
                          decoration: const InputDecoration(
                            hintText: 'Answer (optional)',
                            isDense: true,
                          ),
                          style: const TextStyle(fontSize: 13),
                        ),
                      ],
                    ),
                  )),
              const Text(
                'Answers go back to the workspace and sharpen future estimates.',
                style: TextStyle(fontSize: 11, color: AppTheme.textDim),
              ),
            ],
          ),
        ),
      );

  Widget _newProducts(Meal meal) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _sectionLabel('Add to my foods?'),
              const SizedBox(height: 4),
              const Text(
                'Read off the label in your photo. Saved once, correct forever after.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.textDim),
              ),
              const SizedBox(height: 10),
              ...meal.newProducts.map((p) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      p.brand == null ? p.name : '${p.name} · ${p.brand}',
                      style: const TextStyle(fontSize: 13.5),
                    ),
                    subtitle: Text(
                      '${p.per100g['kcal'] ?? '?'} kcal / 100 g',
                      style: const TextStyle(fontSize: 11.5, color: AppTheme.textDim),
                    ),
                    trailing: const Icon(Icons.check_circle,
                        color: AppTheme.good, size: 20),
                  )),
              const Text(
                'These are added when you confirm.',
                style: TextStyle(fontSize: 11, color: AppTheme.textDim),
              ),
            ],
          ),
        ),
      );

  /// Surfaces the same check stage 02 runs: 4P + 4C + 9F should land near the kcal.
  /// A gap means one of the numbers is wrong, and it is worth seeing before confirming.
  Widget _reconciliationWarning(Macros t) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: AppTheme.bad.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppTheme.bad.withValues(alpha: 0.35)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(Icons.warning_amber_rounded, size: 17, color: AppTheme.bad),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'The macros imply ${t.impliedKcal.round()} kcal but the total says '
                '${t.kcal.round()}. One of these numbers is off — worth a look before '
                'you confirm.',
                style: const TextStyle(fontSize: 12.5, height: 1.35),
              ),
            ),
          ],
        ),
      );

  Future<void> _addItem() async {
    final result = await showModalBottomSheet<FoodItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      builder: (_) => _AddItemSheet(state: widget.state),
    );
    if (result != null) setState(() => _items.add(result));
  }

  Future<void> _confirm() async {
    setState(() => _saving = true);
    widget.meal.answers = _answers;
    await widget.state.confirmMeal(widget.meal, editedItems: _items);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('Delete this meal?'),
        content: const Text('It will be removed from the phone and the hub.'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: AppTheme.bad)),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.state.deleteMeal(widget.meal);
      if (mounted) Navigator.pop(context);
    }
  }
}

/// One food line. Grams is the only number he edits; the macros follow.
class _ItemTile extends StatelessWidget {
  final FoodItem item;
  final ValueChanged<double> onGramsChanged;
  final VoidCallback onDelete;
  final bool readOnly;

  const _ItemTile({
    required this.item,
    required this.onGramsChanged,
    required this.onDelete,
    this.readOnly = false,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(item.name,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                ),
                SourceBadge(item.source),
                if (!readOnly)
                  IconButton(
                    icon: const Icon(Icons.close, size: 16),
                    visualDensity: VisualDensity.compact,
                    color: AppTheme.textDim,
                    onPressed: onDelete,
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                if (readOnly)
                  Text('${item.grams.round()} g',
                      style: const TextStyle(fontSize: 13))
                else
                  _GramsField(grams: item.grams, onChanged: onGramsChanged),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    '${item.kcal.round()} kcal   '
                    'P ${item.proteinG.toStringAsFixed(1)}  '
                    'C ${item.carbG.toStringAsFixed(1)}  '
                    'F ${item.fatG.toStringAsFixed(1)}',
                    style: const TextStyle(fontSize: 12.5, color: AppTheme.textDim),
                  ),
                ),
              ],
            ),
            if (item.note != null) ...[
              const SizedBox(height: 6),
              Text(
                item.note!,
                style: const TextStyle(
                    fontSize: 11.5, color: AppTheme.textDim, height: 1.3),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Editing grams rescales the macros live, so the totals move as he types.
class _GramsField extends StatefulWidget {
  final double grams;
  final ValueChanged<double> onChanged;

  const _GramsField({required this.grams, required this.onChanged});

  @override
  State<_GramsField> createState() => _GramsFieldState();
}

class _GramsFieldState extends State<_GramsField> {
  late final TextEditingController _c =
      TextEditingController(text: widget.grams.round().toString());

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 92,
        child: TextField(
          controller: _c,
          keyboardType: TextInputType.number,
          style: const TextStyle(fontSize: 13),
          decoration: const InputDecoration(
            isDense: true,
            suffixText: 'g',
            contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
          onChanged: (v) {
            final g = double.tryParse(v);
            if (g != null && g > 0) widget.onChanged(g);
          },
        ),
      );
}

/// Add a food the estimate missed, from the library or by hand.
class _AddItemSheet extends StatefulWidget {
  final AppState state;
  const _AddItemSheet({required this.state});

  @override
  State<_AddItemSheet> createState() => _AddItemSheetState();
}

class _AddItemSheetState extends State<_AddItemSheet> {
  final _search = TextEditingController();
  final _grams = TextEditingController(text: '100');

  @override
  void dispose() {
    _search.dispose();
    _grams.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final results = widget.state.store.searchProducts(_search.text);
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Add from my foods',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _search,
                  autofocus: true,
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(hintText: 'Search', isDense: true),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 84,
                child: TextField(
                  controller: _grams,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(suffixText: 'g', isDense: true),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (results.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Text(
                'Nothing in your food library matches.\n'
                'Photograph the label and it will be added when the pipeline runs.',
                style: TextStyle(fontSize: 12.5, color: AppTheme.textDim, height: 1.4),
              ),
            )
          else
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView(
                shrinkWrap: true,
                children: results
                    .map((p) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          title: Text(p['name'] as String? ?? '',
                              style: const TextStyle(fontSize: 13.5)),
                          subtitle: Text(
                            '${(p['per_100g'] as Map?)?['kcal'] ?? '?'} kcal / 100 g'
                            '${p['brand'] != null ? ' · ${p['brand']}' : ''}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          onTap: () => Navigator.pop(context, _build(p)),
                        ))
                    .toList(),
              ),
            ),
        ],
      ),
    );
  }

  FoodItem _build(Map<String, dynamic> product) {
    final grams = double.tryParse(_grams.text) ?? 100;
    final per100 = (product['per_100g'] as Map?)?.cast<String, dynamic>() ?? {};
    double scale(String key) =>
        ((per100[key] as num?)?.toDouble() ?? 0) * grams / 100.0;

    return FoodItem(
      name: product['name'] as String? ?? 'Food',
      source: FoodSource.library,
      libraryRef: product['_path'] as String?,
      grams: grams,
      kcal: scale('kcal'),
      proteinG: scale('protein_g'),
      carbG: scale('carb_g'),
      fatG: scale('fat_g'),
      fibreG: scale('fibre_g'),
      sugarG: scale('sugar_g'),
      satFatG: scale('sat_fat_g'),
      saltG: scale('salt_g'),
      confidence: Confidence.high,
      note: 'Added by you from the food library.',
    );
  }
}
