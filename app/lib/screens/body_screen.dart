import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/entries.dart';
import '../services/app_state.dart';
import '../theme.dart';

/// Weight, body fat and measurements.
///
/// The chart shows the smoothed trend as the bright line and the raw weigh-ins as faint
/// dots behind it. That ordering is the point: day-to-day weight swings a kilo or more
/// on water alone, and reading the raw number as progress is how a good week starts to
/// look like a bad one.
class BodyScreen extends StatefulWidget {
  final AppState state;
  const BodyScreen({super.key, required this.state});

  @override
  State<BodyScreen> createState() => _BodyScreenState();
}

class _BodyScreenState extends State<BodyScreen> {
  AppState get state => widget.state;

  @override
  Widget build(BuildContext context) {
    final trend = state.store.weightTrend;
    final rate = state.store.weeklyRateKg;
    final latest = state.store.latestWeight;

    return Scaffold(
      appBar: AppBar(title: const Text('Body')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _summary(latest, trend, rate),
          const SizedBox(height: 20),
          if (trend.length >= 2) ...[
            SizedBox(height: 220, child: _chart(trend)),
            const SizedBox(height: 8),
            const Center(
              child: Text(
                'Bright line is the 7-day trend. Dots are what the scale said.',
                style: TextStyle(fontSize: 11, color: AppTheme.textDim),
              ),
            ),
            const SizedBox(height: 24),
          ] else
            _needMoreData(),
          _history(),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _weighIn,
        icon: const Icon(Icons.monitor_weight_outlined),
        label: const Text('Weigh in'),
      ),
    );
  }

