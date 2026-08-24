import 'package:flutter/material.dart';

import '../models/entries.dart';
import '../services/app_state.dart';
import '../theme.dart';

/// Log a session by hand. One screen, three shapes.
///
/// Football deliberately needs nothing but a tap on Save — the defaults are already
/// right. Gym gets a set-by-set builder that remembers the last weight, because typing
/// the same number five times is how people stop logging.
class LogSessionScreen extends StatefulWidget {
  final AppState state;
  final TrainingType type;

  const LogSessionScreen({super.key, required this.state, required this.type});

  @override
  State<LogSessionScreen> createState() => _LogSessionScreenState();
}

class _LogSessionScreenState extends State<LogSessionScreen> {
  DateTime _date = DateTime.now();
  final _duration = TextEditingController();
  final _notes = TextEditingController();
  int? _rpe;

  // run
  final _distance = TextEditingController();
  final _avgHr = TextEditingController();
  final _maxHr = TextEditingController();
  final _vo2 = TextEditingController();

  // gym
  final List<Exercise> _exercises = [];

  @override
  void initState() {
    super.initState();
    // Sensible defaults so football really is one tap.
    _duration.text = switch (widget.type) {
      TrainingType.football => '90',
      TrainingType.gym => '60',
      TrainingType.run => '',
    };
  }

  @override
  void dispose() {
    for (final c in [_duration, _notes, _distance, _avgHr, _maxHr, _vo2]) {
      c.dispose();
    }
    super.dispose();
  }

