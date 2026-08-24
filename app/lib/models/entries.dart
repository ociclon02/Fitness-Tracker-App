// Body and training records. Both go straight to the hub and into the log — no AI
// stage, no review gate, because there is nothing to estimate.

/// A weigh-in.
class BodyEntry {
  final String entryId;
  final DateTime date;
  final double weightKg;
  final double? bodyFatPct;
  final Map<String, double> measurements;
  final String? note;

  BodyEntry({
    String? entryId,
    required this.date,
    required this.weightKg,
    this.bodyFatPct,
    Map<String, double>? measurements,
    this.note,
  })  : entryId = entryId ?? 'b-${_dateOnly(date)}',
        measurements = measurements ?? {};

  static String _dateOnly(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  factory BodyEntry.fromJson(Map<String, dynamic> j) => BodyEntry(
        entryId: j['entry_id'] as String?,
        date: DateTime.parse(j['date'] as String),
        weightKg: (j['weight_kg'] as num).toDouble(),
        bodyFatPct: (j['body_fat_pct'] as num?)?.toDouble(),
        measurements: (j['measurements'] as Map?)
            ?.map((k, v) => MapEntry(k as String, (v as num).toDouble())),
        note: j['note'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'entry_id': entryId,
        'date': _dateOnly(date),
        'weight_kg': weightKg,
        if (bodyFatPct != null) 'body_fat_pct': bodyFatPct,
        if (measurements.isNotEmpty) 'measurements': measurements,
        if (note != null && note!.isNotEmpty) 'note': note,
      };
}

/// One set of one exercise.
class ExerciseSet {
  final double weightKg;
  final int reps;
  final int? rpe;

  const ExerciseSet({required this.weightKg, required this.reps, this.rpe});

  factory ExerciseSet.fromJson(Map<String, dynamic> j) => ExerciseSet(
        weightKg: (j['weight_kg'] as num?)?.toDouble() ?? 0,
        reps: (j['reps'] as num?)?.toInt() ?? 0,
        rpe: (j['rpe'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'weight_kg': weightKg,
        'reps': reps,
        if (rpe != null) 'rpe': rpe,
      };

  double get volume => weightKg * reps;

  /// Epley one-rep max. Used to spot a PR when the weight went up but the reps went
  /// down, which a raw weight comparison would miss.
  double get estimated1rm => reps <= 0 ? 0 : weightKg * (1 + reps / 30.0);
}

class Exercise {
  final String name;
  final List<ExerciseSet> sets;
  final String? pr;

  const Exercise({required this.name, required this.sets, this.pr});

  factory Exercise.fromJson(Map<String, dynamic> j) => Exercise(
        name: j['name'] as String? ?? '',
        sets: (j['sets'] as List?)
                ?.map((e) => ExerciseSet.fromJson((e as Map).cast<String, dynamic>()))
                .toList() ??
            [],
        pr: j['pr'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'sets': sets.map((s) => s.toJson()).toList(),
        if (pr != null) 'pr': pr,
      };

  double get volume => sets.fold(0.0, (a, s) => a + s.volume);
  double get best1rm =>
      sets.isEmpty ? 0 : sets.map((s) => s.estimated1rm).reduce((a, b) => a > b ? a : b);
}

enum TrainingType { gym, run, football }

/// A training session. One class for all three types, because they share a date, a
/// duration and an RPE, and only differ in what else they carry.
class TrainingSession {
  final String sessionId;
  final DateTime date;
  final TrainingType type;
  final double durationMin;
  final int? rpe;
  final String? notes;

  // gym
  final List<Exercise> exercises;

  // run
  final double? distanceKm;
  final String? pacePerKm;
  final int? avgHr;
  final int? maxHr;
  final double? vo2max;
  final int? elevationGainM;

  TrainingSession({
    String? sessionId,
    required this.date,
    required this.type,
    required this.durationMin,
    this.rpe,
    this.notes,
    List<Exercise>? exercises,
    this.distanceKm,
    this.pacePerKm,
    this.avgHr,
    this.maxHr,
    this.vo2max,
    this.elevationGainM,
  })  : sessionId = sessionId ??
            't-${date.millisecondsSinceEpoch.toRadixString(36)}',
        exercises = exercises ?? [];

  factory TrainingSession.fromJson(Map<String, dynamic> j) => TrainingSession(
        sessionId: j['session_id'] as String?,
        date: DateTime.parse(j['date'] as String),
        type: TrainingType.values.firstWhere(
          (t) => t.name == j['type'],
          orElse: () => TrainingType.gym,
        ),
        durationMin: (j['duration_min'] as num?)?.toDouble() ?? 0,
        rpe: (j['rpe'] as num?)?.toInt(),
        notes: j['notes'] as String?,
        exercises: (j['exercises'] as List?)
            ?.map((e) => Exercise.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        distanceKm: (j['distance_km'] as num?)?.toDouble(),
        pacePerKm: j['pace_per_km'] as String?,
        avgHr: (j['avg_hr'] as num?)?.toInt(),
        maxHr: (j['max_hr'] as num?)?.toInt(),
        vo2max: j['vo2max_estimated'] is Map
            ? ((j['vo2max_estimated'] as Map)['value'] as num?)?.toDouble()
            : (j['vo2max'] as num?)?.toDouble(),
        elevationGainM: (j['elevation_gain_m'] as num?)?.toInt(),
      );

  Map<String, dynamic> toJson() => {
        'session_id': sessionId,
        'date': BodyEntry._dateOnly(date),
        'type': type.name,
        'duration_min': durationMin,
        if (rpe != null) 'rpe': rpe,
        if (notes != null && notes!.isNotEmpty) 'notes': notes,
        if (exercises.isNotEmpty)
          'exercises': exercises.map((e) => e.toJson()).toList(),
        if (distanceKm != null) 'distance_km': distanceKm,
        if (pacePerKm != null) 'pace_per_km': pacePerKm,
        if (avgHr != null) 'avg_hr': avgHr,
        if (maxHr != null) 'max_hr': maxHr,
        if (vo2max != null) 'vo2max': vo2max,
        if (elevationGainM != null) 'elevation_gain_m': elevationGainM,
      };

  double get totalVolume => exercises.fold(0.0, (a, e) => a + e.volume);
}
