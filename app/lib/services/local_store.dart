import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/entries.dart';
import '../models/food_item.dart';
import '../models/meal.dart';

/// The phone's copy of everything, held as plain JSON files.
///
/// No SQLite. For one person a decade of meals is a few tens of megabytes of JSON, which
/// loads in well under a second, and files keep the phone's storage in the same shape as
/// the workspace on the laptop: readable, portable, and inspectable without a tool.
///
/// The hub's log is the authority. This is a cache plus an outbox — anything not yet
/// accepted by the hub lives only here, which is why [_flush] writes atomically.
class LocalStore {
  /// Overridable so tests can run against a temp directory. In the app this is null and
  /// the real documents directory is used.
  final Directory? rootOverride;

  LocalStore({this.rootOverride});

  late final Directory _root;
  late final Directory photoDir;

  final Map<String, Meal> _meals = {};
  final List<BodyEntry> _body = [];
  final List<TrainingSession> _training = [];
  Map<String, dynamic> _library = {'products': [], 'recipes': []};

  bool _loaded = false;

  Future<void> init() async {
    if (_loaded) return;
    _root = rootOverride ?? await getApplicationDocumentsDirectory();
    photoDir = Directory('${_root.path}/photos');
    await photoDir.create(recursive: true);
    await _load();
    _loaded = true;
  }

  File get _mealsFile => File('${_root.path}/meals.json');
  File get _bodyFile => File('${_root.path}/body.json');
  File get _trainingFile => File('${_root.path}/training.json');
  File get _libraryFile => File('${_root.path}/library.json');

  Future<void> _load() async {
    _meals.clear();
    _body.clear();
    _training.clear();

    for (final m in await _readList(_mealsFile)) {
      try {
        final meal = Meal.fromJson(m);
        _meals[meal.mealId] = meal;
      } catch (_) {
        // One malformed record must not cost him the rest of his history.
      }
    }
    for (final b in await _readList(_bodyFile)) {
      try {
        _body.add(BodyEntry.fromJson(b));
      } catch (_) {}
    }
    for (final t in await _readList(_trainingFile)) {
      try {
        _training.add(TrainingSession.fromJson(t));
      } catch (_) {}
    }
    if (await _libraryFile.exists()) {
      try {
        _library = jsonDecode(await _libraryFile.readAsString());
      } catch (_) {}
    }
  }

