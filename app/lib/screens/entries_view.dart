import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../models/entry.dart';
import '../models/entry_filter.dart';
import '../models/family_settings.dart';
import '../services/family_clock.dart';
import '../services/stats.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/controls.dart';
import '../widgets/entry_form.dart';
import '../widgets/live_entries.dart';
import '../widgets/stat_group.dart';
import '../widgets/tab_panel.dart';
import 'add_tab.dart';

const _quickDays = ['Today', 'Yesterday', '2 Days Ago', '3 Days Ago'];
const _pageSize = 20;

/// Totals for a range of days, and the entries behind them.
class EntriesView extends StatefulWidget {
  const EntriesView({super.key, required this.ready});

  final Ready ready;

  @override
  State<EntriesView> createState() => _EntriesViewState();
}

class _EntriesViewState extends State<EntriesView> {
  late CalendarDay _from = widget.ready.clock.today;
  late CalendarDay _to = widget.ready.clock.today;
  EntryFilter _filter = EntryFilter.all;
  int _shownCount = _pageSize;

  void _showRange(CalendarDay from, CalendarDay to) => setState(() {
    _from = from;
    _to = to;
    _shownCount = _pageSize;
  });

  @override
  Widget build(BuildContext context) {
    final Ready(:settings, :clock) = widget.ready;
    final today = clock.today;
    final filter = _filter.isOffered(settings) ? _filter : EntryFilter.all;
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

    Widget panel(List<Entry> nearby, {required bool isComplete}) {
      final inRange = nearby.where(isInRange).toList();
      final shown = inRange.where(filter.matches).toList();
      final rows = <Object>[];
      CalendarDay? day;
      for (final entry in shown.take(_shownCount)) {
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
                _filters(settings, today, filter),
                if (!isComplete)
                  const Section(title: 'Summary', child: Text('Loading...'))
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
                nearby: nearby,
              ),
              _ => const SizedBox.shrink(),
            },
          ),
          if (_shownCount < shown.length)
            SliverToBoxAdapter(
              child: AppButton(
                'Load More',
                fontSize: 14,
                onPressed: () => setState(() => _shownCount += _pageSize),
              ),
            ),
        ],
      );
    }

    return LiveEntries(
      ready: widget.ready,
      // One day either side, for the nights that touch the range.
      from: clock.instantAt(_from.addDays(-1)),
      to: clock.instantAt(_to.addDays(2)),
      builder: panel,
    );
  }

  Widget _quickFilter(
    String label, {
    required CalendarDay from,
    required CalendarDay to,
  }) => AppButton(
    label,
    tone: from == _from && to == _to ? ButtonTone.selected : ButtonTone.plain,
    fontSize: 11,
    padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
    onPressed: () => _showRange(from, to),
  );

  Widget _filters(
    FamilySettings settings,
    CalendarDay today,
    EntryFilter filter,
  ) => Section(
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
        const SizedBox(height: 12),
        _quickFilter('All Time', from: settings.birthDate, to: today),
        const SizedBox(height: 8),
        DateRangeFields(
          from: _from,
          to: _to,
          last: today,
          onChanged: _showRange,
        ),
        LabeledField(
          'Filter by Type',
          child: Select<EntryFilter>(
            value: filter,
            options: {
              for (final option in EntryFilter.values)
                if (option.isOffered(settings)) option: option.label,
            },
            onChanged: (picked) => setState(() {
              _filter = picked;
              _shownCount = _pageSize;
            }),
          ),
        ),
        if (settings.sleep.isVisible)
          SmallPrint(
            'Sleep: prev day ${hourLabel(settings.nightStartHour)} - '
            'next day ${hourLabel(settings.dayStartHour)}',
          ),
      ],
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
  final EntryFilter filter;

  @override
  Widget build(BuildContext context) {
    final settings = ready.settings;
    final totals = Totals.of(shown);
    bool showing(Set<EntryFilter> filters) =>
        filter == EntryFilter.all || filters.contains(filter);

    final feeds = feedLines(totals, settings);
    final groups = [
      if (feeds.isNotEmpty &&
          showing({
            EntryFilter.bottles,
            EntryFilter.breastMilk,
            EntryFilter.formula,
            EntryFilter.solids,
          }))
        StatGroup('Feeds', feeds),
      if (showing({EntryFilter.diapers, EntryFilter.pee, EntryFilter.poo}) &&
          settings.diapers.showsStat(totals.diapers))
        StatGroup('Diapers', diaperLines(totals)),
      if (showing({EntryFilter.pump}) &&
          settings.pumping.showsStat(totals.pumps))
        StatGroup('Pumps', pumpLines(totals)),
      if (showing({EntryFilter.sleep}) &&
          settings.sleep.showsStat(totals.sleeps))
        StatGroup(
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
      TextStyle(fontSize: 12, height: 1.5, color: context.colors.mutedText);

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
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Text(
                ready.clock.dateTime(entry.start),
                style: TextStyle(fontSize: 11, color: context.colors.mutedText),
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
                  fontSize: 11,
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
                    fontSize: 12,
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