  String get _title => switch (widget.type) {
        TrainingType.gym => 'Gym session',
        TrainingType.run => 'Run',
        TrainingType.football => 'Football',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _dateRow(),
          const SizedBox(height: 16),
          if (widget.type == TrainingType.run) ..._runFields(),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _duration,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                      labelText: 'Duration', suffixText: 'min'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: _rpeField()),
            ],
          ),
          if (widget.type == TrainingType.gym) ...[
            const SizedBox(height: 24),
            _exerciseList(),
          ],
          const SizedBox(height: 16),
          TextField(
            controller: _notes,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Notes',
              hintText: widget.type == TrainingType.football
                  ? 'Trained with the squad'
                  : null,
            ),
          ),
          const SizedBox(height: 28),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: const Text('Save session'),
          ),
        ],
      ),
    );
  }

  Widget _dateRow() => Row(
        children: [
          const Icon(Icons.calendar_today_outlined,
              size: 16, color: AppTheme.textDim),
          const SizedBox(width: 10),
          Text(
            '${_date.day}/${_date.month}/${_date.year}',
            style: const TextStyle(fontSize: 14),
          ),
          const Spacer(),
          TextButton(
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime(2020),
                lastDate: DateTime.now(),
              );
              if (picked != null) setState(() => _date = picked);
            },
            child: const Text('Change'),
          ),
        ],
      );

  List<Widget> _runFields() => [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _distance,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                    labelText: 'Distance', suffixText: 'km'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _vo2,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'VO₂max'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 12),
          child: Text(
            'VO₂max from the Garmin if it gave one. Left blank, the hub estimates it '
            'from your pace and heart rate.',
            style: TextStyle(fontSize: 11, color: AppTheme.textDim),
          ),
        ),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _avgHr,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                    labelText: 'Average HR', suffixText: 'bpm'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _maxHr,
                keyboardType: TextInputType.number,
                decoration:
                    const InputDecoration(labelText: 'Max HR', suffixText: 'bpm'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
      ];

  Widget _rpeField() => DropdownButtonFormField<int>(
        initialValue: _rpe,
        decoration: const InputDecoration(labelText: 'RPE'),
        items: [
          const DropdownMenuItem<int>(value: null, child: Text('—')),
          ...List.generate(
            10,
            (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}')),
          ),
        ],
        onChanged: (v) => setState(() => _rpe = v),
      );

  Widget _exerciseList() => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('EXERCISES',
              style: TextStyle(
                  fontSize: 11,
                  letterSpacing: 0.8,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textDim)),
          const SizedBox(height: 8),
          ..._exercises.asMap().entries.map((e) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(e.value.name,
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w600)),
                          ),
                          if (e.value.pr != null)
                            const Icon(Icons.emoji_events,
                                size: 16, color: AppTheme.carbColor),
                          IconButton(
                            icon: const Icon(Icons.close, size: 16),
                            visualDensity: VisualDensity.compact,
                            color: AppTheme.textDim,
                            onPressed: () =>
                                setState(() => _exercises.removeAt(e.key)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        e.value.sets
                            .map((s) =>
                                '${s.weightKg.toStringAsFixed(s.weightKg % 1 == 0 ? 0 : 1)}×${s.reps}')
                            .join('   '),
                        style: const TextStyle(
                            fontSize: 13, color: AppTheme.textDim),
                      ),
                    ],
                  ),
                ),
              )),
          OutlinedButton.icon(
            onPressed: _addExercise,
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add exercise'),
          ),
        ],
      );

  Future<void> _addExercise() async {
    final result = await showModalBottomSheet<Exercise>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      builder: (_) => _ExerciseSheet(state: widget.state),
    );
    if (result != null) setState(() => _exercises.add(result));
  }

  void _save() {
    final duration = double.tryParse(_duration.text) ?? 0;
    if (duration <= 0 && widget.type != TrainingType.gym) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('How long was it?')),
      );
      return;
    }

    final session = TrainingSession(
      date: _date,
      type: widget.type,
      durationMin: duration,
      rpe: _rpe,
      notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
      exercises: _exercises,
      distanceKm: double.tryParse(_distance.text.replaceAll(',', '.')),
      avgHr: int.tryParse(_avgHr.text),
      maxHr: int.tryParse(_maxHr.text),
      vo2max: double.tryParse(_vo2.text.replaceAll(',', '.')),
      pacePerKm: _pace(duration),
    );
    Navigator.pop(context, session);
  }

  /// Derived rather than typed: he knows how far and how long, not his pace per km.
  String? _pace(double durationMin) {
    final km = double.tryParse(_distance.text.replaceAll(',', '.'));
    if (km == null || km <= 0 || durationMin <= 0) return null;
    final secondsPerKm = (durationMin * 60) / km;
    final m = secondsPerKm ~/ 60;
    final s = (secondsPerKm % 60).round();
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

/// Build one exercise: pick the name, then tap out the sets.
class _ExerciseSheet extends StatefulWidget {
  final AppState state;
  const _ExerciseSheet({required this.state});

  @override
  State<_ExerciseSheet> createState() => _ExerciseSheetState();
}

class _ExerciseSheetState extends State<_ExerciseSheet> {
  final _name = TextEditingController();
  final _weight = TextEditingController();
  final _reps = TextEditingController();
  final List<ExerciseSet> _sets = [];

  @override
  void dispose() {
    _name.dispose();
    _weight.dispose();
    _reps.dispose();
    super.dispose();
  }

  void _addSet() {
    final w = double.tryParse(_weight.text.replaceAll(',', '.'));
    final r = int.tryParse(_reps.text);
    if (w == null || r == null || r <= 0) return;
    setState(() => _sets.add(ExerciseSet(weightKg: w, reps: r)));
    // Keep the weight, clear nothing else: the next set is usually the same weight.
    FocusScope.of(context).requestFocus(FocusNode());
  }

  @override
  Widget build(BuildContext context) {
    final known = widget.state.store.knownExercises;
    final best = _name.text.isEmpty ? 0.0 : widget.state.store.best1rmFor(_name.text);
    final current = _sets.isEmpty
        ? 0.0
        : _sets.map((s) => s.estimated1rm).reduce((a, b) => a > b ? a : b);
    final isPr = best > 0 && current > best;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Exercise',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 12),
          Autocomplete<String>(
            optionsBuilder: (v) => v.text.isEmpty
                ? known
                : known.where((e) =>
                    e.toLowerCase().contains(v.text.toLowerCase())),
            onSelected: (v) => setState(() => _name.text = v),
            fieldViewBuilder: (ctx, controller, focus, onSubmit) {
              controller.text = _name.text;
              return TextField(
                controller: controller,
                focusNode: focus,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                onChanged: (v) => setState(() => _name.text = v),
                decoration: const InputDecoration(
                    hintText: 'Bench press', isDense: true),
              );
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _weight,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Weight', suffixText: 'kg', isDense: true),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _reps,
                  keyboardType: TextInputType.number,
                  onSubmitted: (_) => _addSet(),
                  decoration: const InputDecoration(
                      labelText: 'Reps', isDense: true),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.filled(
                onPressed: _addSet,
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          if (_sets.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _sets
                  .asMap()
                  .entries
                  .map((e) => Chip(
                        label: Text(
                          '${e.value.weightKg.toStringAsFixed(e.value.weightKg % 1 == 0 ? 0 : 1)} × ${e.value.reps}',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                        onDeleted: () => setState(() => _sets.removeAt(e.key)),
                        deleteIconColor: AppTheme.textDim,
                        backgroundColor: AppTheme.surfaceHigh,
                        side: BorderSide.none,
                      ))
                  .toList(),
            ),
          ],
          if (isPr) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(Icons.emoji_events, size: 16, color: AppTheme.carbColor),
                const SizedBox(width: 8),
                Text(
                  'Personal record — est. 1RM ${current.toStringAsFixed(1)} kg, '
                  'up from ${best.toStringAsFixed(1)}',
                  style: const TextStyle(fontSize: 12, color: AppTheme.carbColor),
                ),
              ],
            ),
          ],
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _sets.isEmpty || _name.text.trim().isEmpty
                ? null
                : () => Navigator.pop(
                      context,
                      Exercise(
                        name: _name.text.trim(),
                        sets: _sets,
                        pr: isPr
                            ? 'est. 1RM ${current.toStringAsFixed(1)} kg'
                            : null,
                      ),
                    ),
            child: const Text('Add exercise'),
          ),
        ],
      ),
    );
  }
}