  Future<List<Map<String, dynamic>>> _readList(File f) async {
    if (!await f.exists()) return [];
    try {
      final decoded = jsonDecode(await f.readAsString());
      return (decoded as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return [];
    }
  }

  /// Write via a temp file and rename. A crash mid-write would otherwise truncate the
  /// file and lose everything, and this is the only copy of anything not yet synced.
  Future<void> _flush(File target, Object payload) async {
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(jsonEncode(payload), flush: true);
    await tmp.rename(target.path);
  }

  Future<void> saveMeals() =>
      _flush(_mealsFile, _meals.values.map((m) => m.toJson()).toList());

  Future<void> saveBody() =>
      _flush(_bodyFile, _body.map((b) => b.toJson()).toList());

  Future<void> saveTraining() =>
      _flush(_trainingFile, _training.map((t) => t.toJson()).toList());

  Future<void> saveLibrary(Map<String, dynamic> library) async {
    _library = library;
    await _flush(_libraryFile, library);
  }

  // ------------------------------------------------------------------ meals

  List<Meal> get meals {
    final list = _meals.values.toList()
      ..sort((a, b) => b.capturedAt.compareTo(a.capturedAt));
    return list;
  }

  Meal? meal(String id) => _meals[id];

  Future<void> putMeal(Meal meal) async {
    _meals[meal.mealId] = meal;
    await saveMeals();
  }

  Future<void> deleteMeal(String id) async {
    final meal = _meals.remove(id);
    for (final p in meal?.photoPaths ?? const <String>[]) {
      try {
        await File(p).delete();
      } catch (_) {}
    }
    await saveMeals();
  }

  List<Meal> mealsOn(DateTime day) => meals
      .where((m) =>
          m.capturedAt.year == day.year &&
          m.capturedAt.month == day.month &&
          m.capturedAt.day == day.day)
      .toList()
    ..sort((a, b) => a.capturedAt.compareTo(b.capturedAt));

  /// Meals that still need something from him or from the hub.
  List<Meal> get needingAttention => meals
      .where((m) =>
          m.status == MealStatus.estimated ||
          m.status == MealStatus.failed ||
          m.status == MealStatus.pendingUpload)
      .toList();

  List<Meal> get awaitingUpload =>
      meals.where((m) => m.status == MealStatus.pendingUpload).toList();

  /// Confirmed meals only — see Meal.countsTowardDay.
  Macros totalsFor(DateTime day) =>
      Macros.sum(mealsOn(day).where((m) => m.countsTowardDay).expand((m) => m.items ?? []));

  // ------------------------------------------------------------------ body

  List<BodyEntry> get bodyEntries {
    final list = List<BodyEntry>.from(_body)..sort((a, b) => a.date.compareTo(b.date));
    return list;
  }

  Future<void> putBody(BodyEntry entry) async {
    _body.removeWhere((b) => b.entryId == entry.entryId);
    _body.add(entry);
    await saveBody();
  }

  BodyEntry? get latestWeight => bodyEntries.isEmpty ? null : bodyEntries.last;

  /// Exponentially-weighted weight trend, alpha 0.25.
  ///
  /// Body weight swings a kilo or two on water and gut contents alone. The raw last
  /// reading is not a fact about body composition, and showing it as one is how a good
  /// week starts to look like a bad one.
  List<({DateTime date, double raw, double trend})> get weightTrend {
    final out = <({DateTime date, double raw, double trend})>[];
    double? trend;
    for (final e in bodyEntries) {
      trend = trend == null ? e.weightKg : 0.25 * e.weightKg + 0.75 * trend;
      out.add((date: e.date, raw: e.weightKg, trend: trend));
    }
    return out;
  }

  /// Rate of change in kg/week from the smoothed series. Null until there is a week of
  /// data — extrapolating a trend from three days is noise with a decimal point on it.
  double? get weeklyRateKg {
    final t = weightTrend;
    if (t.length < 2) return null;
    final days = t.last.date.difference(t.first.date).inDays;
    if (days < 7) return null;
    return (t.last.trend - t.first.trend) / days * 7;
  }

  // ------------------------------------------------------------------ training

  List<TrainingSession> get trainingSessions {
    final list = List<TrainingSession>.from(_training)
      ..sort((a, b) => b.date.compareTo(a.date));
    return list;
  }

  Future<void> putTraining(TrainingSession session) async {
    _training.removeWhere((t) => t.sessionId == session.sessionId);
    _training.add(session);
    await saveTraining();
  }

  Future<void> deleteTraining(String id) async {
    _training.removeWhere((t) => t.sessionId == id);
    await saveTraining();
  }

  List<TrainingSession> sessionsSince(DateTime from) =>
      trainingSessions.where((s) => s.date.isAfter(from)).toList();

  /// The best estimated 1RM ever recorded for an exercise, for PR detection.
  double best1rmFor(String exercise) {
    var best = 0.0;
    for (final s in _training) {
      for (final e in s.exercises) {
        if (e.name.toLowerCase() == exercise.toLowerCase() && e.best1rm > best) {
          best = e.best1rm;
        }
      }
    }
    return best;
  }

  /// Every exercise he has ever logged, most recent first — the autocomplete source.
  List<String> get knownExercises {
    final seen = <String>{};
    for (final s in trainingSessions) {
      for (final e in s.exercises) {
        seen.add(e.name);
      }
    }
    return seen.toList();
  }

  // ------------------------------------------------------------------ library

  List<Map<String, dynamic>> get products =>
      (_library['products'] as List?)?.cast<Map<String, dynamic>>() ?? [];

  /// Products whose name or aliases contain [query]. Powers offline autocomplete.
  List<Map<String, dynamic>> searchProducts(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return products.take(30).toList();
    return products.where((p) {
      final name = (p['name'] as String? ?? '').toLowerCase();
      final brand = (p['brand'] as String? ?? '').toLowerCase();
      final aliases =
          ((p['aliases'] as List?)?.join(' ') ?? '').toLowerCase();
      return name.contains(q) || brand.contains(q) || aliases.contains(q);
    }).take(30).toList();
  }
}
