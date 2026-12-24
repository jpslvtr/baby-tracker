import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import '../services/stats.dart';
import '../theme.dart';
import '../widgets/common.dart';

enum _Series {
  breastMilk('Breast milk (oz)', Color(0xFF4CAF50)),
  formula('Formula (oz)', Color(0xFF2196F3)),
  milk('All milk (oz)', Color(0xFFBA68C8)),
  pee('Pee', Color(0xFFFFEB3B)),
  poo('Poo', Color(0xFFA1887F)),
  mixed('Mixed diapers', Color(0xFFFF9800)),
  diapers('All diapers', Color(0xFF90A4AE)),
  pumped('Pumped (oz)', Color(0xFFE91E63)),
  sleep('Sleep (hours)', Color(0xFF26A69A));

  const _Series(this.label, this.color);
  final String label;
  final Color color;

  bool isOffered(FamilySettings settings) => switch (this) {
    breastMilk => settings.breastMilk.isVisible,
    formula => settings.formula.isVisible,
    milk => settings.anyBottleVisible,
    pumped => settings.pumping.isVisible,
    sleep => settings.sleep.isVisible,
    _ => true,
  };

  double valueOf(Totals totals, Duration sleepTime) => switch (this) {
    breastMilk => totals.breastMilkOz,
    formula => totals.formulaOz,
    milk => totals.milkOz,
    pee => totals.pee.toDouble(),
    poo => totals.poo.toDouble(),
    mixed => totals.mixed.toDouble(),
    diapers => totals.diapers.toDouble(),
    pumped => totals.pumpedOz,
    sleep => sleepTime.inMinutes / 60,
  };
}

class GraphsTab extends StatefulWidget {
  const GraphsTab({super.key, required this.ready});

  final Ready ready;

  @override
  State<GraphsTab> createState() => _GraphsTabState();
}

class _GraphsTabState extends State<GraphsTab> {
  /// Null means since birth.
  int? _days = 30;
  Set<_Series> _picked = {_Series.pee, _Series.poo};

  CalendarDay _firstDay(CalendarDay today) {
    final birth = widget.ready.settings.birthDate;
    final days = _days;
    if (days == null) return birth;
    final start = today.addDays(1 - days);
    return start < birth ? birth : start;
  }

  @override
  Widget build(BuildContext context) {
    final Ready(:family, :settings, :clock) = widget.ready;
    final store = context.read<AppState>().store;
    final today = clock.today;
    final first = _firstDay(today);
    final from = clock.instantAt(first.addDays(-1));
    final to = clock.instantAt(today.addDays(2));
    final picked = _picked.where((s) => s.isOffered(settings)).toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<int?>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 7, label: Text('7 days')),
            ButtonSegment(value: 30, label: Text('30 days')),
            ButtonSegment(value: 90, label: Text('90 days')),
            ButtonSegment(value: null, label: Text('All')),
          ],
          selected: {_days},
          onSelectionChanged: (days) => setState(() => _days = days.first),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final series in _Series.values)
              if (series.isOffered(settings))
                FilterChip(
                  label: Text(series.label),
                  avatar: CircleAvatar(
                    backgroundColor: series.color,
                    radius: 6,
                  ),
                  showCheckmark: false,
                  selected: picked.contains(series),
                  onSelected: (on) => setState(
                    () => _picked = on
                        ? {..._picked, series}
                        : ({..._picked}..remove(series)),
                  ),
                ),
          ],
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 340,
          child: picked.isEmpty
              ? const Center(child: Text('Choose something to graph.'))
              : LiveQuery<List<Entry>>(
                  query: (family.id, from, to),
                  watch: () => store.watchBetween(family, from, to),
                  builder: (_, entries) => entries == null
                      ? const Center(
                          child: CircularProgressIndicator.adaptive(),
                        )
                      : _chart(entries, first, today, picked),
                ),
        ),
        const SizedBox(height: 24),
        OutlinedButton(
          onPressed: () => _copyJson(context),
          child: const Text('Copy all entries as JSON'),
        ),
      ],
    );
  }

  Widget _chart(
    List<Entry> entries,
    CalendarDay first,
    CalendarDay today,
    List<_Series> picked,
  ) {
    final Ready(:settings, :clock) = widget.ready;
    final byDay = totalsByDay(entries, clock);
    final sleepsByDay = <CalendarDay, List<Entry>>{};
    for (final sleep in entries.whereType<SleepEntry>()) {
      sleepsByDay.putIfAbsent(clock.dayOf(sleep.start), () => []).add(sleep);
    }
    final dayCount = first.daysUntil(today) + 1;
    final days = [for (var i = 0; i < dayCount; i++) first.addDays(i)];
    final sleepTimes = [
      for (final day in days)
        picked.contains(_Series.sleep)
            ? sleepForDay(
                [
                  for (var offset = -2; offset <= 1; offset++)
                    ...?sleepsByDay[day.addDays(offset)],
                ],
                day,
                clock,
                settings,
              )
            : Duration.zero,
    ];
    String shortDate(int index) => '${days[index].month}/${days[index].day}';

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: dayCount == 1 ? 1 : dayCount - 1,
        minY: 0,
        lineBarsData: [
          for (final series in picked)
            LineChartBarData(
              color: series.color,
              barWidth: 2,
              dotData: FlDotData(show: dayCount <= 31),
              spots: [
                for (var i = 0; i < dayCount; i++)
                  FlSpot(
                    i.toDouble(),
                    series.valueOf(byDay[days[i]] ?? Totals(), sleepTimes[i]),
                  ),
              ],
            ),
        ],
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: const AxisTitles(
            // The highest value is rarely round, so its label would wrap.
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              maxIncluded: false,
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 28,
              interval: (dayCount / 5).ceilToDouble(),
              getTitlesWidget: (value, meta) {
                final index = value.round();
                if (index != value || index >= dayCount) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                  child: Text(
                    shortDate(index),
                    style: const TextStyle(fontSize: 11, color: mutedText),
                  ),
                );
              },
            ),
          ),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => cardColor,
            getTooltipItems: (spots) => [
              for (final (position, spot) in spots.indexed)
                LineTooltipItem(
                  '${position == 0 ? '${shortDate(spot.x.round())}\n' : ''}'
                  '${picked[spot.barIndex].label}: '
                  '${spot.y.toStringAsFixed(spot.y == spot.y.roundToDouble() ? 0 : 1)}',
                  TextStyle(color: picked[spot.barIndex].color, fontSize: 12),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _copyJson(BuildContext context) async {
    final store = context.read<AppState>().store;
    final worked = await attempt(context, () async {
      final entries = await store.allEntries(widget.ready.family);
      final json = [
        for (final entry in entries)
          {
            ...entry.toMap(),
            'startTime': entry.start.toUtc().toIso8601String(),
            'endTime': entry is SleepEntry
                ? entry.end?.toUtc().toIso8601String()
                : null,
          },
      ];
      await Clipboard.setData(
        ClipboardData(text: const JsonEncoder.withIndent('  ').convert(json)),
      );
    }, failure: 'Could not load your entries.');
    if (worked && context.mounted) showMessage(context, 'Copied');
  }
}
