import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/entries.dart';
import '../services/app_state.dart';
import '../theme.dart';
import 'log_session_screen.dart';

/// Gym, running and football in one list.
///
/// Football is one tap because that is all he asked for: he trained with the squad.
/// Gym and running earn their extra fields because there is something to track.
class TrainingScreen extends StatefulWidget {
  final AppState state;
  const TrainingScreen({super.key, required this.state});

  @override
  State<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends State<TrainingScreen> {
  AppState get state => widget.state;

  @override
  Widget build(BuildContext context) {
    final sessions = state.store.trainingSessions;
    final week = state.store
        .sessionsSince(DateTime.now().subtract(const Duration(days: 7)));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Training'),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_outlined),
            tooltip: 'Import from Garmin',
            onPressed: _importFile,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _weekSummary(week),
          const SizedBox(height: 20),
          if (sessions.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Column(
                children: [
                  Icon(Icons.fitness_center, size: 38, color: AppTheme.border),
                  SizedBox(height: 12),
                  Text('No sessions logged yet',
                      style: TextStyle(color: AppTheme.textDim)),
                ],
              ),
            )
          else
            ...sessions.take(60).map((s) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _sessionCard(s),
                )),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addSession,
        icon: const Icon(Icons.add),
        label: const Text('Log session'),
      ),
    );
  }

  Widget _weekSummary(List<TrainingSession> week) {
    final gym = week.where((s) => s.type == TrainingType.gym).length;
    final runs = week.where((s) => s.type == TrainingType.run);
    final football = week.where((s) => s.type == TrainingType.football).length;
    final km = runs.fold(0.0, (a, s) => a + (s.distanceKm ?? 0));
    final volume = week.fold(0.0, (a, s) => a + s.totalVolume);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('LAST 7 DAYS',
                style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 0.8,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textDim)),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _stat('$gym', 'gym'),
                _stat(km.toStringAsFixed(1), 'km run'),
                _stat('$football', 'football'),
                _stat(
                  volume >= 1000
                      ? '${(volume / 1000).toStringAsFixed(1)}t'
                      : volume.round().toString(),
                  'volume',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String value, String label) => Column(
        children: [
          Text(value,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textDim)),
        ],
      );

  Widget _sessionCard(TrainingSession s) {
    final (icon, color) = switch (s.type) {
      TrainingType.gym => (Icons.fitness_center, AppTheme.proteinColor),
      TrainingType.run => (Icons.directions_run, AppTheme.fibreColor),
      TrainingType.football => (Icons.sports_soccer, AppTheme.carbColor),
    };

    final detail = switch (s.type) {
      TrainingType.run => [
          if (s.distanceKm != null) '${s.distanceKm!.toStringAsFixed(2)} km',
          if (s.pacePerKm != null) '${s.pacePerKm}/km',
          if (s.avgHr != null) '${s.avgHr} bpm',
          if (s.vo2max != null) 'VO₂ ${s.vo2max!.toStringAsFixed(1)}',
        ].join('  ·  '),
      TrainingType.gym => s.exercises.isEmpty
          ? '${s.durationMin.round()} min'
          : '${s.exercises.length} exercises  ·  '
              '${s.totalVolume.round()} kg volume',
      TrainingType.football => '${s.durationMin.round()} min'
          '${s.rpe != null ? '  ·  RPE ${s.rpe}' : ''}',
    };

    return Card(
      child: ListTile(
        leading: Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(9),
          ),
          child: Icon(icon, size: 19, color: color),
        ),
        title: Text(
          DateFormat('EEE d MMM').format(s.date),
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          detail.isEmpty ? '${s.durationMin.round()} min' : detail,
          style: const TextStyle(fontSize: 12),
        ),
        trailing: s.exercises.any((e) => e.pr != null)
            ? const Icon(Icons.emoji_events, size: 18, color: AppTheme.carbColor)
            : null,
        onTap: () => _showSession(s),
      ),
    );
  }

  void _showSession(TrainingSession s) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surface,
      isScrollControlled: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.5,
        maxChildSize: 0.9,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              '${s.type.name} · ${DateFormat('EEE d MMM').format(s.date)}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 12),
            if (s.type == TrainingType.run) ..._runDetail(s),
            if (s.exercises.isNotEmpty)
              ...s.exercises.map((e) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(e.name,
                                style: const TextStyle(
                                    fontSize: 14, fontWeight: FontWeight.w600)),
                            if (e.pr != null) ...[
                              const SizedBox(width: 8),
                              const Icon(Icons.emoji_events,
                                  size: 15, color: AppTheme.carbColor),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          e.sets
                              .map((st) =>
                                  '${st.weightKg.toStringAsFixed(st.weightKg % 1 == 0 ? 0 : 1)}×${st.reps}')
                              .join('   '),
                          style: const TextStyle(
                              fontSize: 13, color: AppTheme.textDim),
                        ),
                      ],
                    ),
                  )),
            if (s.notes != null && s.notes!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(s.notes!, style: const TextStyle(fontSize: 13)),
            ],
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: () async {
                Navigator.pop(context);
                await state.store.deleteTraining(s.sessionId);
                if (mounted) setState(() {});
              },
              icon: const Icon(Icons.delete_outline, size: 18),
              label: const Text('Delete session'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _runDetail(TrainingSession s) => [
        Wrap(
          spacing: 20,
          runSpacing: 12,
          children: [
            if (s.distanceKm != null)
              _stat(s.distanceKm!.toStringAsFixed(2), 'km'),
            _stat('${s.durationMin.round()}', 'min'),
            if (s.pacePerKm != null) _stat(s.pacePerKm!, 'per km'),
            if (s.avgHr != null) _stat('${s.avgHr}', 'avg HR'),
            if (s.maxHr != null) _stat('${s.maxHr}', 'max HR'),
            if (s.vo2max != null)
              _stat(s.vo2max!.toStringAsFixed(1), 'VO₂max'),
            if (s.elevationGainM != null) _stat('${s.elevationGainM}', 'm climb'),
          ],
        ),
        const SizedBox(height: 16),
      ];

  Future<void> _addSession() async {
    final type = await showModalBottomSheet<TrainingType>(
      context: context,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.sports_soccer, color: AppTheme.carbColor),
              title: const Text('Football'),
              subtitle: const Text('Trained with the squad'),
              onTap: () => Navigator.pop(ctx, TrainingType.football),
            ),
            ListTile(
              leading:
                  const Icon(Icons.fitness_center, color: AppTheme.proteinColor),
              title: const Text('Gym'),
              subtitle: const Text('Sets, reps and weight'),
              onTap: () => Navigator.pop(ctx, TrainingType.gym),
            ),
            ListTile(
              leading:
                  const Icon(Icons.directions_run, color: AppTheme.fibreColor),
              title: const Text('Run'),
              subtitle: const Text('Type it in, or import from Garmin'),
              onTap: () => Navigator.pop(ctx, TrainingType.run),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (type == null) return;
    if (!mounted) return;

    final session = await Navigator.push<TrainingSession>(
      context,
      MaterialPageRoute(
        builder: (_) => LogSessionScreen(state: state, type: type),
      ),
    );
    if (session != null) {
      await state.addTraining(session);
      if (mounted) setState(() {});
    }
  }

  /// Send a Garmin export to the hub, which has the FIT and GPX libraries.
  Future<void> _importFile() async {
    // file_picker 12: pickFiles is static and returns the list directly.
    final picked = await FilePicker.pickFiles(
      dialogTitle: 'Choose a Garmin export',
      type: FileType.custom,
      allowedExtensions: ['fit', 'gpx', 'tcx'],
    );
    if (picked.isEmpty) return;
    final path = picked.first.path;
    if (path == null) return;

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Sending to the hub to parse...')),
    );

    try {
      final session = await state.importActivity(path);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(session == null
              ? 'Imported'
              : 'Imported ${session.distanceKm?.toStringAsFixed(2)} km'),
        ),
      );
      setState(() {});
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Import failed: $e')),
      );
    }
  }
}
