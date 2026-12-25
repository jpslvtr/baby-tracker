import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../services/stats.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/entry_form.dart';
import '../widgets/tab_panel.dart';
import 'add_tab.dart';

enum _Filter {
  all('All Types'),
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

const _quickDays = ['Today', 'Yesterday', '2 Days Ago', '3 Days Ago'];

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

  @override
  Widget build(BuildContext context) {
    final Ready(:family, :settings, :clock) = widget.ready;
    final store = context.read<AppState>().store;
    final today = clock.today;
    final filter = _filter.isOffered(settings) ? _filter : _Filter.all;
    // One day either side, for the nights that touch the range. Recent ranges
    // load together, so that switching between them does not wait.
    final oldestQuickDay = today.addDays(-_quickDays.length + 1);
    final isRecent = oldestQuickDay <= _from;
    final from = clock.instantAt(
      (isRecent ? oldestQuickDay : _from).addDays(-1),
    );
    final to = clock.instantAt((isRecent ? today : _to).addDays(2));

    // The evening before belongs to the first day's sleep.
    final eveningBefore = clock.instantAt(
      _from.addDays(-1),
      hour: settings.nightStartHour,
    );
    bool isInRange(Entry entry) {
      final day = clock.dayOf(entry.start);
      return day <= _to &&
          (_from <= day ||
              entry is SleepEntry && !entry.start.isBefore(eveningBefore));
    }

    return LiveQuery<List<Entry>>(
      query: (family.id, from, to),
      watch: () => store.watchBetween(family, from, to),
      builder: (context, nearby) {
        final inRange = (nearby ?? const <Entry>[]).where(isInRange).toList();
        final shown = inRange.where(filter.matches).toList();
        final rows = <Object>[];
        CalendarDay? day;
        for (final entry in shown) {
          final entryDay = clock.dayOf(entry.start);
          if (entryDay != day) rows.add(entryDay);
          day = entryDay;
          rows.add(entry);
        }

        return TabPanel(
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _weekHeader(settings, today),
                  // The weeks on either side load out of sight, so that moving
                  // between weeks does not wait.
                  for (final week in [
                    _week.addDays(-7),
                    _week,
                    if (_week < today.weekStart) _week.addDays(7),
                  ])
                    Offstage(
                      key: ValueKey(week),
                      offstage: week != _week,
                      child: _WeekCards(ready: widget.ready, week: week),
                    ),
                  const SizedBox(height: 20),
                  _filters(settings, today, filter),
                  if (nearby == null)
                    const Text('Loading...')
                  else if (shown.isEmpty)
                    Text(
                      inRange.isEmpty
                          ? 'No entries found.'
                          : 'No entries match the selected filters.',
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
            SliverList.builder(
              itemCount: rows.length,
              itemBuilder: (context, index) => switch (rows[index]) {
                final CalendarDay day => Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: MicroLabel(
                    FamilyClock.longDay(day),
                    color: context.colors.mutedText,
                  ),
                ),
                final Entry entry => _EntryCard(
                  key: ValueKey(entry.id),
                  ready: widget.ready,
                  entry: entry,
                  nearby: nearby!,
                ),
                _ => const SizedBox.shrink(),
              },
            ),
          ],
        );
      },
    );
  }

  Widget _weekHeader(FamilySettings settings, CalendarDay today) {
    final canGoBack = settings.birthDate.weekStart < _week;
    final canGoForward = _week < today.weekStart;
    return Section(
      title: 'Week',
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SizedBox(
                width: 45,
                child: Tooltip(
                  message: 'Previous week',
                  child: AppButton(
                    '<',
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    onPressed: canGoBack
                        ? () => setState(() => _week = _week.addDays(-7))
                        : null,
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${FamilyClock.numericDay(_week)} - '
                  '${FamilyClock.numericDay(_week.addDays(6))}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              SizedBox(
                width: 45,
                child: Tooltip(
                  message: 'Next week',
                  child: AppButton(
                    '>',
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    onPressed: canGoForward
                        ? () => setState(() => _week = _week.addDays(7))
                        : null,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AppButton(
            'Current Week',
            fontSize: 15,
            padding: const EdgeInsets.all(12),
            onPressed: canGoForward
                ? () => setState(() => _week = today.weekStart)
                : null,
          ),
        ],
      ),
    );
  }

  Widget _quickFilter(
    String label, {
    required CalendarDay from,
    required CalendarDay to,
  }) => AppButton(
    label,
    tone: from == _from && to == _to ? ButtonTone.selected : ButtonTone.plain,
    fontSize: 12,
    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
    onPressed: () => setState(() {
      _from = from;
      _to = to;
    }),
  );

  Widget _filters(FamilySettings settings, CalendarDay today, _Filter filter) =>
      Section(
        title: 'Entries',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  for (final (days, label) in _quickDays.indexed)
                    Expanded(
                      child: _quickFilter(
                        label,
                        from: today.addDays(-days),
                        to: today.addDays(-days),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            _quickFilter('All Time', from: settings.birthDate, to: today),
            PickerField(
              label: 'Start Date',
              value: FamilyClock.fieldDay(_from),
              onTap: () async {
                final day = await pickDay(context, initial: _from, last: today);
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
            LabeledField(
              'Filter by Type',
              child: Select<_Filter>(
                value: filter,
                options: {
                  for (final option in _Filter.values)
                    if (option.isOffered(settings)) option: option.label,
                },
                onChanged: (picked) => setState(() => _filter = picked),
              ),
            ),
            if (settings.sleep.isVisible)
              _SmallPrint(
                'Sleep: prev day ${hourLabel(settings.nightStartHour)} - '
                'next day ${hourLabel(settings.dayStartHour)}',
              ),
          ],
        ),
      );
}

class _SmallPrint extends StatelessWidget {
  const _SmallPrint(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: TextStyle(fontSize: 11, color: context.colors.faintText),
  );
}

/// A titled group of totals, used in the day cards and the summary.
class _StatGroup extends StatelessWidget {
  const _StatGroup(this.title, this.lines, {this.smallPrint});

  final String title;
  final List<(String label, String value)> lines;
  final String? smallPrint;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MicroLabel(title),
        const SizedBox(height: 2),
        for (final (label, value) in lines) StatRow(label, value),
        if (smallPrint != null) _SmallPrint(smallPrint!),
      ],
    ),
  );
}

List<(String, String)> _feedLines(Totals totals, FamilySettings settings) => [
  if (settings.anyBottleVisible || settings.solids.isVisible)
    ('Number of Feeds', '${totals.feeds}'),
  if (settings.breastMilk.showsStat(totals.breastMilkOz))
    ('Breast Milk', Volume(totals.breastMilkOz, VolumeUnit.oz).label),
  if (settings.formula.showsStat(totals.formulaOz))
    ('Formula', Volume(totals.formulaOz, VolumeUnit.oz).label),
  if (settings.anyBottleVisible)
    ('Total Milk Volume', Volume(totals.milkOz, VolumeUnit.oz).label),
  if (settings.solids.showsStat(totals.solids))
    ('Solid Sessions', '${totals.solids}'),
];

List<(String, String)> _diaperLines(Totals totals) => [
  ('Pee', '${totals.pee}'),
  ('Poo', '${totals.poo}'),
];

List<(String, String)> _pumpLines(Totals totals) => [
  ('Total volume', Volume(totals.pumpedOz, VolumeUnit.oz).label),
  ('Number of sessions', '${totals.pumps}'),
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
          return const SizedBox(height: 200, child: Text('Loading...'));
        }
        final byDay = totalsByDay(entries, clock);
        return withVitaminD(
          (given) => _DayStrip(
            key: ValueKey(week),
            todayIndex: week.daysUntil(clock.today),
            cards: [
              for (var i = 0; i < 7; i++)
                _dayCard(
                  context,
                  week.addDays(i),
                  byDay[week.addDays(i)] ?? Totals(),
                  sleepForDay(entries, week.addDays(i), clock, settings),
                  given,
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _dayCard(
    BuildContext context,
    CalendarDay day,
    Totals totals,
    Duration sleep,
    Set<CalendarDay> vitaminD,
  ) {
    final settings = ready.settings;
    final isToday = day == ready.clock.today;
    final feedLines = _feedLines(totals, settings);
    final gotVitaminD = vitaminD.contains(day);
    return Container(
      constraints: const BoxConstraints(minWidth: 140),
      padding: const EdgeInsets.all(14),
      decoration: context.colors.cardBox.copyWith(
        border: Border.all(
          color: isToday ? context.colors.foreground : context.colors.card,
        ),
      ),
      child: IntrinsicWidth(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.only(bottom: 8),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(color: context.colors.border),
                ),
              ),
              child: Text(
                '${FamilyClock.weekday(day)}\n${day.month}/${day.day}',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.35,
                  fontWeight: FontWeight.w600,
                  color: isToday
                      ? context.colors.foreground
                      : context.colors.mutedText,
                ),
              ),
            ),
            if (settings.vitaminD.showsStat(gotVitaminD ? 1 : 0)) ...[
              const _StatGroup('Vitamin D', []),
              Text(
                gotVitaminD ? 'Yes' : 'No',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.55,
                  color: gotVitaminD
                      ? context.colors.success
                      : context.colors.error,
                ),
              ),
            ],
            if (feedLines.isNotEmpty) _StatGroup('Feeds', feedLines),
            _StatGroup('Diapers', _diaperLines(totals)),
            if (settings.pumping.showsStat(totals.pumps))
              _StatGroup('Pumps', _pumpLines(totals)),
            if (settings.sleep.showsStat(sleep.inSeconds))
              _StatGroup(
                'Sleep',
                [('Total', hoursAndMinutes(sleep))],
                smallPrint:
                    '${FamilyClock.weekday(day.addDays(-1))} '
                    '${hourLabel(settings.nightStartHour)} - '
                    '${FamilyClock.weekday(day.addDays(1))} '
                    '${hourLabel(settings.dayStartHour)}',
              ),
          ],
        ),
      ),
    );
  }
}

