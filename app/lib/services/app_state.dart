import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/entries.dart';
import '../models/food_item.dart';
import '../models/meal.dart';
import 'hub_client.dart';
import 'local_store.dart';
import 'settings.dart';

/// The single source of truth the whole UI listens to.
///
/// Offline-first by design: every action writes to [store] immediately and only then
/// tries the hub. If the hub is unreachable the data is already safe on the phone and
/// the sync happens on the next successful [sync] — which is what makes logging a meal
/// in a restaurant with no signal work exactly like logging one at home.
class AppState extends ChangeNotifier {
  final LocalStore store;
  final Settings settings;

  AppState({required this.store, required this.settings});

  bool _syncing = false;
  bool _hubOnline = false;
  String? _lastError;

  bool get syncing => _syncing;
  bool get hubOnline => _hubOnline;
  String? get lastError => _lastError;

  HubClient get _hub =>
      HubClient(baseUrl: settings.hubUrl, token: settings.token);

  int get pendingCount => store.awaitingUpload.length;
  int get reviewCount =>
      store.meals.where((m) => m.status == MealStatus.estimated).length;

  // ------------------------------------------------------------------ meals

  /// Save a captured meal and try to send it. Never blocks on the network.
  Future<Meal> addMeal({
    required List<String> photoPaths,
    required String description,
    MealSlot? slot,
    DateTime? capturedAt,
  }) async {
    final now = capturedAt ?? DateTime.now();
    final meal = Meal(
      mealId: _newMealId(now),
      capturedAt: now,
      slot: slot ?? slotForTime(now),
      description: description,
      photoPaths: photoPaths,
    );
    await store.putMeal(meal);
    notifyListeners();

    unawaited(_tryUpload(meal));
    return meal;
  }

  String _newMealId(DateTime t) {
    String two(int n) => n.toString().padLeft(2, '0');
    final stamp = '${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}';
    final tail = t.microsecondsSinceEpoch.toRadixString(36);
    return '$stamp-${tail.substring(tail.length - 4)}';
  }

  Future<void> _tryUpload(Meal meal) async {
    try {
      await _hub.uploadMeal(meal);
      meal.status = MealStatus.queued;
      _hubOnline = true;
      _lastError = null;
    } on HubUnreachable {
      _hubOnline = false; // stays pendingUpload; the next sync will retry
    } catch (e) {
      _lastError = e.toString();
    }
    await store.putMeal(meal);
    notifyListeners();
  }

  /// Apply his review and tell the hub to commit it.
  ///
  /// The meal is marked confirmed locally regardless of whether the hub answered — it
  /// is his decision, already made, and the day's totals should reflect it immediately.
  /// If the post failed, [sync] retries it later.
  Future<void> confirmMeal(Meal meal, {List<FoodItem>? editedItems}) async {
    if (editedItems != null) {
      meal.edited = !_sameItems(meal.estimateOriginal, editedItems);
      meal.items = editedItems;
    }
    meal.status = MealStatus.confirmed;
    await store.putMeal(meal);
    notifyListeners();

    try {
      await _hub.confirmMeal(meal);
      meal.confirmSynced = true;
      await store.putMeal(meal);
      _hubOnline = true;
    } on HubUnreachable {
      _hubOnline = false; // sync() will re-post it
    } catch (e) {
      _lastError = e.toString();
      notifyListeners();
    }
  }

