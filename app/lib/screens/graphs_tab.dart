import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../services/stats.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/tab_panel.dart';

enum _Series {
  breastMilk('Bottle - Breast Milk', Color(0xFF4CAF50), 'oz'),
  formula('Bottle - Formula', Color(0xFF2196F3), 'oz'),
  milk('Bottle - All', Color(0xFF9C27B0), 'oz'),
  pee('Diaper - Pee', Color(0xFFFFEB3B), null),
  poo('Diaper - Poo', Color(0xFF795548), null),
  mixed('Diaper - Mixed', Color(0xFFFF9800), null),
  diapers('Diaper - All', Color(0xFF607D8B), null),
  pumped('Pump', Color(0xFFE91E63), 'oz'),
  sleep('Sleep', Color(0xFF00897B), 'hrs');

  const _Series(this._name, this.color, this._unit);
  final String _name;
  final Color color;

  /// Null for plain counts.
  final String? _unit;

  String label(FamilySettings settings) => this == sleep
      ? '$_name (hrs, ${hourLabel(settings.nightStartHour)}-'
            '${hourLabel(settings.dayStartHour)})'
      : _name;

  String describe(double value) =>
      _unit == null ? '${value.round()}' : '${value.toStringAsFixed(1)} $_unit';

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
  bool _showsJson = false;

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
              PickerField(
                label: 'Start Date',
                value: FamilyClock.fieldDay(_from),
                onTap: () async {
                  final day = await pickDay(
                    context,
                    initial: _from,
                    last: today,
                  );
                  if (day == null) return;
                  setState(() {
                    _from = day;
                    if (_to < day) _to = day;
                  });
                },
              ),
              PickerField(
                label: 'End Date',
                value: FamilyClock.fieldDay(_to),
                onTap: () async {
                  final day = await pickDay(
                    context,
                    initial: _to,
                    first: _from,
                    last: today,
                  );
                  if (day != null) setState(() => _to = day);
                },
              ),
              const Padding(
                padding: EdgeInsets.only(top: 18, bottom: 6),
                child: Text(
                  'Select Data to Plot:',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
              ),
              for (final series in offered)
                CheckRow(
                  series.label(settings),
                  value: _picked.contains(series),
                  onChanged: (on) => setState(
                    () => on ? _picked.add(series) : _picked.remove(series),
                  ),
                ),
              const SizedBox(height: 18),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFF4CAF50),
                  minimumSize: const Size.fromHeight(44),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: buttonFont,
                    fontSize: 16,
                  ),
                ),
                onPressed: () => _updateGraph(offered),
                child: const Text('Update Graph'),
              ),
              if (_nothingPicked)
                const StatusBox.error(
                  'Please select at least one data series to plot',
                ),
              const SizedBox(height: 24),
              if (graph != null) _GraphCard(ready: widget.ready, graph: graph),
              BevelButton(
                _showsJson ? 'Hide JSON Data' : 'Show JSON Data',
                fontSize: 15,
                onPressed: () => setState(() => _showsJson = !_showsJson),
              ),
              if (_showsJson) _JsonView(ready: widget.ready),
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
    final Ready(:family, :settings, :clock) = ready;
    final store = context.read<AppState>().store;
    final from = clock.instantAt(graph.from.addDays(-1));
    final to = clock.instantAt(graph.to.addDays(2));
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.fromLTRB(8, 20, 15, 10),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          const Text(
            'Baby Tracker Data',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: labelColor,
            ),
          ),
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
                      width: 40,
                      height: 13,
                      decoration: BoxDecoration(
                        color: series.color.withValues(alpha: 0.2),
                        border: Border.all(color: series.color, width: 3),
                      ),
                    ),
                    Text(
                      series.label(settings),
                      style: const TextStyle(fontSize: 12, color: labelColor),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 260,
            child: LiveQuery<List<Entry>>(
              query: (family.id, from, to),
              watch: () => store.watchBetween(family, from, to),
              builder: (_, entries) => entries == null
                  ? const Center(child: Text('Loading...'))
                  : _chart(entries),
            ),
          ),
        ],
      ),
    );
  }

  Widget _chart(List<Entry> entries) {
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
    final values = {
      for (final series in graph.series)
        series: [
          for (final (i, day) in days.indexed)
            series.valueOf(byDay[day] ?? Totals(), sleepTimes[i]),
        ],
    };
    final highest = values.values.expand((points) => points).reduce(max);
    final step = _roundStep(highest / 10);
    const axisText = TextStyle(fontSize: 12, color: labelColor);
    const gridLine = FlLine(color: Color(0x1FFFFFFF), strokeWidth: 1);

    return LineChart(
      LineChartData(
        minX: 0,
        maxX: dayCount == 1 ? 1 : dayCount - 1,
        minY: 0,
        maxY: max(1, (highest / step).ceil()) * step,
        lineBarsData: [
          for (final MapEntry(key: series, value: points) in values.entries)
            LineChartBarData(
              color: series.color,
              barWidth: 3,
              dotData: FlDotData(
                getDotPainter: (_, _, _, _) => FlDotCirclePainter(
                  radius: 3,
                  color: series.color.withValues(alpha: 0.2),
                  strokeColor: series.color,
                  strokeWidth: 1,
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
          verticalInterval: (dayCount / 11).ceilToDouble(),
          getDrawingHorizontalLine: (_) => gridLine,
          getDrawingVerticalLine: (_) => gridLine,
        ),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            axisNameSize: 20,
            axisNameWidget: const Text(
              'Amount (oz) / Count / Hours',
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
            getTooltipColor: (_) => const Color(0xE6000000),
            getTooltipItems: (spots) => [
              for (final (position, spot) in spots.indexed)
                LineTooltipItem(
                  '${position == 0 ? '${FamilyClock.monthAndDay(days[spot.x.round()])}\n' : ''}'
                  '${graph.series[spot.barIndex].label(settings)}: '
                  '${graph.series[spot.barIndex].describe(spot.y)}',
                  const TextStyle(color: Colors.white, fontSize: 12),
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

enum _JsonTab {
  feeds('Feeds'),
  diapers('Diapers'),
  pumps('Pumps'),
  sleep('Sleep');

  const _JsonTab(this.label);
  final String label;

  bool isOffered(FamilySettings settings) => switch (this) {
    feeds => settings.anyBottleVisible || settings.solids.isVisible,
    diapers => true,
    pumps => settings.pumping.isVisible,
    sleep => settings.sleep.isVisible,
  };

  bool matches(Entry entry) => switch (this) {
    feeds => entry is BottleEntry || entry is SolidsEntry,
    diapers => entry is DiaperEntry,
    pumps => entry is PumpEntry,
    sleep => entry is SleepEntry,
  };
}

class _JsonView extends StatefulWidget {
  const _JsonView({required this.ready});

  final Ready ready;

  @override
  State<_JsonView> createState() => _JsonViewState();
}

class _JsonViewState extends State<_JsonView> {
  late _JsonTab _tab = _JsonTab.values.firstWhere(
    (tab) => tab.isOffered(widget.ready.settings),
  );
  bool _copied = false;
  Timer? _copiedTimer;

  @override
  void dispose() {
    _copiedTimer?.cancel();
    super.dispose();
  }

  static String _toJson(Entry entry) {
    String time(DateTime instant) => instant.toUtc().toIso8601String();
    num plain(double amount) =>
        amount == amount.roundToDouble() ? amount.round() : amount;
    final stored = entry.toMap();
    final volume = switch (entry) {
      BottleEntry(:final volume) || PumpEntry(:final volume) => volume,
      _ => null,
    };
    final json = {
      'type': stored['type'],
      if (entry is BottleEntry) 'subType': stored['subType'],
      'startTime': time(entry.start),
      if (entry is SleepEntry)
        'endTime': entry.end == null ? null : time(entry.end!),
      if (entry is DiaperEntry) 'diaperType': stored['diaperType'],
      if (volume != null) ...{
        'amount': plain(volume.amount),
        'unit': volume.unit.name,
      },
      'notes': entry.notes,
    };
    return const JsonEncoder.withIndent('  ')
        .convert(json)
        .split('\n')
        .map((line) => '  $line')
        .join('\n');
  }

  Future<void> _copy(List<Entry> entries) async {
    final text = entries.isEmpty
        ? '[]'
        : '[\n${entries.map(_toJson).join(',\n')}\n]';
    final worked = await attempt(
      context,
      () => Clipboard.setData(ClipboardData(text: text)),
      failure: 'Failed to copy to clipboard',
    );
    if (!worked || !mounted) return;
    setState(() => _copied = true);
    _copiedTimer?.cancel();
    _copiedTimer = Timer(
      const Duration(seconds: 2),
      () => setState(() => _copied = false),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Ready(:family, :settings) = widget.ready;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Row(
          spacing: 6,
          children: [
            for (final tab in _JsonTab.values)
              if (tab.isOffered(settings))
                Expanded(
                  child: BevelButton(
                    tab.label,
                    bevel: tab == _tab ? Bevel.selected : Bevel.plain,
                    fontSize: 15,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    onPressed: () => setState(() => _tab = tab),
                  ),
                ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          height: 400,
          decoration: cardDecoration(radius: 0),
          child: LiveQuery<List<Entry>>(
            query: family.id ?? '',
            watch: () => context.read<AppState>().store.watchAll(family),
            builder: (_, all) {
              if (all == null) return const Center(child: Text('Loading...'));
              final entries = all.where(_tab.matches).toList();
              return Stack(
                children: [
                  // Built a few at a time, because there can be thousands.
                  ListView.builder(
                    key: ValueKey(_tab),
                    primary: false,
                    padding: const EdgeInsets.all(15),
                    itemCount: entries.length + 2,
                    itemBuilder: (_, index) => Text(
                      index == 0
                          ? '['
                          : index > entries.length
                          ? ']'
                          : '${_toJson(entries[index - 1])}'
                                '${index < entries.length ? ',' : ''}',
                      style: const TextStyle(
                        fontFamily: monospaceFont,
                        fontSize: 11,
                        height: 1.3,
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 20,
                    child: IntrinsicWidth(
                      child: BevelButton(
                        _copied ? 'Copied' : 'Copy',
                        fontSize: 13,
                        padding: const EdgeInsets.symmetric(
                          vertical: 8,
                          horizontal: 12,
                        ),
                        onPressed: () => _copy(entries),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }
}
