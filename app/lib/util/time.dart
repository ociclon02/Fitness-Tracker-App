/// ISO 8601 timestamps that carry their UTC offset.
///
/// Dart's `DateTime.toIso8601String()` emits no offset for a local DateTime — it returns
/// "2026-08-24T15:22:47.848" with nothing to say which 15:22 that is. The workspace
/// contract (`_config/conventions.md`) requires an offset, and the pipeline caught the
/// app sending naive local time that the laptop then read as UTC: the same wall-clock
/// numbers, three hours adrift, which lands a late-evening meal on the wrong day.
///
/// Local time with an explicit offset is used rather than UTC-with-Z because the wall
/// clock is what matters here: the meal-slot rule and the day boundary are both about
/// what time it was where he was standing.
library;

extension IsoWithOffset on DateTime {
  String toIso8601WithOffset() {
    final local = toLocal();
    final offset = local.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final hours = offset.inHours.abs().toString().padLeft(2, '0');
    final minutes = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');

    String two(int n) => n.toString().padLeft(2, '0');
    final date = '${local.year.toString().padLeft(4, '0')}'
        '-${two(local.month)}-${two(local.day)}';
    final time = '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';

    return '${date}T$time$sign$hours:$minutes';
  }
}
