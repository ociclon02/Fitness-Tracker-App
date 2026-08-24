import '../util/time.dart';
import 'food_item.dart';

/// Where a meal is in its journey from camera to log.
///
/// The status is what the Today screen shows as a badge, and it is deliberately honest:
/// if the laptop is asleep, a meal sits at [queued] and says so rather than pretending
/// it has been counted.
enum MealStatus {
  /// Captured on the phone, not yet handed to the hub. Either offline, or mid-upload.
  pendingUpload,

  /// The hub has it. Waiting for the pipeline timer to fire on the laptop.
  queued,

  /// An estimate came back. Waiting for him to review it.
  estimated,

  /// Reviewed and committed to the log. Final.
  confirmed,

  /// The hub could not process it. Shown so it can be fixed or deleted, never hidden.
  failed,
}

String mealStatusLabel(MealStatus s) => switch (s) {
      MealStatus.pendingUpload => 'not sent',
      MealStatus.queued => 'estimating',
      MealStatus.estimated => 'review',
      MealStatus.confirmed => 'logged',
      MealStatus.failed => 'failed',
    };

enum MealSlot { breakfast, lunch, dinner, snack }

MealSlot slotFromString(String? s) => switch (s) {
      'breakfast' => MealSlot.breakfast,
      'lunch' => MealSlot.lunch,
      'dinner' => MealSlot.dinner,
      _ => MealSlot.snack,
    };

/// Infer the slot from the clock, matching the rule in stages/01_intake/CONTEXT.md.
/// Kept in sync deliberately: if the two disagree, the badge on the phone would
/// contradict the log.
///
/// [t] must be in local time. A UTC DateTime — which is what `DateTime.parse` returns
/// for any string carrying an offset — will be read hours out and put a late dinner in
/// the breakfast slot. Call `.toLocal()` first if in any doubt.
MealSlot slotForTime(DateTime t) {
  t = t.toLocal();
  final m = t.hour * 60 + t.minute;
  if (m < 11 * 60 + 30) return MealSlot.breakfast;
  if (m < 16 * 60 + 30) return MealSlot.lunch;
  if (m < 22 * 60 + 30) return MealSlot.dinner;
  return MealSlot.snack;
}

/// A suggestion from the pipeline that a product it saw should join the food library.
class NewProduct {
  final String name;
  final String? brand;
  final String suggestedPath;
  final String? reason;
  final Map<String, dynamic> per100g;

  const NewProduct({
    required this.name,
    this.brand,
    required this.suggestedPath,
    this.reason,
    this.per100g = const {},
  });

  factory NewProduct.fromJson(Map<String, dynamic> j) => NewProduct(
        name: j['name'] as String? ?? 'Unnamed product',
        brand: j['brand'] as String?,
        suggestedPath: j['suggested_path'] as String? ?? '',
        reason: j['reason'] as String?,
        per100g: (j['per_100g'] as Map?)?.cast<String, dynamic>() ?? const {},
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        if (brand != null) 'brand': brand,
        'suggested_path': suggestedPath,
        if (reason != null) 'reason': reason,
        'per_100g': per100g,
      };
}

/// One meal, from capture through to the log.
class Meal {
  final String mealId;
  final DateTime capturedAt;
  MealSlot slot;
  String description;
  final List<String> photoPaths;
  MealStatus status;

  /// What the pipeline proposed. Null until an estimate comes back.
  List<FoodItem>? items;
  Confidence? confidence;
  List<String> assumptions;
  List<String> questions;
  List<NewProduct> newProducts;
  Map<String, String> answers;

  /// The items exactly as stage 02 proposed them, captured the moment the estimate
  /// arrives and never touched again.
  ///
  /// stages/03_confirm/CONTEXT.md requires this to be the pre-edit state: it is the
  /// only record of what was originally guessed, and the weekly review reads the
  /// difference to find estimation rules that need rewriting. Overwriting it with the
  /// edited items destroys that signal silently — everything still validates, it just
  /// stops learning.
  List<FoodItem>? estimateOriginal;

  bool edited;
  String? failureReason;

  /// Whether the hub has accepted the confirmation.
  ///
  /// Confirming is his decision and takes effect on the phone immediately, even with no
  /// signal. This flag is what lets sync() find the ones the hub never heard about and
  /// re-post them, instead of silently dropping a logged meal.
  bool confirmSynced;

