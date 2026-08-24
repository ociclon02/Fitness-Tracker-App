import 'dart:math' as math;

/// Where a number came from. Shown as a badge on every line in the review screen,
/// because knowing which numbers were read off a label and which were guessed is the
/// whole point of this app.
enum FoodSource { library, label, estimate }

FoodSource sourceFromString(String? s) => switch (s) {
      'library' => FoodSource.library,
      'label' => FoodSource.label,
      _ => FoodSource.estimate,
    };

String sourceToString(FoodSource s) => s.name;

enum Confidence { high, medium, low }

Confidence confidenceFromString(String? s) => switch (s) {
      'high' => Confidence.high,
      'medium' => Confidence.medium,
      _ => Confidence.low,
    };

/// One food on the plate.
///
/// The eight macro fields mirror `_config/conventions.md` exactly. They are stored as
/// doubles and only rounded for display, so repeatedly rescaling an item while dragging
/// the grams slider does not accumulate rounding error.
class FoodItem {
  final String name;
  final FoodSource source;
  final String? libraryRef;
  final double grams;
  final double kcal;
  final double proteinG;
  final double carbG;
  final double fatG;
  final double fibreG;
  final double sugarG;
  final double satFatG;
  final double saltG;
  final Confidence confidence;
  final String? note;

  const FoodItem({
    required this.name,
    required this.source,
    this.libraryRef,
    required this.grams,
    required this.kcal,
    required this.proteinG,
    required this.carbG,
    required this.fatG,
    required this.fibreG,
    required this.sugarG,
    required this.satFatG,
    required this.saltG,
    this.confidence = Confidence.medium,
    this.note,
  });

  static double _d(dynamic v) => (v as num?)?.toDouble() ?? 0.0;

  factory FoodItem.fromJson(Map<String, dynamic> j) => FoodItem(
        name: j['name'] as String? ?? 'Unnamed',
        source: sourceFromString(j['source'] as String?),
        libraryRef: j['library_ref'] as String?,
        grams: _d(j['grams']),
        kcal: _d(j['kcal']),
        proteinG: _d(j['protein_g']),
        carbG: _d(j['carb_g']),
        fatG: _d(j['fat_g']),
        fibreG: _d(j['fibre_g']),
        sugarG: _d(j['sugar_g']),
        satFatG: _d(j['sat_fat_g']),
        saltG: _d(j['salt_g']),
        confidence: confidenceFromString(j['confidence'] as String?),
        note: j['note'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'source': sourceToString(source),
        if (libraryRef != null) 'library_ref': libraryRef,
        'grams': _round(grams, 0),
        'kcal': _round(kcal, 0),
        'protein_g': _round(proteinG, 1),
        'carb_g': _round(carbG, 1),
        'fat_g': _round(fatG, 1),
        'fibre_g': _round(fibreG, 1),
        'sugar_g': _round(sugarG, 1),
        'sat_fat_g': _round(satFatG, 1),
        'salt_g': _round(saltG, 2),
        'confidence': confidence.name,
        if (note != null) 'note': note,
      };

  /// Rescale every macro by the change in weight.
  ///
  /// This runs on every frame while he drags the grams field, so the totals move under
  /// his finger. Stage 04 on the laptop recomputes it too — this is for the UI, and the
  /// server is the authority.
  FoodItem withGrams(double newGrams) {
    if (grams <= 0) return this;
    final f = newGrams / grams;
    return FoodItem(
      name: name,
      source: source,
      libraryRef: libraryRef,
      grams: newGrams,
      kcal: kcal * f,
      proteinG: proteinG * f,
      carbG: carbG * f,
      fatG: fatG * f,
      fibreG: fibreG * f,
      sugarG: sugarG * f,
      satFatG: satFatG * f,
      saltG: saltG * f,
      confidence: confidence,
      note: note,
    );
  }

  FoodItem withName(String newName) => FoodItem(
        name: newName,
        source: source,
        libraryRef: libraryRef,
        grams: grams,
        kcal: kcal,
        proteinG: proteinG,
        carbG: carbG,
        fatG: fatG,
        fibreG: fibreG,
        sugarG: sugarG,
        satFatG: satFatG,
        saltG: saltG,
        confidence: confidence,
        note: note,
      );
}

double _round(double v, int places) {
  final f = math.pow(10, places);
  return (v * f).round() / f;
}

/// The eight-macro total of a list of items. Always recomputed, never carried forward.
class Macros {
  final double kcal, proteinG, carbG, fatG, fibreG, sugarG, satFatG, saltG;

  const Macros({
    this.kcal = 0,
    this.proteinG = 0,
    this.carbG = 0,
    this.fatG = 0,
    this.fibreG = 0,
    this.sugarG = 0,
    this.satFatG = 0,
    this.saltG = 0,
  });

  factory Macros.sum(Iterable<FoodItem> items) {
    var k = 0.0, p = 0.0, c = 0.0, f = 0.0, fi = 0.0, s = 0.0, sf = 0.0, sa = 0.0;
    for (final i in items) {
      k += i.kcal;
      p += i.proteinG;
      c += i.carbG;
      f += i.fatG;
      fi += i.fibreG;
      s += i.sugarG;
      sf += i.satFatG;
      sa += i.saltG;
    }
    return Macros(
      kcal: k, proteinG: p, carbG: c, fatG: f,
      fibreG: fi, sugarG: s, satFatG: sf, saltG: sa,
    );
  }

  factory Macros.fromJson(Map<String, dynamic> j) => Macros(
        kcal: FoodItem._d(j['kcal']),
        proteinG: FoodItem._d(j['protein_g']),
        carbG: FoodItem._d(j['carb_g']),
        fatG: FoodItem._d(j['fat_g']),
        fibreG: FoodItem._d(j['fibre_g']),
        sugarG: FoodItem._d(j['sugar_g']),
        satFatG: FoodItem._d(j['sat_fat_g']),
        saltG: FoodItem._d(j['salt_g']),
      );

  Map<String, dynamic> toJson() => {
        'kcal': _round(kcal, 0),
        'protein_g': _round(proteinG, 1),
        'carb_g': _round(carbG, 1),
        'fat_g': _round(fatG, 1),
        'fibre_g': _round(fibreG, 1),
        'sugar_g': _round(sugarG, 1),
        'sat_fat_g': _round(satFatG, 1),
        'salt_g': _round(saltG, 2),
      };

  Macros operator +(Macros o) => Macros(
        kcal: kcal + o.kcal,
        proteinG: proteinG + o.proteinG,
        carbG: carbG + o.carbG,
        fatG: fatG + o.fatG,
        fibreG: fibreG + o.fibreG,
        sugarG: sugarG + o.sugarG,
        satFatG: satFatG + o.satFatG,
        saltG: saltG + o.saltG,
      );

  /// Energy implied by the macros. The review screen compares this against [kcal];
  /// a gap over 10% means one of the numbers is wrong, which is worth seeing.
  double get impliedKcal => proteinG * 4 + carbG * 4 + fatG * 9;

  bool get reconciles =>
      kcal <= 0 || (impliedKcal - kcal).abs() / kcal <= 0.10;
}
