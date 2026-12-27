import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../services/stats.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/live_entries.dart';
import '../widgets/tab_panel.dart';

enum _Measure { volume, count, hours }

enum _Series {
  breastMilk('Bottle - Breast Milk', EntryColors.breastMilk, _Measure.volume),
  formula('Bottle - Formula', EntryColors.formula, _Measure.volume),
  milk('Bottle - All', Color(0xFF9C27B0), _Measure.volume),
  pee('Diaper - Pee', null, _Measure.count),
  poo('Diaper - Poo', Color(0xFF795548), _Measure.count),
  mixed('Diaper - Mixed', EntryColors.mixedDiaper, _Measure.count),
  diapers('Diaper - All', Color(0xFF607D8B), _Measure.count),
  pumped('Pump', EntryColors.pump, _Measure.volume),
  sleep('Sleep', EntryColors.sleep, _Measure.hours);

  const _Series(this._name, this._color, this._measure);
  final String _name;
  final Color? _color;

  /// Yellow differs between light and dark, so it is not listed above.
  Color colorIn(Palette colors) => _color ?? colors.yellow;

  final _Measure _measure;

  String label(FamilySettings settings) => this == sleep
      ? '$_name (hrs, ${hourLabel(settings.nightStartHour)}-'
            '${hourLabel(settings.nightStartHour)})'
      : _name;

  String describe(double value, FamilySettings settings) => switch (_measure) {
    _Measure.volume => '${value.toStringAsFixed(1)} ${settings.unit.name}',
    _Measure.count => '${value.round()}',
    _Measure.hours => '${value.toStringAsFixed(1)} hrs',
  };

  bool isOffered(FamilySettings settings) => switch (this) {
    breastMilk => settings.breastMilk.isVisible,
    formula => settings.formula.isVisible,
    milk => settings.anyBottleVisible,
    pumped => settings.pumping.isVisible,
    sleep => settings.sleep.isVisible,
    pee || poo || mixed || diapers => settings.diapers.isVisible,
  };

  double valueOf(Totals totals, Duration sleepTime, VolumeUnit unit) {
    final amount = _amount(totals, sleepTime);
    return _measure == _Measure.volume
        ? Volume(amount, VolumeUnit.oz).convertedTo(unit).amount
        : amount;
  }

  /// Volumes are in ounces.
  double _amount(Totals totals, Duration sleepTime) => switch (this) {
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

typedef _Graph = ({CalendarDay from, CalendarDay to, List<_Series> series});

class GraphsTab extends StatefulWidget {
  const GraphsTab({super.key, required this.ready});

  final Ready ready;

  @override
  State<GraphsTab> createState() => _GraphsTabState();
}

class _GraphsTabState extends State<GraphsTab> {
  late CalendarDay _from = widget.ready.settings.birthDate;
  late CalendarDay _to = widget.ready.clock.today;
  final _picked = <_Series>{};
  _Graph? _graph;
  bool _nothingPicked = false;

  void _updateGraph(List<_Series> offered) => setState(() {
    final series = offered.where(_picked.contains).toList();
    _nothingPicked = series.isEmpty;
    if (series.isNotEmpty) _graph = (from: _from, to: _to, series: series);
  });

  @override
  Widget build(BuildContext context) {
    final settings = widget.ready.settings;
    final today = widget.ready.clock.today;
    final graph = _graph;
    final offered = [
      for (final series in _Series.values)
        if (series.isOffered(settings)) series,
    ];

    return TabPanel(
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Section(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DateRangeFields(
                      from: _from,
                      to: _to,
                      last: today,
                      onChanged: (from, to) => setState(() {
                        _from = from;
                        _to = to;
                      }),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(top: 18, bottom: 6),
                      child: MicroLabel('Select Data to Plot'),
                    ),
                    for (final series in offered)
                      CheckRow(
                        series.label(settings),
                        value: _picked.contains(series),
                        onChanged: (on) => setState(
                          () =>
                              on ? _picked.add(series) : _picked.remove(series),
                        ),
                      ),
                    const SizedBox(height: 18),
                    AppButton(
                      'Update Graph',
                      tone: ButtonTone.primary,
                      onPressed: () => _updateGraph(offered),
                    ),
                    if (_nothingPicked)
                      const StatusBox.error(
                        'Please select at least one data series to plot',
                      ),
                  ],
                ),
              ),
              if (graph != null) _GraphCard(ready: widget.ready, graph: graph),
            ],
          ),
        ),
      ],
    );
  }
}

class _GraphCard extends StatelessWidget {
  const _GraphCard({required this.ready, required this.graph});

  final Ready ready;
  final _Graph graph;

