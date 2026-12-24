import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../services/stats.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/entry_form.dart';
import 'add_tab.dart';

enum _Filter {
  all('All types'),
  bottles('Bottle - All'),
  breastMilk('Bottle - Breast Milk'),
  formula('Bottle - Formula'),
  diapers('Diaper - All'),
  pee('Diaper - Pee'),
  poo('Diaper - Poo'),
  pump('Pump'),
  sleep('Sleep'),
  solids('Solids');

  const _Filter(this.label);
  final String label;

  bool isOffered(FamilySettings settings) => switch (this) {
    bottles => settings.anyBottleVisible,
    breastMilk => settings.breastMilk.isVisible,
    formula => settings.formula.isVisible,
    pump => settings.pumping.isVisible,
    sleep => settings.sleep.isVisible,
    solids => settings.solids.isVisible,
    _ => true,
  };

  bool matches(Entry entry) => switch (this) {
    all => true,
    bottles => entry is BottleEntry,
    breastMilk => entry is BottleEntry && entry.kind == MilkKind.breastMilk,
    formula => entry is BottleEntry && entry.kind == MilkKind.formula,
    diapers => entry is DiaperEntry,
    pee => entry is DiaperEntry && entry.kind.hasPee,
    poo => entry is DiaperEntry && entry.kind.hasPoo,
    pump => entry is PumpEntry,
    sleep => entry is SleepEntry,
    solids => entry is SolidsEntry,
  };
}

class DataTab extends StatefulWidget {
  const DataTab({super.key, required this.ready});

  final Ready ready;

  @override
  State<DataTab> createState() => _DataTabState();
}

class _DataTabState extends State<DataTab> {
  late CalendarDay _week = widget.ready.clock.today.weekStart;
  late CalendarDay _from = widget.ready.clock.today;
  late CalendarDay _to = widget.ready.clock.today;
  _Filter _filter = _Filter.all;

  void _showDaysAgo(int days) => setState(() {
    _from = widget.ready.clock.today.addDays(-days);
    _to = _from;
  });

