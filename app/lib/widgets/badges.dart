import 'package:flutter/material.dart';

import '../models/food_item.dart';
import '../models/meal.dart';
import '../theme.dart';

/// Where this number came from. The most important two words on the review screen.
class SourceBadge extends StatelessWidget {
  final FoodSource source;
  const SourceBadge(this.source, {super.key});

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.forSource(source);
    final label = switch (source) {
      FoodSource.library => 'my foods',
      FoodSource.label => 'label',
      FoodSource.estimate => 'estimated',
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 10.5, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class ConfidenceBadge extends StatelessWidget {
  final Confidence confidence;
  final bool large;
  const ConfidenceBadge(this.confidence, {super.key, this.large = false});

  @override
  Widget build(BuildContext context) {
    final color = AppTheme.forConfidence(confidence);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: large ? 10 : 7,
        vertical: large ? 4 : 2,
      ),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        '${confidence.name} confidence',
        style: TextStyle(
          fontSize: large ? 12.5 : 10.5,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final MealStatus status;
  const StatusBadge(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    final (color, icon) = switch (status) {
      MealStatus.pendingUpload => (AppTheme.textDim, Icons.cloud_off_rounded),
      MealStatus.queued => (AppTheme.warn, Icons.hourglass_empty_rounded),
      MealStatus.estimated => (AppTheme.accent, Icons.rate_review_outlined),
      MealStatus.confirmed => (AppTheme.good, Icons.check_rounded),
      MealStatus.failed => (AppTheme.bad, Icons.error_outline_rounded),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            mealStatusLabel(status),
            style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Shown at the top of Today when the laptop cannot be reached.
///
/// Deliberately calm rather than alarming: away from home this is the normal state,
/// not a fault, and nothing is lost.
class OfflineBanner extends StatelessWidget {
  final int pending;
  const OfflineBanner({super.key, required this.pending});

  @override
  Widget build(BuildContext context) {
    if (pending == 0) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.surfaceHigh,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppTheme.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 16, color: AppTheme.textDim),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              pending == 1
                  ? '1 meal waiting to send. It will go when you are home.'
                  : '$pending meals waiting to send. They will go when you are home.',
              style: const TextStyle(fontSize: 12.5, color: AppTheme.textDim),
            ),
          ),
        ],
      ),
    );
  }
}