  @override
  Widget build(BuildContext context) {
    final Ready(:settings, :clock) = ready;
    return Container(
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.fromLTRB(8, 20, 15, 10),
      decoration: context.colors.cardBox,
      child: Column(
        children: [
          const MicroLabel('Burp Log Data'),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 6,
            children: [
              for (final series in graph.series)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      color: series.colorIn(context.colors),
                    ),
                    Text(
                      series.label(settings),
                      style: TextStyle(
                        fontSize: 11,
                        color: context.colors.mutedText,
                      ),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 260,
            child: LiveEntries(
              ready: ready,
              // One day either side, for the nights that touch the range.
              from: clock.instantAt(graph.from.addDays(-1)),
              to: clock.instantAt(graph.to.addDays(2)),
              builder: (entries, {required isComplete}) => isComplete
                  ? _chart(context, entries)
                  : const Center(child: Text('Loading...')),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chart(BuildContext context, List<Entry> entries) {
    final Ready(:settings, :clock) = ready;
    final byDay = totalsByDay(entries, clock);
    final sleepsByDay = <CalendarDay, List<Entry>>{};
    for (final sleep in entries.whereType<SleepEntry>()) {
      sleepsByDay.putIfAbsent(clock.dayOf(sleep.start), () => []).add(sleep);
    }
    final dayCount = graph.from.daysUntil(graph.to) + 1;
    final days = [for (var i = 0; i < dayCount; i++) graph.from.addDays(i)];
    final sleepTimes = [
      for (final day in days)
        graph.series.contains(_Series.sleep)
            ? sleepForDays(
                [
                  for (var offset = -2; offset <= 0; offset++)
                    ...?sleepsByDay[day.addDays(offset)],
                ],
                day,
                day,
                clock,
                settings,
              ).duration
            : Duration.zero,
    ];
    final values = {
      for (final series in graph.series)
        series: [
          for (final (i, day) in days.indexed)
            series.valueOf(
              byDay[day] ?? Totals(),
              sleepTimes[i],
              settings.unit,
            ),
        ],
    };
    final highest = values.values.expand((points) => points).reduce(max);
    final step = _roundStep(highest / 10);
    final axisText = TextStyle(fontSize: 11, color: context.colors.faintText);
    final gridLine = FlLine(color: context.colors.border, strokeWidth: 0.5);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: dayCount == 1 ? 1 : dayCount - 1,
        minY: 0,
        maxY: max(1, (highest / step).ceil()) * step,
        lineBarsData: [
          for (final MapEntry(key: series, value: points) in values.entries)
            LineChartBarData(
              color: series.colorIn(context.colors),
              barWidth: 1.5,
              dotData: FlDotData(
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 1.5,
                  color: series.colorIn(context.colors),
                  strokeWidth: 0,
                ),
              ),
              spots: [
                for (final (i, value) in points.indexed)
                  FlSpot(i.toDouble(), value),
              ],
            ),
        ],
        gridData: FlGridData(
          horizontalInterval: step,
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => gridLine,
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            axisNameSize: 20,
            axisNameWidget: Text(
              'Amount (${settings.unit.name}) / Count / Hours',
              style: axisText,
            ),
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              interval: step,
              getTitlesWidget: (value, meta) => SideTitleWidget(
                meta: meta,
                child: Text(
                  value.toStringAsFixed(step < 1 ? 1 : 0),
                  style: axisText,
                ),
              ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 44,
              interval: (dayCount / 11).ceilToDouble(),
              maxIncluded: false,
              getTitlesWidget: (value, meta) {
                final index = value.round();
                if (index != value || index >= dayCount) {
                  return const SizedBox.shrink();
                }
                return SideTitleWidget(
                  meta: meta,
                  angle: -pi / 4,
                  space: 14,
                  child: Text(
                    FamilyClock.monthAndDay(days[index]),
                    style: axisText,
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
            maxContentWidth: 220,
            tooltipBorderRadius: corners,
            getTooltipColor: (_) => context.colors.foreground,
            getTooltipItems: (spots) => [
              for (final (position, spot) in spots.indexed)
                LineTooltipItem(
                  '${position == 0 ? '${FamilyClock.monthAndDay(days[spot.x.round()])}\n' : ''}'
                  '${graph.series[spot.barIndex].label(settings)}: '
                  '${graph.series[spot.barIndex].describe(spot.y, settings)}',
                  TextStyle(color: context.colors.background, fontSize: 11),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// The next number up that reads well on an axis: 1, 2 or 5 times a power
  /// of ten.
  static double _roundStep(double atLeast) {
    if (atLeast <= 0) return 1;
    final power = pow(10, (log(atLeast) / ln10).floor()).toDouble();
    return [
      1,
      2,
      5,
      10,
    ].map((multiple) => multiple * power).firstWhere((step) => step >= atLeast);
  }
}