  Meal({
    required this.mealId,
    required this.capturedAt,
    required this.slot,
    this.description = '',
    List<String>? photoPaths,
    this.status = MealStatus.pendingUpload,
    this.items,
    this.confidence,
    List<String>? assumptions,
    List<String>? questions,
    List<NewProduct>? newProducts,
    Map<String, String>? answers,
    this.estimateOriginal,
    this.edited = false,
    this.failureReason,
    this.confirmSynced = false,
  })  : photoPaths = photoPaths ?? [],
        assumptions = assumptions ?? [],
        questions = questions ?? [],
        newProducts = newProducts ?? [],
        answers = answers ?? {};

  Macros get totals => Macros.sum(items ?? const []);

  bool get hasEstimate => items != null && items!.isNotEmpty;

  /// Only confirmed meals count toward the day's totals. A queued meal has no numbers
  /// yet, and showing a provisional figure as though it were real would defeat the
  /// point of the review gate.
  bool get countsTowardDay => status == MealStatus.confirmed;

  factory Meal.fromJson(Map<String, dynamic> j) => Meal(
        mealId: j['meal_id'] as String,
        // .toLocal() is essential: DateTime.parse on a string carrying an offset
        // returns a UTC DateTime, so .hour and .day would read as UTC. A 23:45 snack
        // would display as 02:45 and be filed under the following day.
        capturedAt: DateTime.parse(j['captured_at'] as String).toLocal(),
        slot: slotFromString(j['meal_slot'] as String?),
        description: j['description'] as String? ?? '',
        photoPaths: (j['photo_paths'] as List?)?.cast<String>().toList() ?? [],
        status: MealStatus.values.firstWhere(
          (s) => s.name == j['status'],
          orElse: () => MealStatus.pendingUpload,
        ),
        items: (j['items'] as List?)
            ?.map((e) => FoodItem.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        confidence: j['confidence'] == null
            ? null
            : confidenceFromString(j['confidence'] as String?),
        assumptions: (j['assumptions'] as List?)?.cast<String>().toList(),
        questions: (j['questions'] as List?)?.cast<String>().toList(),
        newProducts: (j['new_products'] as List?)
            ?.map((e) => NewProduct.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        answers: (j['answers'] as Map?)?.cast<String, String>(),
        estimateOriginal: (j['estimate_original'] as List?)
            ?.map((e) => FoodItem.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        edited: j['edited'] as bool? ?? false,
        failureReason: j['failure_reason'] as String?,
        confirmSynced: j['confirm_synced'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'meal_id': mealId,
        'captured_at': capturedAt.toIso8601WithOffset(),
        'meal_slot': slot.name,
        'description': description,
        'photo_paths': photoPaths,
        'status': status.name,
        if (items != null) 'items': items!.map((i) => i.toJson()).toList(),
        if (items != null) 'totals': totals.toJson(),
        if (confidence != null) 'confidence': confidence!.name,
        'assumptions': assumptions,
        'questions': questions,
        'new_products': newProducts.map((p) => p.toJson()).toList(),
        'answers': answers,
        if (estimateOriginal != null)
          'estimate_original': estimateOriginal!.map((i) => i.toJson()).toList(),
        'edited': edited,
        'confirm_synced': confirmSynced,
        if (failureReason != null) 'failure_reason': failureReason,
      };

  /// The payload for POST /meals/{id}/confirm.
  ///
  /// See stages/03_confirm/CONTEXT.md — the contract this must satisfy, and the reason
  /// [estimateOriginal] is sent separately from [items].
  Map<String, dynamic> toConfirmPayload() => {
        'items': (items ?? []).map((i) => i.toJson()).toList(),
        'edited': edited,
        'meal_slot': slot.name,
        'answers': answers,
        if (estimateOriginal != null)
          'estimate_original': estimateOriginal!.map((i) => i.toJson()).toList(),
      };

  /// Fold an estimate from the hub into this meal.
  void applyEstimate(Map<String, dynamic> j) {
    final incoming = (j['items'] as List?)
            ?.map((e) => FoodItem.fromJson((e as Map).cast<String, dynamic>()))
            .toList() ??
        <FoodItem>[];

    items = incoming;
    // Snapshot the proposal before he can touch it. Never overwritten afterwards.
    estimateOriginal ??= List<FoodItem>.from(incoming);
    confidence = confidenceFromString(j['confidence'] as String?);
    assumptions = (j['assumptions'] as List?)?.cast<String>().toList() ?? [];
    questions = (j['questions'] as List?)?.cast<String>().toList() ?? [];
    newProducts = (j['new_products'] as List?)
            ?.map((e) => NewProduct.fromJson((e as Map).cast<String, dynamic>()))
            .toList() ??
        [];
    status = MealStatus.estimated;
  }
}