  bool _sameItems(List<FoodItem>? a, List<FoodItem> b) {
    if (a == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].name != b[i].name || (a[i].grams - b[i].grams).abs() > 0.5) {
        return false;
      }
    }
    return true;
  }

  Future<void> deleteMeal(Meal meal) async {
    await store.deleteMeal(meal.mealId);
    notifyListeners();
    try {
      await _hub.rejectMeal(meal.mealId);
    } catch (_) {
      // The local copy is gone, which is what he asked for. The hub will drop its
      // copy on the next reject, or the pipeline will estimate an orphan nobody reads.
    }
  }

  // ------------------------------------------------------------------ body & training

  Future<void> addBody(BodyEntry entry) async {
    await store.putBody(entry);
    notifyListeners();
    try {
      await _hub.postBody(entry);
      _hubOnline = true;
    } on HubUnreachable {
      _hubOnline = false;
    } catch (e) {
      _lastError = e.toString();
      notifyListeners();
    }
  }

  Future<void> addTraining(TrainingSession session) async {
    await store.putTraining(session);
    notifyListeners();
    try {
      await _hub.postTraining(session);
      _hubOnline = true;
    } on HubUnreachable {
      _hubOnline = false;
    } catch (e) {
      _lastError = e.toString();
      notifyListeners();
    }
  }

  /// Hand a Garmin export to the hub, which parses it and returns the full record.
  Future<TrainingSession?> importActivity(String path) async {
    final json = await _hub.importActivityFile(path);
    final session = TrainingSession.fromJson(json);
    await store.putTraining(session);
    notifyListeners();
    return session;
  }

  // ------------------------------------------------------------------ sync

  /// Flush the outbox, collect estimates, refresh the library.
  ///
  /// Called on launch, on resume, and by pull-to-refresh. Safe to call often: it is a
  /// no-op when the hub is unreachable and the uploads are idempotent.
  Future<void> sync() async {
    if (_syncing) return;
    _syncing = true;
    notifyListeners();

    try {
      if (!await _hub.ping()) {
        _hubOnline = false;
        return;
      }
      _hubOnline = true;
      _lastError = null;

      for (final meal in store.awaitingUpload) {
        try {
          await _hub.uploadMeal(meal);
          meal.status = MealStatus.queued;
          await store.putMeal(meal);
        } catch (_) {
          break; // the hub went away mid-flush; try the rest next time
        }
      }

      // Re-post confirmations the hub never received — he confirmed them offline.
      // Safe to repeat even if one did land: append_log.py refuses duplicate meal ids.
      for (final meal in store.meals
          .where((m) => m.status == MealStatus.confirmed && !m.confirmSynced)) {
        try {
          await _hub.confirmMeal(meal);
          meal.confirmSynced = true;
          await store.putMeal(meal);
        } catch (_) {
          break;
        }
      }

      for (final json in await _hub.fetchEstimates()) {
        final id = json['meal_id'] as String?;
        if (id == null) continue;

        var meal = store.meal(id);
        if (meal == null) {
          // An estimate for a meal this phone has never seen. Happens after a
          // reinstall, or if he ever runs the app on a second device. Dropping it
          // would strand the meal: the hub holds an estimate nobody can confirm, and
          // it never reaches the log. Rebuild enough of the meal to review it.
          meal = _adopt(id, json);
        } else if (meal.status != MealStatus.queued &&
            meal.status != MealStatus.pendingUpload) {
          continue; // already reviewed or confirmed; his version wins
        }

        meal.applyEstimate(json);
        await store.putMeal(meal);
      }

      try {
        await store.saveLibrary(await _hub.fetchLibrary());
      } catch (_) {
        // A stale library is fine; it only powers autocomplete.
      }

      await settings.setLastSync(DateTime.now());
    } on HubUnreachable {
      _hubOnline = false;
    } catch (e) {
      _lastError = e.toString();
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  /// Reconstruct a meal from an estimate the phone has no local record of.
  ///
  /// The photos stay on the laptop — they are not worth re-downloading just to confirm
  /// a set of numbers — so this meal shows its items and assumptions but no image.
  Meal _adopt(String id, Map<String, dynamic> json) {
    final capturedAt = DateTime.tryParse(
          (json['captured_at'] ?? json['estimated_at'] ?? '') as String,
        )?.toLocal() ??
        DateTime.now();

    // The hub sends meal_slot and description alongside the estimate. Falling back to
    // the clock keeps this working against an older hub rather than filing everything
    // as a snack.
    final slot = json['meal_slot'] == null
        ? slotForTime(capturedAt)
        : slotFromString(json['meal_slot'] as String?);

    return Meal(
      mealId: id,
      capturedAt: capturedAt,
      slot: slot,
      description: (json['description'] as String?) ?? '',
      status: MealStatus.queued,
    );
  }

  Future<bool> testConnection() async {
    final ok = await _hub.ping();
    _hubOnline = ok;
    notifyListeners();
    return ok;
  }

  /// Copy a captured photo into the app's own storage.
  ///
  /// image_picker hands back a path in a cache directory that Android may clear at any
  /// time. A meal waiting to upload would lose its photo.
  Future<String> keepPhoto(File source) async {
    final name = 'p_${DateTime.now().microsecondsSinceEpoch}.jpg';
    final target = File('${store.photoDir.path}/$name');
    await source.copy(target.path);
    return target.path;
  }
}