  @override
  Widget build(BuildContext context) {
    final Ready(:family, :settings, :clock) = widget.ready;
    final store = context.read<AppState>().store;
    final today = clock.today;
    final filter = _filter.isOffered(settings) ? _filter : _Filter.all;
    // One day either side, for the nights that touch the range.
    final from = clock.instantAt(_from.addDays(-1));
    final to = clock.instantAt(_to.addDays(2));

    return LiveQuery<List<Entry>>(
      query: (family.id, from, to),
      watch: () => store.watchBetween(family, from, to),
      builder: (context, nearby) {
        final shown = [
          for (final entry in nearby ?? const <Entry>[])
            if (_from <= clock.dayOf(entry.start) &&
                clock.dayOf(entry.start) <= _to &&
                filter.matches(entry))
              entry,
        ];
        final rows = <Object>[];
        CalendarDay? day;
        for (final entry in shown) {
          final entryDay = clock.dayOf(entry.start);
          if (entryDay != day) rows.add(entryDay);
          day = entryDay;
          rows.add(entry);
        }

        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              sliver: SliverList.list(
                children: [
                  _weekHeader(settings, today),
                  _WeekCards(ready: widget.ready, week: _week),
                  const Divider(height: 24),
                  _filters(settings, today, filter),
                  if (nearby == null)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(
                        child: CircularProgressIndicator.adaptive(),
                      ),
                    )
                  else if (shown.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No entries for these dates.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    _Summary(
                      ready: widget.ready,
                      shown: shown,
                      nearby: nearby,
                      from: _from,
                      to: _to,
                      filter: filter,
                    ),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverList.builder(
                itemCount: rows.length,
                itemBuilder: (context, index) => switch (rows[index]) {
                  final CalendarDay day => Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 4),
                    child: Text(
                      FamilyClock.longDay(day),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  final Entry entry => _EntryCard(
                    key: ValueKey(entry.id),
                    ready: widget.ready,
                    entry: entry,
                    sincePoo: _sincePreviousPoo(entry, nearby!),
                  ),
                  _ => const SizedBox.shrink(),
                },
              ),
            ),
          ],
        );
      },
    );
  }

  /// Null when this is not a poo, or the one before it is not loaded.
  static Duration? _sincePreviousPoo(Entry entry, List<Entry> newestFirst) {
    if (entry is! DiaperEntry || !entry.kind.hasPoo) return null;
    for (final other in newestFirst.whereType<DiaperEntry>()) {
      if (other.kind.hasPoo && other.start.isBefore(entry.start)) {
        return entry.start.difference(other.start);
      }
    }
    return null;
  }

  Widget _weekHeader(FamilySettings settings, CalendarDay today) {
    final canGoBack = settings.birthDate.weekStart < _week;
    final canGoForward = _week < today.weekStart;
    return Row(
      children: [
        IconButton(
          tooltip: 'Previous week',
          onPressed: canGoBack
              ? () => setState(() => _week = _week.addDays(-7))
              : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Expanded(
          child: TextButton(
            onPressed: canGoForward
                ? () => setState(() => _week = today.weekStart)
                : null,
            child: Text(
              '${FamilyClock.shortDay(_week)} - ${FamilyClock.shortDay(_week.addDays(6))}',
            ),
          ),
        ),
        IconButton(
          tooltip: 'Next week',
          onPressed: canGoForward
              ? () => setState(() => _week = _week.addDays(7))
              : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  Widget _filters(
    FamilySettings settings,
    CalendarDay today,
    _Filter filter,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        spacing: 8,
        children: [
          for (final (label, days) in [
            ('Today', 0),
            ('Yesterday', 1),
            ('2 days ago', 2),
            ('3 days ago', 3),
          ])
            ActionChip(label: Text(label), onPressed: () => _showDaysAgo(days)),
          ActionChip(
            label: const Text('All time'),
            onPressed: () => setState(() {
              _from = settings.birthDate;
              _to = today;
            }),
          ),
        ],
      ),
      Row(
        children: [
          Expanded(
            child: PickerField(
              label: 'From',
              value: '$_from',
              onTap: () async {
                final day = await pickDay(context, initial: _from, last: today);
                if (day == null) return;
                setState(() {
                  _from = day;
                  if (_to < day) _to = day;
                });
              },
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: PickerField(
              label: 'To',
              value: '$_to',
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
          ),
        ],
      ),
      DropdownButtonFormField<_Filter>(
        initialValue: filter,
        decoration: const InputDecoration(labelText: 'Type'),
        items: [
          for (final option in _Filter.values)
            if (option.isOffered(settings))
              DropdownMenuItem(value: option, child: Text(option.label)),
        ],
        onChanged: (picked) => setState(() => _filter = picked!),
      ),
    ],
  );
}

List<String> _feedLines(Totals totals, FamilySettings settings) => [
  if (settings.anyBottleVisible || settings.solids.isVisible)
    'Feeds: ${totals.feeds}',
  if (settings.breastMilk.showsStat(totals.breastMilkOz))
    'Breast milk: ${Volume(totals.breastMilkOz, VolumeUnit.oz).label}',
  if (settings.formula.showsStat(totals.formulaOz))
    'Formula: ${Volume(totals.formulaOz, VolumeUnit.oz).label}',
  if (settings.anyBottleVisible)
    'Total milk: ${Volume(totals.milkOz, VolumeUnit.oz).label}',
  if (settings.solids.showsStat(totals.solids)) 'Solids: ${totals.solids}',
];

List<String> _pumpLines(Totals totals) => [
  'Pumps: ${totals.pumps}',
  'Pumped: ${Volume(totals.pumpedOz, VolumeUnit.oz).label}',
];

class _WeekCards extends StatelessWidget {
  const _WeekCards({required this.ready, required this.week});

  final Ready ready;
  final CalendarDay week;

  @override
  Widget build(BuildContext context) {
    final Ready(:family, :settings, :clock) = ready;
    final store = context.read<AppState>().store;
    final from = clock.instantAt(week.addDays(-1));
    final to = clock.instantAt(week.addDays(8));

    Widget withVitaminD(Widget Function(Set<CalendarDay> given) build) =>
        settings.vitaminD.isVisible
        ? LiveQuery<Set<CalendarDay>>(
            query: (family.id, week),
            watch: () => store.watchVitaminD(family, week, week.addDays(6)),
            builder: (_, given) => build(given ?? const {}),
          )
        : build(const {});

    return LiveQuery<List<Entry>>(
      query: (family.id, from, to),
      watch: () => store.watchBetween(family, from, to),
      builder: (context, entries) {
        if (entries == null) {
          return const SizedBox(
            height: 200,
            child: Center(child: CircularProgressIndicator.adaptive()),
          );
        }
        final byDay = totalsByDay(entries, clock);
        return withVitaminD(
          (given) => SingleChildScrollView(
            key: PageStorageKey('$week'),
            scrollDirection: Axis.horizontal,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < 7; i++)
                    _dayCard(
                      week.addDays(i),
                      byDay[week.addDays(i)] ?? Totals(),
                      sleepForDay(entries, week.addDays(i), clock, settings),
                      given,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _dayCard(
    CalendarDay day,
    Totals totals,
    Duration sleep,
    Set<CalendarDay> vitaminD,
  ) {
    final settings = ready.settings;
    final isToday = day == ready.clock.today;
    final lines = [
      ..._feedLines(totals, settings),
      'Pee: ${totals.pee}',
      'Poo: ${totals.poo}',
      if (settings.pumping.showsStat(totals.pumps)) ..._pumpLines(totals),
      if (settings.sleep.showsStat(sleep.inSeconds))
        'Sleep: ${hoursAndMinutes(sleep)}',
      if (settings.vitaminD.showsStat(vitaminD.contains(day) ? 1 : 0))
        'Vitamin D: ${vitaminD.contains(day) ? 'Yes' : 'No'}',
    ];
    return Card(
      margin: const EdgeInsets.only(right: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: isToday
            ? const BorderSide(color: accent, width: 2)
            : BorderSide.none,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              FamilyClock.shortDay(day),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isToday ? accent : null,
              ),
            ),
            const SizedBox(height: 8),
            for (final line in lines)
              Text(line, style: const TextStyle(fontSize: 13, height: 1.5)),
          ],
        ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({
    required this.ready,
    required this.shown,
    required this.nearby,
    required this.from,
    required this.to,
    required this.filter,
  });

  final Ready ready;
  final List<Entry> shown;
  final List<Entry> nearby;
  final CalendarDay from;
  final CalendarDay to;
  final _Filter filter;

  @override
  Widget build(BuildContext context) {
    final settings = ready.settings;
    final totals = Totals.of(shown);
    bool showing(Set<_Filter> filters) =>
        filter == _Filter.all || filters.contains(filter);

    final lines = [
      if (showing({
        _Filter.bottles,
        _Filter.breastMilk,
        _Filter.formula,
        _Filter.solids,
      }))
        ..._feedLines(totals, settings),
      if (showing({_Filter.diapers, _Filter.pee, _Filter.poo})) ...[
        'Pee: ${totals.pee}',
        'Poo: ${totals.poo}',
      ],
      if (showing({_Filter.pump}) && settings.pumping.showsStat(totals.pumps))
        ..._pumpLines(totals),
      if (showing({_Filter.sleep}) &&
          settings.sleep.showsStat(totals.sleeps)) ...[
        'Sleeps: ${totals.sleeps}',
        'Total sleep: ${hoursAndMinutes(_totalSleep())}',
        'Each day counts sleep from ${hourLabel(settings.nightStartHour)} the '
            'night before to ${hourLabel(settings.dayStartHour)} the next day.',
      ],
    ];
    return Card(
      margin: const EdgeInsets.only(top: 12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Summary',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            for (final line in lines)
              Text(line, style: const TextStyle(height: 1.5)),
          ],
        ),
      ),
    );
  }

  Duration _totalSleep() {
    final sleeps = nearby.whereType<SleepEntry>().toList();
    final byDay = <CalendarDay, List<SleepEntry>>{};
    for (final sleep in sleeps) {
      byDay.putIfAbsent(ready.clock.dayOf(sleep.start), () => []).add(sleep);
    }
    var total = Duration.zero;
    for (var day = from; day <= to; day = day.addDays(1)) {
      final touching = [
        for (var offset = -2; offset <= 1; offset++)
          ...?byDay[day.addDays(offset)],
      ];
      total += sleepForDay(touching, day, ready.clock, ready.settings);
    }
    return total;
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    super.key,
    required this.ready,
    required this.entry,
    this.sincePoo,
  });

  final Ready ready;
  final Entry entry;
  final Duration? sincePoo;

  List<String> get _details => switch (entry) {
    BottleEntry(:final volume) || PumpEntry(:final volume) => [volume.label],
    DiaperEntry(:final kind) => [
      kind.stored,
      if (sincePoo != null)
        '${(sincePoo!.inMinutes / 60).toStringAsFixed(1)} hours since previous poo',
    ],
    SleepEntry(end: null) => ['In progress'],
    SleepEntry(:final start, :final end?) => [
      '${hoursAndMinutes(end.difference(start))}, until ${ready.clock.dateTime(end)}',
    ],
    BreastFeedEntry() || SolidsEntry() => const [],
  };

  Future<void> _edit(BuildContext context) async {
    final store = context.read<AppState>().store;
    final edited = await showModalBottomSheet<Entry>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheet) => Scaffold(
        appBar: AppBar(title: Text('Edit ${entry.title}')),
        body: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: EntryForm(
            ready: ready,
            kind: EntryKind.of(entry),
            existing: entry,
            onSubmit: (edited) => Navigator.pop(sheet, edited),
          ),
        ),
      ),
    );
    if (edited == null || !context.mounted) return;
    saveInBackground(context, store.save(ready.family, edited));
  }

  Future<void> _delete(BuildContext context) async {
    final store = context.read<AppState>().store;
    final agreed = await confirm(
      context,
      title: 'Delete this entry?',
      message: '${entry.title}, ${ready.clock.dateTime(entry.start)}',
      action: 'Delete',
    );
    if (!agreed || !context.mounted) return;
    saveInBackground(context, store.delete(ready.family, entry));
  }

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text(entry.title),
      subtitle: Text(
        [
          ready.clock.time(entry.start),
          ..._details,
          if (entry.notes.trim().isNotEmpty) entry.notes.trim(),
        ].join('\n'),
      ),
      onTap: () => _edit(context),
      trailing: IconButton(
        tooltip: 'Delete',
        icon: const Icon(Icons.delete_outline),
        onPressed: () => _delete(context),
      ),
    ),
  );
}
