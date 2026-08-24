import 'package:flutter_test/flutter_test.dart';

import 'package:fitness/models/entries.dart';
import 'package:fitness/models/food_item.dart';
import 'package:fitness/models/meal.dart';
import 'package:fitness/util/time.dart';

/// Tests for the arithmetic and the contract rules. The parts where a quiet bug would
/// put a wrong number in the permanent log.

FoodItem item({
  String name = 'Rice',
  double grams = 100,
  double kcal = 130,
  double protein = 2.7,
  double carb = 28,
  double fat = 0.3,
  FoodSource source = FoodSource.estimate,
}) =>
    FoodItem(
      name: name,
      source: source,
      grams: grams,
      kcal: kcal,
      proteinG: protein,
      carbG: carb,
      fatG: fat,
      fibreG: 0.4,
      sugarG: 0.1,
      satFatG: 0.1,
      saltG: 0.01,
    );

void main() {
  group('rescaling grams', () {
    test('scales every macro proportionally', () {
      final scaled = item(grams: 100, kcal: 130).withGrams(250);
      expect(scaled.grams, 250);
      expect(scaled.kcal, closeTo(325, 0.001));
      expect(scaled.proteinG, closeTo(6.75, 0.001));
      expect(scaled.carbG, closeTo(70, 0.001));
    });

    test('is lossless across repeated edits', () {
      // He drags the field: 100 -> 250 -> 180 -> 100. Rounding at each step would
      // drift; the model keeps doubles and only rounds for display.
      var f = item(grams: 100, kcal: 130);
      f = f.withGrams(250).withGrams(180).withGrams(100);
      expect(f.kcal, closeTo(130, 0.0001));
    });

    test('a zero-gram item cannot produce infinities', () {
      final scaled = item(grams: 0).withGrams(100);
      expect(scaled.kcal.isFinite, isTrue);
    });
  });

  group('totals', () {
    test('sum adds every macro', () {
      final t = Macros.sum([item(), item(grams: 50, kcal: 65)]);
      expect(t.kcal, closeTo(195, 0.001));
      expect(t.proteinG, closeTo(5.4, 0.001));
    });

    test('reconciliation passes when macros match the energy', () {
      // 2.7*4 + 28*4 + 0.3*9 = 125.5 against 130 kcal: 3.5% apart.
      expect(Macros.sum([item()]).reconciles, isTrue);
    });

    test('reconciliation fails when they do not', () {
      final wrong = Macros.sum([item(kcal: 600)]);
      expect(wrong.reconciles, isFalse);
    });
  });

  group('meal slot inference', () {
    test('matches the rule in stages/01_intake/CONTEXT.md', () {
      expect(slotForTime(DateTime(2026, 8, 24, 8, 0)), MealSlot.breakfast);
      expect(slotForTime(DateTime(2026, 8, 24, 11, 29)), MealSlot.breakfast);
      expect(slotForTime(DateTime(2026, 8, 24, 11, 30)), MealSlot.lunch);
      expect(slotForTime(DateTime(2026, 8, 24, 16, 29)), MealSlot.lunch);
      expect(slotForTime(DateTime(2026, 8, 24, 16, 30)), MealSlot.dinner);
      expect(slotForTime(DateTime(2026, 8, 24, 22, 29)), MealSlot.dinner);
      expect(slotForTime(DateTime(2026, 8, 24, 23, 30)), MealSlot.snack);
    });
  });

  group('the estimate_original contract', () {
    Meal freshMeal() => Meal(
          mealId: 'm1',
          capturedAt: DateTime(2026, 8, 24, 19, 30),
          slot: MealSlot.dinner,
        );

    Map<String, dynamic> estimateJson() => {
          'meal_id': 'm1',
          'confidence': 'medium',
          'items': [item(grams: 224, kcal: 288).toJson()],
          'assumptions': ['Assumed 80 g dry rice.'],
          'questions': ['How much dry rice?'],
          'new_products': [],
        };

    test('applying an estimate snapshots the pre-edit items', () {
      final meal = freshMeal()..applyEstimate(estimateJson());
      expect(meal.estimateOriginal, isNotNull);
      expect(meal.estimateOriginal!.first.grams, 224);
      expect(meal.status, MealStatus.estimated);
    });

    test('editing items does not disturb the snapshot', () {
      final meal = freshMeal()..applyEstimate(estimateJson());
      meal.items = [meal.items!.first.withGrams(336)];

      expect(meal.items!.first.grams, 336);
      expect(meal.estimateOriginal!.first.grams, 224,
          reason: 'the snapshot is the only record of what was guessed');
    });

    test('a second estimate does not overwrite the original snapshot', () {
      final meal = freshMeal()..applyEstimate(estimateJson());
      meal.applyEstimate(estimateJson()..['items'] = [item(grams: 999).toJson()]);
      expect(meal.estimateOriginal!.first.grams, 224);
    });

    test('the confirm payload sends both lists separately', () {
      final meal = freshMeal()..applyEstimate(estimateJson());
      meal.items = [meal.items!.first.withGrams(336)];
      meal.edited = true;

      final payload = meal.toConfirmPayload();
      expect(payload['items'][0]['grams'], 336);
      expect(payload['estimate_original'][0]['grams'], 224);
      expect(payload['edited'], isTrue);
    });

    test('rescaled macros go out with the edited grams, not the old ones', () {
      // The bug stage 04 caught in testing: grams changed, macros left stale.
      final meal = freshMeal()..applyEstimate(estimateJson());
      meal.items = [meal.items!.first.withGrams(336)];

      final sent = meal.toConfirmPayload()['items'][0];
      expect(sent['kcal'], closeTo(432, 1),
          reason: '288 kcal at 224 g must become ~432 kcal at 336 g');
    });
  });

  group('round-tripping through storage', () {
    test('a meal survives toJson/fromJson intact', () {
      final original = Meal(
        mealId: 'm2',
        capturedAt: DateTime(2026, 8, 24, 13, 5),
        slot: MealSlot.lunch,
        description: 'chicken and rice',
      )..applyEstimate({
          'meal_id': 'm2',
          'confidence': 'low',
          'items': [item().toJson()],
          'assumptions': ['a'],
          'questions': ['q'],
          'new_products': [],
        });
      original.confirmSynced = true;

      final restored = Meal.fromJson(original.toJson());
      expect(restored.mealId, 'm2');
      expect(restored.slot, MealSlot.lunch);
      expect(restored.confidence, Confidence.low);
      expect(restored.items!.length, 1);
      expect(restored.estimateOriginal!.length, 1);
      expect(restored.confirmSynced, isTrue);
      expect(restored.assumptions, ['a']);
    });

    test('an unknown source string degrades to estimate, not a crash', () {
      final f = FoodItem.fromJson({'name': 'x', 'source': 'vibes', 'grams': 10});
      expect(f.source, FoodSource.estimate);
    });
  });

  group('timestamps carry an offset', () {
    // The pipeline caught the app posting "2026-08-24T15:22:47.848" with no offset,
    // which the laptop then read as UTC — three hours adrift, which can land a late
    // dinner on the wrong day.

    test('the offset is always present and well-formed', () {
      final iso = DateTime(2026, 8, 24, 15, 22, 47).toIso8601WithOffset();
      expect(iso, matches(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}[+-]\d{2}:\d{2}$'));
      expect(iso, startsWith('2026-08-24T15:22:47'));
    });

    test('it round-trips back to the same instant', () {
      final original = DateTime(2026, 8, 24, 23, 45, 10);
      final parsed = DateTime.parse(original.toIso8601WithOffset());
      expect(parsed.isAtSameMomentAs(original), isTrue);
    });

    test('the wall clock survives, which is what the meal slot depends on', () {
      // A 23:45 snack must still read as 23:45, not 02:45 the next day.
      final lateNight = DateTime(2026, 8, 24, 23, 45);
      final iso = lateNight.toIso8601WithOffset();
      expect(iso.substring(0, 16), '2026-08-24T23:45');
      expect(slotForTime(DateTime.parse(iso)), MealSlot.snack);
    });

    test('a meal reloaded from storage keeps its local time', () {
      // DateTime.parse returns UTC for any string with an offset. Without .toLocal()
      // in fromJson, this meal comes back as 02:45 and lands on the 25th.
      final lateNight = DateTime(2026, 8, 24, 23, 45);
      final meal = Meal(
        mealId: 'm-late',
        capturedAt: lateNight,
        slot: MealSlot.snack,
      );

      final restored = Meal.fromJson(meal.toJson());
      expect(restored.capturedAt.hour, 23);
      expect(restored.capturedAt.day, 24);
      expect(restored.capturedAt.isAtSameMomentAs(lateNight), isTrue);
    });

    test('a meal sends the offset in its payload', () {
      final meal = Meal(
        mealId: 'm-tz',
        capturedAt: DateTime(2026, 8, 24, 15, 22, 47),
        slot: MealSlot.lunch,
      );
      final captured = meal.toJson()['captured_at'] as String;
      expect(captured, matches(r'[+-]\d{2}:\d{2}$'),
          reason: 'without this the laptop reads the time as UTC');
    });
  });

  group('gym maths', () {
    test('Epley 1RM', () {
      expect(const ExerciseSet(weightKg: 100, reps: 1).estimated1rm,
          closeTo(103.33, 0.01));
      expect(const ExerciseSet(weightKg: 100, reps: 5).estimated1rm,
          closeTo(116.67, 0.01));
    });

    test('1RM spots a PR where raw weight would not', () {
      // 100x5 is a better lift than 105x2, despite the lighter bar.
      const heavy = ExerciseSet(weightKg: 105, reps: 2);
      const volume = ExerciseSet(weightKg: 100, reps: 5);
      expect(volume.estimated1rm, greaterThan(heavy.estimated1rm));
    });

    test('exercise volume sums its sets', () {
      const e = Exercise(name: 'Squat', sets: [
        ExerciseSet(weightKg: 100, reps: 5),
        ExerciseSet(weightKg: 100, reps: 5),
      ]);
      expect(e.volume, 1000);
    });
  });

  group('body entries', () {
    test('id defaults to one per day, so a re-weigh replaces rather than duplicates', () {
      final a = BodyEntry(date: DateTime(2026, 8, 24), weightKg: 78.4);
      final b = BodyEntry(date: DateTime(2026, 8, 24, 20), weightKg: 79.1);
      expect(a.entryId, b.entryId);
      expect(a.entryId, 'b-2026-08-24');
    });
  });
}