  Widget _summary(
    BodyEntry? latest,
    List<({DateTime date, double raw, double trend})> trend,
    double? rate,
  ) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              _stat(
                latest == null ? '—' : latest.weightKg.toStringAsFixed(1),
                'kg last',
              ),
              _stat(
                trend.isEmpty ? '—' : trend.last.trend.toStringAsFixed(1),
                'kg trend',
                highlight: true,
              ),
              _stat(
                rate == null
                    ? '—'
                    : '${rate > 0 ? '+' : ''}${rate.toStringAsFixed(2)}',
                'kg / week',
                color: rate == null
                    ? null
                    : (rate.abs() < 0.15 ? AppTheme.textDim : AppTheme.accent),
              ),
              _stat(
                latest?.bodyFatPct == null
                    ? '—'
                    : '${latest!.bodyFatPct!.toStringAsFixed(1)}%',
                'body fat',
              ),
            ],
          ),
        ),
      );

  Widget _stat(String value, String label, {bool highlight = false, Color? color}) =>
      Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: highlight ? 24 : 19,
              fontWeight: FontWeight.w700,
              color: color ?? (highlight ? AppTheme.accent : AppTheme.text),
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 11, color: AppTheme.textDim)),
        ],
      );

  Widget _needMoreData() => const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Column(
          children: [
            Icon(Icons.show_chart_rounded, size: 36, color: AppTheme.border),
            SizedBox(height: 12),
            Text(
              'Weigh in a few mornings running and the trend appears.',
              style: TextStyle(color: AppTheme.textDim, fontSize: 13),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );

  Widget _chart(List<({DateTime date, double raw, double trend})> trend) {
    final first = trend.first.date;
    double x(DateTime d) => d.difference(first).inHours / 24.0;

    final all = [...trend.map((t) => t.raw), ...trend.map((t) => t.trend)];
    final lo = all.reduce((a, b) => a < b ? a : b) - 0.6;
    final hi = all.reduce((a, b) => a > b ? a : b) + 0.6;

    return LineChart(
      LineChartData(
        minY: lo,
        maxY: hi,
        gridData: FlGridData(
          show: true,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              const FlLine(color: AppTheme.border, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 38,
              getTitlesWidget: (v, _) => Text(
                v.toStringAsFixed(0),
                style: const TextStyle(fontSize: 10, color: AppTheme.textDim),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 26,
              interval: (x(trend.last.date) / 4).clamp(1, 3650),
              getTitlesWidget: (v, _) => Text(
                DateFormat('d MMM')
                    .format(first.add(Duration(days: v.round()))),
                style: const TextStyle(fontSize: 9.5, color: AppTheme.textDim),
              ),
            ),
          ),
        ),
        lineBarsData: [
          // Raw readings, deliberately faint and behind the trend.
          LineChartBarData(
            spots: trend.map((t) => FlSpot(x(t.date), t.raw)).toList(),
            isCurved: false,
            color: AppTheme.textDim.withValues(alpha: 0.35),
            barWidth: 0,
            dotData: FlDotData(
              show: true,
              getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                radius: 2.2,
                color: AppTheme.textDim.withValues(alpha: 0.5),
                strokeWidth: 0,
              ),
            ),
          ),
          LineChartBarData(
            spots: trend.map((t) => FlSpot(x(t.date), t.trend)).toList(),
            isCurved: true,
            curveSmoothness: 0.25,
            color: AppTheme.accent,
            barWidth: 2.5,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: AppTheme.accent.withValues(alpha: 0.10),
            ),
          ),
        ],
        lineTouchData: const LineTouchData(enabled: false),
      ),
    );
  }

  Widget _history() {
    final entries = state.store.bodyEntries.reversed.take(30).toList();
    if (entries.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('RECENT',
            style: TextStyle(
                fontSize: 11,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w700,
                color: AppTheme.textDim)),
        const SizedBox(height: 8),
        ...entries.map((e) => ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(DateFormat('EEE d MMM').format(e.date),
                  style: const TextStyle(fontSize: 13.5)),
              subtitle: e.note == null
                  ? null
                  : Text(e.note!, style: const TextStyle(fontSize: 11.5)),
              trailing: Text(
                '${e.weightKg.toStringAsFixed(1)} kg'
                '${e.bodyFatPct != null ? '  ·  ${e.bodyFatPct!.toStringAsFixed(1)}%' : ''}',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            )),
      ],
    );
  }

  Future<void> _weighIn() async {
    final result = await showModalBottomSheet<BodyEntry>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      builder: (_) => _WeighInSheet(last: state.store.latestWeight),
    );
    if (result != null) {
      await state.addBody(result);
      if (mounted) setState(() {});
    }
  }
}

class _WeighInSheet extends StatefulWidget {
  final BodyEntry? last;
  const _WeighInSheet({this.last});

  @override
  State<_WeighInSheet> createState() => _WeighInSheetState();
}

class _WeighInSheetState extends State<_WeighInSheet> {
  late final _weight = TextEditingController(
      text: widget.last?.weightKg.toStringAsFixed(1) ?? '');
  final _fat = TextEditingController();
  final _note = TextEditingController();
  final DateTime _date = DateTime.now();

  @override
  void dispose() {
    _weight.dispose();
    _fat.dispose();
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Weigh in · ${DateFormat('EEE d MMM').format(_date)}',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              'First thing, after the toilet, before eating — same conditions every time.',
              style: TextStyle(fontSize: 11.5, color: AppTheme.textDim),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _weight,
                    autofocus: true,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Weight', suffixText: 'kg'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _fat,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                        labelText: 'Body fat', suffixText: '%'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _note,
              decoration: const InputDecoration(labelText: 'Note (optional)'),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: () {
                final w = double.tryParse(_weight.text.replaceAll(',', '.'));
                if (w == null || w < 30 || w > 300) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Enter a weight in kg')),
                  );
                  return;
                }
                Navigator.pop(
                  context,
                  BodyEntry(
                    date: _date,
                    weightKg: w,
                    bodyFatPct:
                        double.tryParse(_fat.text.replaceAll(',', '.')),
                    note: _note.text.trim().isEmpty ? null : _note.text.trim(),
                  ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      );
}
