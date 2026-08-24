import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:fitness/models/entries.dart';
import 'package:fitness/models/food_item.dart';
import 'package:fitness/models/meal.dart';
import 'package:fitness/screens/body_screen.dart';
import 'package:fitness/screens/review_screen.dart';
import 'package:fitness/screens/today_screen.dart';
import 'package:fitness/screens/training_screen.dart';
import 'package:fitness/services/app_state.dart';
import 'package:fitness/services/local_store.dart';
import 'package:fitness/services/settings.dart';
import 'package:fitness/theme.dart';

/// Screen tests. These build each screen against a seeded store and assert what
/// actually reaches the glass.
///
/// They exist because the unit tests above prove the arithmetic while saying nothing
/// about whether a screen throws on first paint — and a layout exception on the Today
/// screen would make the app useless no matter how correct the numbers are.

late Directory tempRoot;

/// Build a seeded AppState against a temp directory.
///
/// MUST be called inside `tester.runAsync`. The body of `testWidgets` runs in a
/// fake-async zone where the clock is controlled by the test, and real dart:io futures
/// never complete there — so `createTemp` and the store's file writes would hang
/// forever rather than fail. `runAsync` steps outside that zone for real I/O.
Future<AppState> buildState({
  List<Meal> meals = const [],
  List<BodyEntry> body = const [],
  List<TrainingSession> training = const [],
  Map<String, double> targets = const {},
}) async {
  tempRoot = await Directory.systemTemp.createTemp('fitness_test');
  final store = LocalStore(rootOverride: tempRoot);
  await store.init();
  for (final m in meals) {
    await store.putMeal(m);
  }
  for (final b in body) {
    await store.putBody(b);
  }
  for (final t in training) {
    await store.putTraining(t);
  }

  SharedPreferences.setMockInitialValues({});
  final settings = await Settings.load();
  await settings.setTargets(targets);
  // Point at an address nothing answers on, so no test ever touches a real hub.
  await settings.setHubUrl('http://127.0.0.1:1');
  await settings.setToken('test-token');

  return AppState(store: store, settings: settings);
}

Widget wrap(Widget child) => MaterialApp(theme: AppTheme.build(), home: child);

/// Give the test a tall viewport.
///
/// Every screen is a ListView, and a ListView only builds the children currently on
/// screen. On a default 800px-high test surface, the assumptions card and the
/// reconciliation warning are simply never constructed, so find.text cannot see them —
/// which reads as a failure but is really the test looking at a phone-sized window.
void useTallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 4000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

FoodItem sampleItem({
  String name = 'White rice, cooked',
  double grams = 224,
  double kcal = 288,
  FoodSource source = FoodSource.estimate,
}) =>
    FoodItem(
      name: name,
      source: source,
      grams: grams,
      kcal: kcal,
      proteinG: 5.6,
      carbG: 62.4,
      fatG: 0.7,
      fibreG: 1.0,
      sugarG: 0.1,
      satFatG: 0.2,
      saltG: 0.0,
    );

Meal estimatedMeal({MealStatus status = MealStatus.estimated}) {
  final meal = Meal(
    mealId: 'm-test',
    capturedAt: DateTime.now(),
    slot: MealSlot.dinner,
    description: 'chicken thighs about 200g with rice',
  );
  meal.applyEstimate({
    'meal_id': 'm-test',
    'confidence': 'low',
    'items': [
      sampleItem(name: 'Chicken thighs', grams: 200, kcal: 238).toJson(),
      sampleItem().toJson(),
    ],
    'assumptions': ['Chicken thighs assumed skinless.'],
    'questions': ['Were the thighs skin-on?'],
    'new_products': [],
  });
  meal.status = status;
  return meal;
}