/// Scrolls sideways, and starts with today in the middle.
class _DayStrip extends StatefulWidget {
  const _DayStrip({super.key, required this.cards, required this.todayIndex});

  final List<Widget> cards;

  /// Outside the range of [cards] when the week does not include today.
  final int todayIndex;

  @override
  State<_DayStrip> createState() => _DayStripState();
}

class _DayStripState extends State<_DayStrip> {
  final _scroll = ScrollController();
  final _today = GlobalKey();

  bool _movedByHand = false;

  @override
  void initState() {
    super.initState();
    _centerToday();
  }

  @override
  void didUpdateWidget(_DayStrip old) {
    super.didUpdateWidget(old);
    // Cards widen as their entries arrive.
    if (!_movedByHand) _centerToday();
  }

  void _centerToday() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final today = _today.currentContext?.findRenderObject();
    if (today != null) _scroll.position.ensureVisible(today, alignment: 0.5);
  });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollStartNotification>(
        onNotification: (start) {
          if (start.dragDetails != null) _movedByHand = true;
          return false;
        },
        child: SingleChildScrollView(
          controller: _scroll,
          // Cards slide all the way to the edge of the screen.
          clipBehavior: Clip.none,
          scrollDirection: Axis.horizontal,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                for (final (index, card) in widget.cards.indexed)
                  index == widget.todayIndex
                      ? KeyedSubtree(key: _today, child: card)
                      : card,
              ],
            ),
          ),
        ),
      );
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

    final feedLines = _feedLines(totals, settings);
    final groups = [
      if (feedLines.isNotEmpty &&
          showing({
            _Filter.bottles,
            _Filter.breastMilk,
            _Filter.formula,
            _Filter.solids,
          }))
        _StatGroup('Feeds', feedLines),
      if (showing({_Filter.diapers, _Filter.pee, _Filter.poo}))
        _StatGroup('Diapers', _diaperLines(totals)),
      if (showing({_Filter.pump}) && settings.pumping.showsStat(totals.pumps))
        _StatGroup('Pumps', _pumpLines(totals)),
      if (showing({_Filter.sleep}) && settings.sleep.showsStat(totals.sleeps))
        _StatGroup(
          'Sleep',
          [
            ('Total Sleep', hoursAndMinutes(_totalSleep())),
            ('Number of Sleeps', '${totals.sleeps}'),
          ],
          smallPrint:
              'prev day ${hourLabel(settings.nightStartHour)} - '
              'next day ${hourLabel(settings.dayStartHour)}',
        ),
    ];
    if (groups.isEmpty) return const SizedBox.shrink();
    return Section(
      title: 'Summary',
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: groups,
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
    required this.nearby,
  });

  final Ready ready;
  final Entry entry;

  /// Newest first, from a day before the listed range.
  final List<Entry> nearby;

  static TextStyle _detailStyle(BuildContext context) =>
      TextStyle(fontSize: 13, height: 1.5, color: context.colors.mutedText);

  Color _typeColor(Palette colors) => switch (entry) {
    BottleEntry(kind: MilkKind.formula) => EntryColors.formula,
    BottleEntry() || BreastFeedEntry() => EntryColors.breastMilk,
    DiaperEntry() => EntryColors.mixedDiaper,
    PumpEntry() => EntryColors.pump,
    SolidsEntry() => colors.yellow,
    SleepEntry() => EntryColors.sleep,
  };

  List<String> get _details => switch (entry) {
    BottleEntry(:final volume) ||
    PumpEntry(:final volume) => ['Amount: ${volume.label}'],
    DiaperEntry(:final kind) => ['Type: ${kind.stored}'],
    SleepEntry(end: null) => ['In progress'],
    SleepEntry(:final start, :final end?) => [
      'Duration: ${hoursAndMinutes(end.difference(start))}',
      'End: ${ready.clock.dateTime(end)}',
    ],
    BreastFeedEntry() || SolidsEntry() => const [],
  };

  Future<void> _edit(BuildContext context) async {
    final store = context.read<AppState>().store;
    final edited = await showDialog<Entry>(
      context: context,
      barrierDismissible: false,
      builder: (dialog) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 20),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Edit Entry',
                style: Theme.of(context).dialogTheme.titleTextStyle,
              ),
              const Divider(height: 20, thickness: 1),
              EntryForm(
                ready: ready,
                kind: EntryKind.of(entry),
                existing: entry,
                onCancel: () => Navigator.pop(dialog),
                onSubmit: (edited) => Navigator.pop(dialog, edited),
              ),
            ],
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

  static DateTime? _latestPoo(Iterable<Entry> newestFirst, DateTime before) =>
      newestFirst
          .whereType<DiaperEntry>()
          .where((other) => other.kind.hasPoo && other.start.isBefore(before))
          .firstOrNull
          ?.start;

  Widget _sincePreviousPoo(BuildContext context) {
    Widget line(DateTime? previous) => previous == null
        ? const SizedBox.shrink()
        : Text(
            '${(entry.start.difference(previous).inMinutes / 60).toStringAsFixed(1)}'
            ' hours since previous poo',
            style: _detailStyle(context).copyWith(fontStyle: FontStyle.italic),
          );

    final previous = _latestPoo(nearby, entry.start);
    if (previous != null) return line(previous);
    // The oldest poo listed follows one from before the listed days.
    return LiveQuery<List<Entry>>(
      query: (ready.family.id, entry.start),
      watch: () => context.read<AppState>().store.watchLatest(
        ready.family,
        'Diaper',
        40,
        before: entry.start,
      ),
      builder: (_, older) => line(_latestPoo(older ?? const [], entry.start)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final entry = this.entry;
    final notes = entry.notes.trim();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: context.colors.cardBox,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 8, height: 8, color: _typeColor(context.colors)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  entry.title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                ready.clock.dateTime(entry.start),
                style: TextStyle(fontSize: 12, color: context.colors.mutedText),
              ),
            ],
          ),
          const SizedBox(height: 5),
          for (final detail in _details)
            Text(detail, style: _detailStyle(context)),
          if (notes.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 5),
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(color: context.colors.faintText),
                ),
              ),
              child: Text(
                notes,
                style: const TextStyle(
                  fontSize: 12,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
          if (entry is DiaperEntry && entry.kind.hasPoo)
            _sincePreviousPoo(context),
          const SizedBox(height: 6),
          Row(
            spacing: 6,
            children: [
              for (final (label, action) in [
                ('Edit', _edit),
                ('Delete', _delete),
              ])
                Expanded(
                  child: AppButton(
                    label,
                    fontSize: 13,
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    onPressed: () => action(context),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