void main() {
  tearDown(() async {
    if (await tempRoot.exists()) await tempRoot.delete(recursive: true);
  });

  group('Today', () {
    testWidgets('renders with no data at all', (tester) async {
      useTallScreen(tester);
      final state = (await tester.runAsync(() => buildState()))!;
      await tester.pumpWidget(wrap(TodayScreen(state: state)));
      await tester.pump();

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Nothing logged yet today'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a confirmed meal counts toward the day', (tester) async {
      useTallScreen(tester);
      final meal = estimatedMeal(status: MealStatus.confirmed);
      final state = (await tester.runAsync(() => buildState(
        meals: [meal],
        targets: {'kcal': 2400, 'protein_g': 160},
      )))!;
      await tester.pumpWidget(wrap(TodayScreen(state: state)));
      await tester.pump();

      // 238 + 288 = 526 kcal, shown in the ring against the 2400 target.
      expect(find.text('526'), findsWidgets);
      expect(find.text('/2400'), findsOneWidget);
    });

    testWidgets('an unconfirmed meal does NOT count toward the day', (tester) async {
      useTallScreen(tester);
      final state = (await tester.runAsync(() => buildState(
        meals: [estimatedMeal()],
        targets: {'kcal': 2400},
      )))!;
      await tester.pumpWidget(wrap(TodayScreen(state: state)));
      await tester.pump();

      // The review gate is the point: nothing counts until he confirms it.
      expect(find.text('0'), findsWidgets);
      expect(find.textContaining('estimate ready to review'), findsOneWidget);
    });

    testWidgets('unsent meals are surfaced, not hidden', (tester) async {
      useTallScreen(tester);
      final meal = Meal(
        mealId: 'm-offline',
        capturedAt: DateTime.now(),
        slot: MealSlot.lunch,
        description: 'sandwich',
      );
      final state = (await tester.runAsync(() => buildState(meals: [meal])))!;
      await tester.pumpWidget(wrap(TodayScreen(state: state)));
      await tester.pump();

      expect(find.textContaining('waiting to send'), findsOneWidget);
    });
  });

  group('Review', () {
    testWidgets('shows source badges, assumptions and questions', (tester) async {
      useTallScreen(tester);
      final meal = estimatedMeal();
      final state = (await tester.runAsync(() => buildState(meals: [meal])))!;
      await tester.pumpWidget(wrap(ReviewScreen(state: state, meal: meal)));
      await tester.pump();

      expect(find.text('Review estimate'), findsOneWidget);
      expect(find.text('estimated'), findsNWidgets(2)); // one badge per item
      expect(find.text('low confidence'), findsOneWidget);
      expect(find.text('Chicken thighs assumed skinless.'), findsOneWidget);
      expect(find.text('Were the thighs skin-on?'), findsOneWidget);
      expect(find.textContaining('Confirm  526 kcal'), findsOneWidget);
    });

    testWidgets('editing grams rescales the total live', (tester) async {
      useTallScreen(tester);
      final meal = estimatedMeal();
      final state = (await tester.runAsync(() => buildState(meals: [meal])))!;
      await tester.pumpWidget(wrap(ReviewScreen(state: state, meal: meal)));
      await tester.pump();

      // Change the rice from 224 g to 336 g: 288 -> 432 kcal, total 526 -> 670.
      final riceField = find.byType(TextField).at(1);
      await tester.enterText(riceField, '336');
      await tester.pump();

      expect(find.textContaining('Confirm  670 kcal'), findsOneWidget);
    });

    testWidgets('confirming does not disturb the pre-edit snapshot', (tester) async {
      useTallScreen(tester);
      final meal = estimatedMeal();
      final state = (await tester.runAsync(() => buildState(meals: [meal])))!;
      await tester.pumpWidget(wrap(ReviewScreen(state: state, meal: meal)));
      await tester.pump();

      await tester.enterText(find.byType(TextField).at(1), '336');
      await tester.pump();
      await tester.tap(find.textContaining('Confirm'));
      await tester.pump();

      expect(meal.items![1].grams, 336);
      expect(meal.estimateOriginal![1].grams, 224);
      expect(meal.edited, isTrue);
      expect(meal.status, MealStatus.confirmed);
    });

    testWidgets('warns when macros disagree with the stated energy', (tester) async {
      useTallScreen(tester);
      final meal = Meal(
        mealId: 'm-bad',
        capturedAt: DateTime.now(),
        slot: MealSlot.lunch,
      )..applyEstimate({
          'meal_id': 'm-bad',
          'confidence': 'low',
          // 5.6*4 + 62.4*4 + 0.7*9 = 278.7, nowhere near 900.
          'items': [sampleItem(kcal: 900).toJson()],
          'assumptions': [],
          'questions': [],
          'new_products': [],
        });
      final state = (await tester.runAsync(() => buildState(meals: [meal])))!;
      await tester.pumpWidget(wrap(ReviewScreen(state: state, meal: meal)));
      await tester.pump();

      expect(find.textContaining('One of these numbers is off'), findsOneWidget);
    });
  });

  group('Body', () {
    testWidgets('renders empty', (tester) async {
      useTallScreen(tester);
      final state = (await tester.runAsync(() => buildState()))!;
      await tester.pumpWidget(wrap(BodyScreen(state: state)));
      await tester.pump();
      expect(find.textContaining('trend appears'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the smoothed trend, not the last raw reading', (tester) async {
      useTallScreen(tester);
      // A 2 kg water spike on the final day must not become the headline number.
      final entries = [
        BodyEntry(date: DateTime(2026, 8, 1), weightKg: 80.0),
        BodyEntry(date: DateTime(2026, 8, 5), weightKg: 79.6),
        BodyEntry(date: DateTime(2026, 8, 9), weightKg: 79.2),
        BodyEntry(date: DateTime(2026, 8, 13), weightKg: 81.2),
      ];
      final state = (await tester.runAsync(() => buildState(body: entries)))!;
      await tester.pumpWidget(wrap(BodyScreen(state: state)));
      await tester.pump();

      expect(find.text('81.2'), findsOneWidget); // the raw reading, labelled "kg last"
      final trend = state.store.weightTrend.last.trend;
      expect(trend, lessThan(80.5),
          reason: 'the trend must resist a one-day spike');
      expect(find.text(trend.toStringAsFixed(1)), findsOneWidget);
    });
  });

  group('Training', () {
    testWidgets('renders empty', (tester) async {
      useTallScreen(tester);
      final state = (await tester.runAsync(() => buildState()))!;
      await tester.pumpWidget(wrap(TrainingScreen(state: state)));
      await tester.pump();
      expect(find.text('No sessions logged yet'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('summarises the week across all three types', (tester) async {
      useTallScreen(tester);
      final now = DateTime.now();
      final state = (await tester.runAsync(() => buildState(training: [
        TrainingSession(
          date: now.subtract(const Duration(days: 1)),
          type: TrainingType.football,
          durationMin: 90,
        ),
        TrainingSession(
          date: now.subtract(const Duration(days: 2)),
          type: TrainingType.run,
          durationMin: 40,
          distanceKm: 8.2,
          pacePerKm: '4:53',
          avgHr: 155,
        ),
        TrainingSession(
          date: now.subtract(const Duration(days: 3)),
          type: TrainingType.gym,
          durationMin: 60,
          exercises: const [
            Exercise(name: 'Squat', sets: [
              ExerciseSet(weightKg: 100, reps: 5),
              ExerciseSet(weightKg: 100, reps: 5),
            ]),
          ],
        ),
      ])))!;
      await tester.pumpWidget(wrap(TrainingScreen(state: state)));
      await tester.pump();

      expect(find.text('8.2'), findsOneWidget); // km this week
      expect(find.text('1.0t'), findsOneWidget); // 1000 kg of volume
      expect(find.textContaining('4:53/km'), findsOneWidget);
    });
  });
}
